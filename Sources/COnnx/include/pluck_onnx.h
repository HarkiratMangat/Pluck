#ifndef PLUCK_ONNX_H
#define PLUCK_ONNX_H
#include <stddef.h>
#include <stdint.h>

/// A thin C wrapper over ONNX Runtime: open a model, run one float tensor in, get one float tensor out. Or several, by name.
typedef struct PluckSession PluckSession;

typedef struct {
    const float *data;
    int64_t shape[5];
    size_t rank;
    void *handle;
} PluckTensor;

PluckSession *pluck_session_open(const char *path, int threads, char *error, size_t error_size);
void pluck_session_close(PluckSession *session);

/// Returns 0 on success. Release the result with pluck_tensor_release.
int pluck_session_run(PluckSession *session, float *input, const int64_t *shape, size_t rank,
                      PluckTensor *result, char *error, size_t error_size);
void pluck_tensor_release(PluckTensor *tensor);

typedef struct {
    const char *name;
    /// Floats, or 64-bit whole numbers.
    const void *data;
    int is_whole;
    int64_t shape[5];
    size_t rank;
} PluckInput;
/// Returns 0 on success, with one result for each name. Release them all.
int pluck_session_run_many(PluckSession *session, const PluckInput *inputs, size_t input_count, const char *const *names, size_t count,
                           PluckTensor *results, char *error, size_t error_size);
#endif
