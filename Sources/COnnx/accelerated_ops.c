// Two operators that move the heavy matrix work from ONNX Runtime's NEON kernels to Accelerate,
// which runs it on Apple's matrix coprocessor. scripts/prepare_models.py rewrites the models to use them.
//
//   Pointwise(X[N,Ci,H,W], W[Co,Ci], B[Co]) -> [N,Co,H,W]   a 1x1 convolution
//   CTCHead(X[N,T,D], W[D,C], B[C])         -> [N,T,2]      best class and its probability per step
//
// CTCHead also replaces a softmax over 18,710 characters whose full output nobody needs.
#include <Accelerate/Accelerate.h>
#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <string.h>
#include "accelerated_ops.h"

static const OrtApi *api = NULL;
static OrtCustomOpDomain *domain = NULL;

static OrtStatus *load(OrtKernelContext *context, size_t index, const float **data, int64_t *shape, size_t rank) {
    const OrtValue *value = NULL;
    OrtTensorTypeAndShapeInfo *info = NULL;
    OrtStatus *status = api->KernelContext_GetInput(context, index, &value);
    if (!status) status = api->GetTensorTypeAndShape(value, &info);
    if (!status) status = api->GetDimensions(info, shape, rank);
    if (info) api->ReleaseTensorTypeAndShapeInfo(info);
    if (!status) status = api->GetTensorMutableData((OrtValue *)value, (void **)data);
    return status;
}

static OrtStatus *store(OrtKernelContext *context, const int64_t *shape, size_t rank, float **data) {
    OrtValue *value = NULL;
    OrtStatus *status = api->KernelContext_GetOutput(context, 0, shape, rank, &value);
    return status ? status : api->GetTensorMutableData(value, (void **)data);
}

static OrtStatusPtr ORT_API_CALL pointwise(void *kernel, OrtKernelContext *context) {
    const float *x, *w, *b;
    float *y;
    int64_t xs[4], ws[2], bs[1];
    OrtStatus *status = load(context, 0, &x, xs, 4);
    if (!status) status = load(context, 1, &w, ws, 2);
    if (!status) status = load(context, 2, &b, bs, 1);
    if (status) return status;
    const int64_t shape[4] = { xs[0], ws[0], xs[2], xs[3] };
    if ((status = store(context, shape, 4, &y))) return status;

    const int out = (int)ws[0], in = (int)ws[1], area = (int)(xs[2] * xs[3]);
    for (int64_t n = 0; n < xs[0]; n++) {
        float *target = y + n * out * (int64_t)area;
        for (int c = 0; c < out; c++) vDSP_vfill(b + c, target + (int64_t)c * area, 1, (vDSP_Length)area);
        cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, out, area, in, 1, w, in,
                    x + n * in * (int64_t)area, area, 1, target, area);
    }
    return NULL;
}

static OrtStatusPtr ORT_API_CALL ctc_head(void *kernel, OrtKernelContext *context) {
    enum { chunk = 24 };
    const float *x, *w, *b;
    float *y;
    int64_t xs[3], ws[2], bs[1];
    OrtStatus *status = load(context, 0, &x, xs, 3);
    if (!status) status = load(context, 1, &w, ws, 2);
    if (!status) status = load(context, 2, &b, bs, 1);
    if (status) return status;
    const int64_t shape[3] = { xs[0], xs[1], 2 };
    if ((status = store(context, shape, 3, &y))) return status;

    const int depth = (int)ws[0], classes = (int)ws[1];
    const int64_t steps = xs[0] * xs[1];
    dispatch_apply((size_t)((steps + chunk - 1) / chunk), DISPATCH_APPLY_AUTO, ^(size_t part) {
        const int64_t s = (int64_t)part * chunk;
        const int count = (int)(steps - s < chunk ? steps - s : chunk);
        float *logits = malloc(sizeof(float) * (size_t)count * (size_t)classes);
        if (!logits) { memset(y + s * 2, 0, sizeof(float) * 2 * (size_t)count); return; }
        for (int i = 0; i < count; i++) memcpy(logits + (size_t)i * classes, b, sizeof(float) * (size_t)classes);
        cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, count, classes, depth, 1, x + s * depth, depth, w, classes, 1, logits, classes);
        for (int i = 0; i < count; i++) {
            float *row = logits + (size_t)i * classes, top = 0, probability = 1;
            vDSP_Length best = 0;
            vDSP_maxvi(row, 1, &top, &best, (vDSP_Length)classes);
            if (best != 0) {  // Class 0 is "no character here"; its probability is never read.
                const float shift = -top;
                float sum = 0;
                vDSP_vsadd(row, 1, &shift, row, 1, (vDSP_Length)classes);
                vvexpf(row, row, &classes);
                vDSP_sve(row, 1, &sum, (vDSP_Length)classes);
                probability = 1 / sum;
            }
            y[(s + i) * 2] = (float)best;
            y[(s + i) * 2 + 1] = probability;
        }
        free(logits);
    });
    return NULL;
}

