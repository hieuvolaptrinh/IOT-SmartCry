#pragma once

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

bool inference_init(void);
bool inference_run(const int16_t *audio, uint32_t samples);

#ifdef __cplusplus
}
#endif
