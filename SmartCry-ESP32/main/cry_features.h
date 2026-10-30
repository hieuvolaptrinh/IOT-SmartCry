#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Produces frame-major features with shape declared in cry_model_config.h.
bool cry_features_compute(const int16_t *audio, float *output);

#ifdef __cplusplus
}
#endif
