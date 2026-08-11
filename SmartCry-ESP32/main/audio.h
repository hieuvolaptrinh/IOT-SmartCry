#pragma once

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

bool audio_init(void);
bool audio_read(int16_t *buffer, uint32_t samples);

#ifdef __cplusplus
}
#endif