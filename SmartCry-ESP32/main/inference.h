#pragma once

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
	EMOTION_UNKNOWN = -1,
	EMOTION_BELLY_PAIN = 0,
	EMOTION_BURPING,
	EMOTION_COLD_HOT,
	EMOTION_DISCOMFORT,
	EMOTION_HUNGRY,
	EMOTION_OTHER,
	EMOTION_TIRED,
} emotion_state_t;

bool inference_init(void);
// Reset all state after capture errors.
void inference_reset(void);
// Discard local speaker audio while preserving the current event latch.
void inference_discard_audio(void);
// True on a newly confirmed cry event (state remains UNKNOWN in cry-only mode),
// or an optional separately configured emotion result.
bool inference_run(const int16_t *audio, uint32_t samples,
				   emotion_state_t *state);

#ifdef __cplusplus
}
#endif
