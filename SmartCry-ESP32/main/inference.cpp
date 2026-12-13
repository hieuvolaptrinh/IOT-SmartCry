#include "inference.h"
#include "cry_features.h"
#include "cry_model_config.h"
#include "cry_confirmation.h"
#include "sdkconfig.h"
#if CONFIG_SMARTCRY_ENABLE_EMOTION
#include "emotion_classifier.h"
#endif
#include <algorithm>
#include <cmath>
#include <cstring>
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "tensorflow/lite/micro/micro_interpreter.h"
#include "tensorflow/lite/micro/micro_mutable_op_resolver.h"
#include "tensorflow/lite/schema/schema_generated.h"

namespace {
const char *TAG = "INFERENCE";
uint8_t *arena = nullptr;
float *features = nullptr;
int16_t *audio_window = nullptr;
size_t audio_count = 0;
tflite::MicroInterpreter *detector = nullptr;
TfLiteTensor *input = nullptr;
TfLiteTensor *output = nullptr;
CryConfirmation confirmation;
bool ready = false;
bool init_attempted = false;
#if CONFIG_SMARTCRY_ENABLE_EMOTION
constexpr size_t kEmotionSamples = 80000;
constexpr int kMinEmotionCryHits = 2;
static_assert(kEmotionSamples % CRY_MODEL_SAMPLES == 0, "Legacy emotion window must align with detector windows");
int16_t *emotion_audio = nullptr;
size_t emotion_count = 0;
int emotion_cry_hits = 0;
bool emotion_ready = false;
bool emotion_reported = false;
#endif
constexpr int32_t kMinCryRms = 700;
extern const uint8_t model_start[] asm("_binary_smartcry_model_tflite_start");
extern const uint8_t model_end[] asm("_binary_smartcry_model_tflite_end");

void *allocate(size_t bytes) {
    void *p = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return p ? p : heap_caps_malloc(bytes, MALLOC_CAP_8BIT);
}

bool detect(bool *cry) {
    const int64_t started = esp_timer_get_time();
    if (!cry_features_compute(audio_window, features)) return false;
    int8_t *tensor = tflite::GetTensorData<int8_t>(input);
    for (int i = 0; i < CRY_MODEL_FRAMES * CRY_MODEL_FEATURE_BINS; ++i) {
        if (!std::isfinite(features[i])) { ESP_LOGE(TAG, "Non-finite audio feature"); return false; }
        // Round-to-nearest-even matches numpy.rint in the export/verification path.
        const float q = std::nearbyint(features[i] / input->params.scale) + input->params.zero_point;
        tensor[i] = static_cast<int8_t>(std::max(-128.0f, std::min(127.0f, q)));
    }
    if (detector->Invoke() != kTfLiteOk) { ESP_LOGE(TAG, "Cry Invoke failed"); return false; }
    const int8_t raw = tflite::GetTensorData<int8_t>(output)[0];
    const float score = (static_cast<int>(raw) - output->params.zero_point) * output->params.scale;
    const int64_t elapsed_ms = (esp_timer_get_time() - started) / 1000;
    int64_t sum_sq = 0;
    int32_t peak = 0;
    int32_t zcr = 0;
    for (int i = 0; i < CRY_MODEL_SAMPLES; ++i) {
        const int32_t s = audio_window[i];
        sum_sq += static_cast<int64_t>(s) * s;
        const int32_t a = s < 0 ? -s : s;
        if (a > peak) peak = a;
        if (i > 0 && ((audio_window[i - 1] < 0) != (s < 0))) ++zcr;
    }
    const int32_t rms = static_cast<int32_t>(std::sqrt(static_cast<double>(sum_sq) / CRY_MODEL_SAMPLES));
    *cry = (score >= CRY_MODEL_THRESHOLD) && (rms >= kMinCryRms);
    ESP_LOGI(TAG, "Sound=%s score=%.4f threshold=%.4f processing=%lldms mic(rms=%ld peak=%ld zcr=%ld)",
             *cry ? "BABY_CRY" : "NON_CRY", score, CRY_MODEL_THRESHOLD, elapsed_ms,
             static_cast<long>(rms), static_cast<long>(peak), static_cast<long>(zcr));
    if (elapsed_ms >= 1000) ESP_LOGW(TAG, "Inference exceeds the one-second audio window");
    return true;
}
}  // namespace

void inference_reset(void) {
    audio_count = 0;
    confirmation.reset();
#if CONFIG_SMARTCRY_ENABLE_EMOTION
    emotion_count = 0;
    emotion_cry_hits = 0;
    emotion_reported = false;
#endif
}

void inference_discard_audio(void) {
    audio_count = 0;
    confirmation.discard_audio();
#if CONFIG_SMARTCRY_ENABLE_EMOTION
    emotion_count = 0;
    emotion_cry_hits = 0;
#endif
}

