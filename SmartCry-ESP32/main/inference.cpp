#include "inference.h"
#include "cry_features.h"
#include "emotion_student_model.h"
#include "mfcc.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "esp_heap_caps.h"
#include "esp_log.h"
#include "tensorflow/lite/micro/micro_interpreter.h"
#include "tensorflow/lite/micro/micro_mutable_op_resolver.h"
#include "tensorflow/lite/schema/schema_generated.h"

namespace {
static const char *TAG = "INFERENCE";

constexpr int kTensorArenaSize = 1400 * 1024;
constexpr int kDetectorArenaSize = 256 * 1024;
constexpr int kAudioWindowSamples = 80000;
constexpr int kDetectorWindowSamples = 16000;
constexpr int kDetectorFrames = 49;
constexpr int kDetectorMfcc = 20;
constexpr int kDetectorInputElements = kDetectorFrames * kDetectorMfcc;
constexpr float kCryThreshold = 0.85f;
constexpr int kMinimumCryWindows = 2;
constexpr int kInputMfcc = 20;
constexpr int kInputFrames = 309;
constexpr int kInputElements = kInputMfcc * kInputFrames;
constexpr int kClassCount = 7;
constexpr const char *kLabels[kClassCount] = {
    "belly_pain", "burping", "cold_hot",
    "discomfort", "hungry", "other", "tired",
};

uint8_t *g_tensor_arena = nullptr;
uint8_t *g_detector_arena = nullptr;
float *g_feature_buffer = nullptr;
float *g_detector_features = nullptr;
int16_t *g_audio_window = nullptr;
const tflite::Model *g_model = nullptr;
tflite::MicroInterpreter *g_interpreter = nullptr;
TfLiteTensor *g_input_tensor = nullptr;
TfLiteTensor *g_output_tensor = nullptr;
const tflite::Model *g_detector_model = nullptr;
tflite::MicroInterpreter *g_detector = nullptr;
TfLiteTensor *g_detector_input = nullptr;
TfLiteTensor *g_detector_output = nullptr;
size_t g_audio_count = 0;
int g_cry_windows = 0;
bool g_ready = false;

extern const uint8_t smartcry_model_start[]
    asm("_binary_smartcry_model_tflite_start");
extern const uint8_t smartcry_model_end[]
    asm("_binary_smartcry_model_tflite_end");

void *allocate_large(size_t bytes)
{
    void *memory = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    if (memory == nullptr) {
        memory = heap_caps_malloc(bytes, MALLOC_CAP_8BIT);
    }
    return memory;
}

int8_t quantize(float value, const TfLiteTensor *tensor)
{
    const float q = std::round(value / tensor->params.scale) +
                    tensor->params.zero_point;
    return static_cast<int8_t>(std::max(-128.0f, std::min(127.0f, q)));
}

bool run_cry_detector(const int16_t *audio)
{
    if (!cry_features_compute(audio, g_detector_features)) {
        ESP_LOGE(TAG, "Cry detector MFCC failed");
        return false;
    }

    int8_t *input = tflite::GetTensorData<int8_t>(g_detector_input);
    for (int i = 0; i < kDetectorInputElements; ++i) {
        input[i] = quantize(g_detector_features[i], g_detector_input);
    }
    if (g_detector->Invoke() != kTfLiteOk) {
        ESP_LOGE(TAG, "Cry detector Invoke failed");
        return false;
    }

    const int8_t raw = tflite::GetTensorData<int8_t>(g_detector_output)[0];
    const float probability =
        (static_cast<int>(raw) - g_detector_output->params.zero_point) *
        g_detector_output->params.scale;
    const bool is_cry = probability >= kCryThreshold;
    ESP_LOGI(TAG, "Sound: %s (cry %.1f%%)",
             is_cry ? "BABY_CRY" : "BACKGROUND_NOISE",
             probability * 100.0f);
    return is_cry;
}

bool run_emotion_classifier(emotion_state_t *state)
{
    if (!mfcc_compute(g_audio_window, g_feature_buffer)) {
        ESP_LOGE(TAG, "Log-mel extraction failed");
        return false;
    }

    int8_t *input = tflite::GetTensorData<int8_t>(g_input_tensor);
    for (int i = 0; i < kInputElements; ++i) {
        input[i] = quantize(g_feature_buffer[i], g_input_tensor);
    }
    if (g_interpreter->Invoke() != kTfLiteOk) {
        ESP_LOGE(TAG, "Emotion Invoke failed");
        return false;
    }

    const int8_t *output = tflite::GetTensorData<int8_t>(g_output_tensor);
    float logits[kClassCount];
    int best = 0;
    float best_logit = -INFINITY;
    for (int i = 0; i < kClassCount; ++i) {
        logits[i] =
            (static_cast<int>(output[i]) - g_output_tensor->params.zero_point) *
            g_output_tensor->params.scale;
        if (logits[i] > best_logit) {
            best_logit = logits[i];
            best = i;
        }
    }

    float probability_sum = 0.0f;
    for (float logit : logits) {
        probability_sum += std::exp(logit - best_logit);
    }
    const float confidence = 1.0f / probability_sum;
    ESP_LOGI(TAG, "Baby state: %s (%.1f%%)",
             kLabels[best], confidence * 100.0f);
    if (state != nullptr) {
        *state = static_cast<emotion_state_t>(best);
    }
    return true;
}
}  // namespace

