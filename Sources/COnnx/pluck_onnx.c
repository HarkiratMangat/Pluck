#include "pluck_onnx.h"
#include "onnxruntime_c_api.h"
#include "accelerated_ops.h"
#include "pool.h"
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

struct PluckSession {
    OrtSession *session;
    OrtMemoryInfo *memory;
    char *input_name;
    char *output_name;
};

static const OrtApi *api = NULL;
static OrtEnv *env = NULL;
static int has_pool = 0;
static pthread_once_t once = PTHREAD_ONCE_INIT;

static void start_runtime(void) {
    // The official library reports to Microsoft unless this is set before it is first used. Pluck ships its own build without
    // that code; this covers builds made with the official one.
    setenv("ORT_DISABLE_TELEMETRY", "1", 1);
    const OrtApiBase *base = OrtGetApiBase();
    api = base ? base->GetApi(ORT_API_VERSION) : NULL;
    if (!api) return;
    OrtStatus *status = api->CreateEnv(ORT_LOGGING_LEVEL_ERROR, "pluck", &env);
    if (status) { api->ReleaseStatus(status); env = NULL; return; }
    status = api->DisableTelemetryEvents(env);
    if (status) api->ReleaseStatus(status);
    OrtAllocator *pool = pluck_pool(api);
    status = pool ? api->RegisterAllocator(env, pool) : NULL;
    has_pool = pool && !status;
    if (status) api->ReleaseStatus(status);
}

static int failed(OrtStatus *status, char *error, size_t size) {
    if (!status) return 0;
    if (error && size) strlcpy(error, api->GetErrorMessage(status), size);
    api->ReleaseStatus(status);
    return 1;
}

PluckSession *pluck_session_open(const char *path, int threads, char *error, size_t size) {
    pthread_once(&once, start_runtime);
    if (!api || !env) { if (error) strlcpy(error, "ONNX Runtime did not start", size); return NULL; }

    PluckSession *s = calloc(1, sizeof *s);
    if (!s) return NULL;
    OrtSessionOptions *options = NULL;
    OrtAllocator *allocator = NULL;
    char *name = NULL;

    if (failed(api->CreateSessionOptions(&options), error, size)) goto fail;
    if (failed(api->SetIntraOpNumThreads(options, threads), error, size)) goto fail;
    if (failed(api->SetInterOpNumThreads(options, 1), error, size)) goto fail;
    if (failed(api->SetSessionGraphOptimizationLevel(options, ORT_ENABLE_ALL), error, size)) goto fail;
    // Worker threads may spin while a capture is being read, but never once it is finished.
    if (failed(api->AddSessionConfigEntry(options, "session.force_spinning_stop", "1"), error, size)) goto fail;
    // Input sizes change on every capture, so a memory plan for the last one is no use.
    if (failed(api->DisableMemPattern(options), error, size)) goto fail;
    // Numbers kept in 8 bits are only turned back. Reckoning with them as they are would need operations this build leaves out.
    if (failed(api->AddSessionConfigEntry(options, "session.disable_quant_qdq", "1"), error, size)) goto fail;
    if (has_pool && failed(api->AddSessionConfigEntry(options, "session.use_env_allocators", "1"), error, size)) goto fail;
    if (failed(pluck_register_ops(api, options), error, size)) goto fail;

    if (failed(api->CreateSession(env, path, options, &s->session), error, size)) goto fail;
    if (failed(api->CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &s->memory), error, size)) goto fail;
    if (failed(api->GetAllocatorWithDefaultOptions(&allocator), error, size)) goto fail;

    if (failed(api->SessionGetInputName(s->session, 0, allocator, &name), error, size)) goto fail;
    s->input_name = strdup(name);
    allocator->Free(allocator, name);
    if (failed(api->SessionGetOutputName(s->session, 0, allocator, &name), error, size)) goto fail;
    s->output_name = strdup(name);
    allocator->Free(allocator, name);

    api->ReleaseSessionOptions(options);
    return s;

fail:
    if (options) api->ReleaseSessionOptions(options);
    pluck_session_close(s);
    return NULL;
}

void pluck_session_close(PluckSession *s) {
    if (!s) return;
    if (s->session) api->ReleaseSession(s->session);
    if (s->memory) api->ReleaseMemoryInfo(s->memory);
    free(s->input_name);
    free(s->output_name);
    free(s);
}

