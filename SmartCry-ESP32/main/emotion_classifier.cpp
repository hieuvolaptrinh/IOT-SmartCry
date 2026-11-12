// Optional legacy classifier, isolated so cry detection does not depend on it.
#include "emotion_classifier.h"
#include "emotion_student_model.h"
#include "mfcc.h"
#include <algorithm>
#include <cmath>
#include "esp_heap_caps.h"
#include "esp_log.h"
#include "tensorflow/lite/micro/micro_interpreter.h"
#include "tensorflow/lite/micro/micro_mutable_op_resolver.h"
#include "tensorflow/lite/schema/schema_generated.h"
namespace {
constexpr int kArena = 96 * 1024;
constexpr int kFeatures = 20 * 309;
tflite::MicroInterpreter *interpreter = nullptr;
TfLiteTensor *input = nullptr;
TfLiteTensor *output = nullptr;
float *features = nullptr;

void* emotion_alloc(size_t bytes) {
    void *p = heap_caps_malloc(bytes, MALLOC_CAP_SPIRAM | MALLOC_CAP_8BIT);
    return p ? p : heap_caps_malloc(bytes, MALLOC_CAP_8BIT);
}
}
bool emotion_classifier_init() {
    const tflite::Model *model = tflite::GetModel(emotion_student_model);
    if (!model || model->version() != TFLITE_SCHEMA_VERSION) return false;
    auto *arena = static_cast<uint8_t *>(emotion_alloc(kArena));
    features = static_cast<float *>(emotion_alloc(kFeatures * sizeof(float)));
    if (!arena || !features) {
        ESP_LOGE("EMOTION", "Failed to allocate memory for emotion model");
        return false;
    }
    static tflite::MicroMutableOpResolver<4> resolver;
    resolver.AddConv2D(); resolver.AddDepthwiseConv2D(); resolver.AddMean(); resolver.AddFullyConnected();
    static tflite::MicroInterpreter instance(model, resolver, arena, kArena);
    interpreter = &instance;
    if (interpreter->AllocateTensors() != kTfLiteOk) return false;
    input = interpreter->input(0); output = interpreter->output(0);
    return input && output && input->type == kTfLiteInt8 && output->type == kTfLiteInt8 &&
        input->dims->size == 4 && input->dims->data[0] == 1 && input->dims->data[1] == 20 &&
        input->dims->data[2] == 309 && input->dims->data[3] == 1 && output->bytes == 4 && input->params.scale > 0;
}
bool emotion_classifier_run(const int16_t *audio, emotion_state_t *state) {
    if (!interpreter || !mfcc_compute(audio, features)) return false;
    int8_t *values = tflite::GetTensorData<int8_t>(input);
    for (int i=0; i<kFeatures; ++i) {
        const float q = std::nearbyint(features[i]/input->params.scale) + input->params.zero_point;
        values[i] = static_cast<int8_t>(std::max(-128.0f, std::min(127.0f, q)));
    }
    if (interpreter->Invoke() != kTfLiteOk) return false;
    const int8_t *scores = tflite::GetTensorData<int8_t>(output);
    int best=0; for (int i=1; i<4; ++i) if (scores[i]>scores[best]) best=i;
    if (state) *state = static_cast<emotion_state_t>(best);
    ESP_LOGI("EMOTION", "Emotion classified index=%d (0:belly_pain, 1:hungry, 2:lonely_scared, 3:tired_discomfort)", best);
    return true;
}