bool inference_init(void)
{
    g_tensor_arena =
        static_cast<uint8_t *>(allocate_large(kTensorArenaSize));
    g_detector_arena =
        static_cast<uint8_t *>(allocate_large(kDetectorArenaSize));
    g_feature_buffer =
        static_cast<float *>(allocate_large(kInputElements * sizeof(float)));
    g_detector_features = static_cast<float *>(
        allocate_large(kDetectorInputElements * sizeof(float)));
    g_audio_window =
        static_cast<int16_t *>(allocate_large(kAudioWindowSamples * sizeof(int16_t)));
    if (!g_tensor_arena || !g_detector_arena || !g_feature_buffer ||
        !g_detector_features || !g_audio_window) {
        ESP_LOGE(TAG,
                 "Not enough RAM (need arena=%d KB, features=%d KB, audio=%d KB). "
                 "Enable PSRAM for this model.",
                 kTensorArenaSize / 1024,
                 static_cast<int>(kInputElements * sizeof(float) / 1024),
                 static_cast<int>(kAudioWindowSamples * sizeof(int16_t) / 1024));
        return false;
    }

    g_model = tflite::GetModel(emotion_student_model);
    if (!g_model || g_model->version() != TFLITE_SCHEMA_VERSION) {
        ESP_LOGE(TAG, "Invalid model or TFLite schema mismatch");
        return false;
    }

    g_detector_model = tflite::GetModel(smartcry_model_start);
    if (!g_detector_model ||
        g_detector_model->version() != TFLITE_SCHEMA_VERSION) {
        ESP_LOGE(TAG, "Invalid cry detector model or schema mismatch");
        return false;
    }

    static tflite::MicroMutableOpResolver<5> detector_resolver;
    detector_resolver.AddConv2D();
    detector_resolver.AddMaxPool2D();
    detector_resolver.AddMean();
    detector_resolver.AddFullyConnected();
    detector_resolver.AddLogistic();

    static tflite::MicroInterpreter detector_interpreter(
        g_detector_model, detector_resolver,
        g_detector_arena, kDetectorArenaSize);
    g_detector = &detector_interpreter;
    if (g_detector->AllocateTensors() != kTfLiteOk) {
        ESP_LOGE(TAG, "Cry detector AllocateTensors failed (arena=%d KB)",
                 kDetectorArenaSize / 1024);
        return false;
    }
    g_detector_input = g_detector->input(0);
    g_detector_output = g_detector->output(0);
    if (!g_detector_input || !g_detector_output ||
        g_detector_input->type != kTfLiteInt8 ||
        g_detector_output->type != kTfLiteInt8 ||
        g_detector_input->dims->size != 4 ||
        g_detector_input->dims->data[0] != 1 ||
        g_detector_input->dims->data[1] != kDetectorFrames ||
        g_detector_input->dims->data[2] != kDetectorMfcc ||
        g_detector_input->dims->data[3] != 1 ||
        g_detector_output->bytes != 1) {
        ESP_LOGE(TAG, "Unexpected cry detector tensor type or shape");
        return false;
    }

    static tflite::MicroMutableOpResolver<4> resolver;
    resolver.AddConv2D();
    resolver.AddDepthwiseConv2D();
    resolver.AddMean();
    resolver.AddFullyConnected();

    static tflite::MicroInterpreter static_interpreter(
        g_model, resolver, g_tensor_arena, kTensorArenaSize);
    g_interpreter = &static_interpreter;
    if (g_interpreter->AllocateTensors() != kTfLiteOk) {
        ESP_LOGE(TAG, "AllocateTensors failed (arena=%d KB)",
                 kTensorArenaSize / 1024);
        return false;
    }

    g_input_tensor = g_interpreter->input(0);
    g_output_tensor = g_interpreter->output(0);
    if (!g_input_tensor || !g_output_tensor ||
        g_input_tensor->type != kTfLiteInt8 ||
        g_output_tensor->type != kTfLiteInt8 ||
        g_input_tensor->dims->size != 4 ||
        g_input_tensor->dims->data[0] != 1 ||
        g_input_tensor->dims->data[1] != kInputMfcc ||
        g_input_tensor->dims->data[2] != kInputFrames ||
        g_input_tensor->dims->data[3] != 1 ||
        g_output_tensor->dims->data[g_output_tensor->dims->size - 1] !=
            kClassCount) {
        ESP_LOGE(TAG, "Unexpected model tensor type or shape");
        return false;
    }

    g_ready = true;
    ESP_LOGI(TAG, "Emotion model ready: %d bytes, arena used %u/%d bytes",
             static_cast<int>(emotion_student_model_len),
             static_cast<unsigned>(g_interpreter->arena_used_bytes()),
             kTensorArenaSize);
    ESP_LOGI(TAG, "Cry detector ready: %u bytes, arena used %u/%d bytes, "
             "threshold=%.3f",
             static_cast<unsigned>(smartcry_model_end - smartcry_model_start),
             static_cast<unsigned>(g_detector->arena_used_bytes()),
             kDetectorArenaSize, kCryThreshold);
    return true;
}

