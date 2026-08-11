#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Produces the frame-major [49, 20] MFCC input used by the cry detector.
bool cry_features_compute(const int16_t *audio, float *output);

#ifdef __cplusplus
}
#endif