bool inference_init(void) {
    if (ready) return true;
    // Interpreter/resolver storage has boot lifetime; failed initialization is terminal.
    if (init_attempted) return false;
    init_attempted = true;
    const tflite::Model *model = tflite::GetModel(model_start);
    if (!model || model->version() != TFLITE_SCHEMA_VERSION) return false;
    arena = static_cast<uint8_t *>(allocate(CRY_MODEL_ARENA_BYTES));
    features = static_cast<float *>(allocate(CRY_MODEL_FRAMES * CRY_MODEL_FEATURE_BINS * sizeof(float)));
    audio_window = static_cast<int16_t *>(allocate(CRY_MODEL_SAMPLES * sizeof(int16_t)));
    if (!arena || !features || !audio_window) {
        ESP_LOGE(TAG, "Cry allocation failed; free=%u largest=%u; verify board PSRAM configuration",
            static_cast<unsigned>(heap_caps_get_free_size(MALLOC_CAP_8BIT)),
            static_cast<unsigned>(heap_caps_get_largest_free_block(MALLOC_CAP_8BIT)));
        heap_caps_free(arena); heap_caps_free(features); heap_caps_free(audio_window);
        arena = nullptr; features = nullptr; audio_window = nullptr;
        return false;
    }
    static tflite::MicroMutableOpResolver<6> resolver;
    resolver.AddConv2D(); resolver.AddDepthwiseConv2D(); resolver.AddMean();
    resolver.AddFullyConnected(); resolver.AddLogistic();
    resolver.AddMaxPool2D();
    static tflite::MicroInterpreter interpreter(model, resolver, arena, CRY_MODEL_ARENA_BYTES);
    detector = &interpreter;
    if (detector->AllocateTensors() != kTfLiteOk) { ESP_LOGE(TAG, "Cry tensor allocation failed, arena=%d", CRY_MODEL_ARENA_BYTES); return false; }
    input = detector->input(0); output = detector->output(0);
    if (!input || !output || input->type != kTfLiteInt8 || output->type != kTfLiteInt8 ||
        input->dims->size != 4 || input->dims->data[0] != 1 || input->dims->data[1] != CRY_MODEL_FRAMES ||
        input->dims->data[2] != CRY_MODEL_FEATURE_BINS || input->dims->data[3] != 1 || output->bytes != 1 ||
        !(input->params.scale > 0) || !(output->params.scale > 0)) {
        ESP_LOGE(TAG, "Cry tensor contract does not match generated config"); return false;
    }
#if CONFIG_SMARTCRY_ENABLE_EMOTION
    emotion_audio = static_cast<int16_t *>(allocate(kEmotionSamples * sizeof(int16_t)));
    emotion_ready = emotion_audio && emotion_classifier_init();
    if (!emotion_ready) ESP_LOGW(TAG, "Emotion unavailable; cry detection remains active");
#endif
    inference_reset(); ready = true;
    ESP_LOGI(TAG, "Cry model=%u bytes arena=%u/%d hash=%s", static_cast<unsigned>(model_end-model_start),
        static_cast<unsigned>(detector->arena_used_bytes()), CRY_MODEL_ARENA_BYTES, CRY_MODEL_SHA256);
    return true;
}

bool inference_run(const int16_t *audio, uint32_t samples, emotion_state_t *state) {
    if (state) *state = EMOTION_UNKNOWN;
    if (!ready || !audio || !samples) return false;
    size_t consumed = 0;
    bool event = false;
    while (consumed < samples) {
        const size_t count = std::min<size_t>(samples-consumed, CRY_MODEL_SAMPLES-audio_count);
        std::memcpy(audio_window+audio_count, audio+consumed, count*sizeof(int16_t));
#if CONFIG_SMARTCRY_ENABLE_EMOTION
        if (emotion_ready) {
            std::memcpy(emotion_audio+emotion_count, audio+consumed, count*sizeof(int16_t));
            emotion_count += count;
        }
#endif
        audio_count += count; consumed += count;
        if (audio_count == CRY_MODEL_SAMPLES) {
            bool cry = false;
            if (detect(&cry)) {
                const bool confirmed = confirmation.update(cry);
                if (confirmed) {
                    ESP_LOGI(TAG, "Cry event confirmed (2 of 3 windows)");
#if CONFIG_SMARTCRY_ENABLE_EMOTION
                    if (emotion_ready) {
                        // Start a clean five-second classification window after
                        // confirmation. Do not play the generic tone first: its
                        // speaker audio would reset this window before a voice
                        // prompt could be selected.
                        emotion_count = 0;
                        emotion_cry_hits = 0;
                        ESP_LOGI(TAG, "Collecting audio for reason classification");
                    } else {
                        event = true;
                    }
#else
                    event = true;
#endif
                }
#if CONFIG_SMARTCRY_ENABLE_EMOTION
                else if (confirmation.latched && !emotion_reported && cry) {
                    ++emotion_cry_hits;
                }
                if (!confirmation.latched) {
                    emotion_count = 0;
                    emotion_cry_hits = 0;
                    emotion_reported = false;
                }
#endif
            } else {
                // Inference errors must not bridge unrelated positive windows.
                confirmation.reset();
#if CONFIG_SMARTCRY_ENABLE_EMOTION
                emotion_count = 0;
                emotion_cry_hits = 0;
                emotion_reported = false;
#endif
            }
            audio_count = 0;
#if CONFIG_SMARTCRY_ENABLE_EMOTION
            if (emotion_ready && emotion_count == kEmotionSamples) {
                if (confirmation.latched && !emotion_reported) {
                    if (emotion_cry_hits >= kMinEmotionCryHits) {
                        if (emotion_classifier_run(emotion_audio, state)) {
                            event = true;
                            emotion_reported = true;
                        }
                    } else {
                        ESP_LOGI(TAG, "Cry not sustained (%d/5 windows); alarm skipped", emotion_cry_hits);
                        confirmation.reset();
                        emotion_reported = false;
                    }
                }
                emotion_count = 0;
                emotion_cry_hits = 0;
            }
#endif
        }
    }
    return event;
}
