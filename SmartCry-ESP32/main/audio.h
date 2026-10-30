#pragma once

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

#define AUDIO_SAMPLE_RATE_HZ 16000

#ifdef __cplusplus
extern "C" {
#endif

bool audio_init(void);
// Cumulative DMA losses; a changed value invalidates the inference window.
uint32_t audio_rx_overruns(void);
bool audio_read(int16_t *buffer, uint32_t samples);
bool audio_write(const int16_t *buffer, size_t samples);
bool audio_play_pcm(const int16_t *samples, size_t sample_count, void *context);

#ifdef __cplusplus
}
#endif