bool inference_run(const int16_t *audio, uint32_t samples,
                   emotion_state_t *state)
{
    if (!g_ready || !audio || samples == 0) {
        return false;
    }

    if (state != nullptr) {
        *state = EMOTION_UNKNOWN;
    }

    size_t consumed = 0;
    bool classified = false;
    while (consumed < samples) {
        const size_t old_count = g_audio_count;
        const size_t copy_count = std::min<size_t>(
            samples - consumed, kAudioWindowSamples - g_audio_count);
        std::memcpy(g_audio_window + g_audio_count, audio + consumed,
                    copy_count * sizeof(int16_t));
        g_audio_count += copy_count;
        consumed += copy_count;

        const size_t old_second = old_count / kDetectorWindowSamples;
        const size_t new_second = g_audio_count / kDetectorWindowSamples;
        if (new_second > old_second) {
            const int16_t *second =
                g_audio_window + (new_second - 1) * kDetectorWindowSamples;
            if (run_cry_detector(second)) {
                ++g_cry_windows;
            }
        }

        if (g_audio_count == kAudioWindowSamples) {
            if (g_cry_windows >= kMinimumCryWindows) {
                ESP_LOGI(TAG, "Cry confirmed in %d/5 windows; classifying state",
                         g_cry_windows);
                classified = run_emotion_classifier(state);
            } else {
                ESP_LOGI(TAG, "Background noise: only %d/5 cry windows; ignored",
                         g_cry_windows);
            }
            g_audio_count = 0;
            g_cry_windows = 0;
        }
    }
    return classified;
}
