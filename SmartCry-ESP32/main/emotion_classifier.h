#pragma once
#include "inference.h"
bool emotion_classifier_init();
bool emotion_classifier_run(const int16_t *audio, emotion_state_t *state);
