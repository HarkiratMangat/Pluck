#pragma once
#include "onnxruntime_c_api.h"

/// Pluck's own pool for what a model works with. NULL if it can't be had, and then ONNX Runtime uses its own.
OrtAllocator *pluck_pool(const OrtApi *api);
/// Round every run. After the last one that goes on at a time, everything that waits goes back to macOS.
void pluck_pool_begin(void);
void pluck_pool_end(void);
