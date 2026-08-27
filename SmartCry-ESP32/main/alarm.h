#pragma once

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/** PCM format produced by the alarm module. */
#define ALARM_SAMPLE_RATE_HZ 16000U

typedef enum {
    ALARM_NONE = 0,
    ALARM_CRY_DETECTED,
    ALARM_BELLY_PAIN,
    ALARM_BURPING,
    ALARM_COLD_HOT,
    ALARM_DISCOMFORT,
    ALARM_HUNGRY,
    ALARM_OTHER,
    ALARM_TIRED,
    ALARM_LOW_BATTERY,
    ALARM_DEVICE_OFFLINE,
} alarm_type_t;

/**
 * Synchronously consumes a mono signed 16-bit PCM block.
 *
 * A real speaker driver should block until the block has been copied to I2S
 * (or return false on failure). The callback is invoked by the alarm task, not
 * by the inference/audio capture task.
 */
typedef bool (*alarm_pcm_writer_t)(const int16_t *samples,
                                   size_t sample_count,
                                   void *context);

/**
 * Starts the alarm worker. Passing NULL as writer enables a timing-only mock
 * output, which is useful while speaker hardware is unavailable.
 */
bool alarm_init(alarm_pcm_writer_t writer, void *context);

/** Starts an alert asynchronously. A new alert preempts the current alert. */
bool alarm_trigger(alarm_type_t type);

/** Stops the current alert and clears any pending alert. */
void alarm_stop(void);

/** Sets output volume in the inclusive range 0..100. */
void alarm_set_volume(uint8_t percent);

uint8_t alarm_get_volume(void);
bool alarm_is_playing(void);
alarm_type_t alarm_current(void);

#ifdef __cplusplus
}
#endif
