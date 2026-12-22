#ifndef PLUCK_ACCELERATED_OPS_H
#define PLUCK_ACCELERATED_OPS_H
#include "onnxruntime_c_api.h"
/// Adds Pluck's Accelerate-backed operators to a session. Returns NULL on success.
OrtStatus *pluck_register_ops(const OrtApi *api, OrtSessionOptions *options);
#endif
