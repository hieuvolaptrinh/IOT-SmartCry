#pragma once

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

bool mfcc_init();

bool mfcc_compute(
    const int16_t *audio,
    float *output
);

#ifdef __cplusplus
}
#endif