int pluck_session_run(PluckSession *s, float *input, const int64_t *shape, size_t rank,
                      PluckTensor *result, char *error, size_t size) {
    size_t count = 1;
    for (size_t i = 0; i < rank; i++) count *= (size_t)shape[i];

    OrtValue *in = NULL, *out = NULL;
    OrtTensorTypeAndShapeInfo *info = NULL;
    float *data = NULL;
    memset(result, 0, sizeof *result);

    if (failed(api->CreateTensorWithDataAsOrtValue(s->memory, input, count * sizeof(float), shape, rank,
                                                   ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in), error, size)) return 1;
    const char *in_names[] = { s->input_name };
    const char *out_names[] = { s->output_name };
    // Pool memory during a run, then hand it back instead of holding on to the largest capture ever made. Pluck's own pool does so itself.
    OrtRunOptions *run = NULL;
    if (failed(api->CreateRunOptions(&run), error, size) ||
        (!has_pool && failed(api->AddRunConfigEntry(run, "memory.enable_memory_arena_shrinkage", "cpu:0"), error, size))) {
        if (run) api->ReleaseRunOptions(run);
        api->ReleaseValue(in);
        return 1;
    }
    pluck_pool_begin();
    int bad = failed(api->Run(s->session, run, in_names, (const OrtValue *const *)&in, 1, out_names, 1, &out), error, size);
    pluck_pool_end();
    api->ReleaseRunOptions(run);
    api->ReleaseValue(in);
    if (bad) return 1;

    if (failed(api->GetTensorTypeAndShape(out, &info), error, size)) goto fail;
    if (failed(api->GetDimensionsCount(info, &result->rank), error, size)) goto fail;
    if (result->rank > 4) { if (error) strlcpy(error, "Unexpected output shape", size); goto fail; }
    if (failed(api->GetDimensions(info, result->shape, result->rank), error, size)) goto fail;
    if (failed(api->GetTensorMutableData(out, (void **)&data), error, size)) goto fail;
    api->ReleaseTensorTypeAndShapeInfo(info);
    result->data = data;
    result->handle = out;
    return 0;

fail:
    if (info) api->ReleaseTensorTypeAndShapeInfo(info);
    api->ReleaseValue(out);
    return 1;
}

void pluck_tensor_release(PluckTensor *tensor) {
    if (tensor->handle) api->ReleaseValue((OrtValue *)tensor->handle);
    memset(tensor, 0, sizeof *tensor);
}

int pluck_session_run_many(PluckSession *s, const PluckInput *inputs, size_t input_count, const char *const *names, size_t count,
                           PluckTensor *results, char *error, size_t size) {
    enum { most = 8 };
    if (input_count > most || count > most) { if (error) strlcpy(error, "Too many tensors", size); return 1; }
    OrtValue *in[most] = { NULL }, *out[most] = { NULL };
    const char *in_names[most];
    OrtRunOptions *run = NULL;
    int bad = 0;
    memset(results, 0, count * sizeof *results);

    for (size_t i = 0; i < input_count && !bad; i++) {
        size_t n = inputs[i].is_whole ? sizeof(int64_t) : sizeof(float);
        for (size_t k = 0; k < inputs[i].rank; k++) n *= (size_t)inputs[i].shape[k];
        in_names[i] = inputs[i].name;
        bad = failed(api->CreateTensorWithDataAsOrtValue(s->memory, (void *)inputs[i].data, n, inputs[i].shape, inputs[i].rank,
                     inputs[i].is_whole ? ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64 : ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, &in[i]), error, size);
    }
    if (!bad) bad = failed(api->CreateRunOptions(&run), error, size);
    if (!bad) {
        pluck_pool_begin();
        bad = failed(api->Run(s->session, run, in_names, (const OrtValue *const *)in, input_count, names, count, out), error, size);
        pluck_pool_end();
    }
    for (size_t i = 0; i < count && !bad; i++) {
        OrtTensorTypeAndShapeInfo *info = NULL;
        float *data = NULL;
        bad = failed(api->GetTensorTypeAndShape(out[i], &info), error, size) || failed(api->GetDimensionsCount(info, &results[i].rank), error, size);
        if (!bad && results[i].rank > 5) { if (error) strlcpy(error, "Unexpected output shape", size); bad = 1; }
        if (!bad) bad = failed(api->GetDimensions(info, results[i].shape, results[i].rank), error, size) || failed(api->GetTensorMutableData(out[i], (void **)&data), error, size);
        if (info) api->ReleaseTensorTypeAndShapeInfo(info);
        results[i].data = data;
        results[i].handle = out[i];
    }
    for (size_t i = 0; i < input_count; i++) if (in[i]) api->ReleaseValue(in[i]);
    if (run) api->ReleaseRunOptions(run);
    if (bad) {
        for (size_t i = 0; i < count; i++) if (out[i]) api->ReleaseValue(out[i]);
        memset(results, 0, count * sizeof *results);
    }
    return bad;
}