static void *ORT_API_CALL create_kernel(const OrtCustomOp *op, const OrtApi *a, const OrtKernelInfo *info) { return (void *)op; }
static void ORT_API_CALL destroy_kernel(void *kernel) {}
static const char *ORT_API_CALL pointwise_name(const OrtCustomOp *op) { return "Pointwise"; }
static const char *ORT_API_CALL ctc_head_name(const OrtCustomOp *op) { return "CTCHead"; }
static const char *ORT_API_CALL provider(const OrtCustomOp *op) { return NULL; }
static ONNXTensorElementDataType ORT_API_CALL float_type(const OrtCustomOp *op, size_t index) { return ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT; }
static size_t ORT_API_CALL three(const OrtCustomOp *op) { return 3; }
static size_t ORT_API_CALL one(const OrtCustomOp *op) { return 1; }
static OrtCustomOpInputOutputCharacteristic ORT_API_CALL required(const OrtCustomOp *op, size_t index) { return INPUT_OUTPUT_REQUIRED; }
static OrtMemType ORT_API_CALL memory_type(const OrtCustomOp *op, size_t index) { return OrtMemTypeDefault; }
static int ORT_API_CALL zero(const OrtCustomOp *op) { return 0; }
static int ORT_API_CALL first_version(const OrtCustomOp *op) { return 1; }
static int ORT_API_CALL last_version(const OrtCustomOp *op) { return INT32_MAX; }

#define OPERATOR(name_function, compute_function) { \
    .version = ORT_API_VERSION, .CreateKernel = create_kernel, .GetName = name_function, \
    .GetExecutionProviderType = provider, .GetInputType = float_type, .GetInputTypeCount = three, \
    .GetOutputType = float_type, .GetOutputTypeCount = one, .KernelDestroy = destroy_kernel, \
    .GetInputCharacteristic = required, .GetOutputCharacteristic = required, .GetInputMemoryType = memory_type, \
    .GetVariadicInputMinArity = zero, .GetVariadicOutputMinArity = zero, \
    .GetStartVersion = first_version, .GetEndVersion = last_version, .KernelComputeV2 = compute_function }

static OrtCustomOp operators[] = { OPERATOR(pointwise_name, pointwise), OPERATOR(ctc_head_name, ctc_head) };

OrtStatus *pluck_register_ops(const OrtApi *ort, OrtSessionOptions *options) {
    // Called from one thread at a time; the engine opens its sessions in sequence.
    OrtStatus *status = NULL;
    api = ort;
    if (!domain) {
        if ((status = api->CreateCustomOpDomain("pluck", &domain))) return status;
        for (size_t i = 0; i < sizeof operators / sizeof *operators; i++)
            if ((status = api->CustomOpDomain_Add(domain, &operators[i]))) return status;
    }
    return api->AddCustomOpDomain(options, domain);
}
