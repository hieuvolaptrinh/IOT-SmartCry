#include "mfcc.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "esp_log.h"
#include "esp_task_wdt.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
static const char *TAG = "LOGMEL";

constexpr int kSampleRate = 16000;
constexpr int kSampleCount = 80000;
constexpr int kNfft = 1024;
constexpr int kHopLength = 256;
constexpr int kNumFrames = 309;
constexpr int kNumMelBins = 128;
constexpr int kNumMfcc = 20;
constexpr int kNumFftBins = kNfft / 2 + 1;
constexpr float kPi = 3.14159265358979323846f;
constexpr float kAmin = 1.0e-10f;
constexpr float kTopDb = 80.0f;

float g_hann_window[kNfft];
float g_mel_edges_hz[kNumMelBins + 2];
float g_fft_real[kNfft];
float g_fft_imag[kNfft];
float g_power[kNumFftBins];
float g_mel_db[kNumMelBins * kNumFrames];
bool g_initialized = false;

float hz_to_mel(float hz)
{
    constexpr float f_sp = 200.0f / 3.0f;
    constexpr float min_log_hz = 1000.0f;
    constexpr float min_log_mel = min_log_hz / f_sp;
    const float log_step = std::log(6.4f) / 27.0f;
    return hz < min_log_hz
               ? hz / f_sp
               : min_log_mel + std::log(hz / min_log_hz) / log_step;
}

float mel_to_hz(float mel)
{
    constexpr float f_sp = 200.0f / 3.0f;
    constexpr float min_log_hz = 1000.0f;
    constexpr float min_log_mel = min_log_hz / f_sp;
    const float log_step = std::log(6.4f) / 27.0f;
    return mel < min_log_mel
               ? mel * f_sp
               : min_log_hz * std::exp(log_step * (mel - min_log_mel));
}

void fft_radix2(float *real, float *imag)
{
    int j = 0;
    for (int i = 1; i < kNfft; ++i) {
        int bit = kNfft >> 1;
        while (j & bit) {
            j ^= bit;
            bit >>= 1;
        }
        j ^= bit;
        if (i < j) {
            std::swap(real[i], real[j]);
            std::swap(imag[i], imag[j]);
        }
    }

    for (int len = 2; len <= kNfft; len <<= 1) {
        const float angle = 2.0f * kPi / len;
        const float step_real = std::cos(angle);
        const float step_imag = std::sin(angle);
        for (int base = 0; base < kNfft; base += len) {
            float wr = 1.0f;
            float wi = 0.0f;
            for (int i = 0; i < len / 2; ++i) {
                const int even = base + i;
                const int odd = even + len / 2;
                const float vr = real[odd] * wr - imag[odd] * wi;
                const float vi = imag[odd] * wr + real[odd] * wi;
                const float ur = real[even];
                const float ui = imag[even];
                real[even] = ur + vr;
                imag[even] = ui + vi;
                real[odd] = ur - vr;
                imag[odd] = ui - vi;
                const float next_wr = wr * step_real - wi * step_imag;
                wi = wr * step_imag + wi * step_real;
                wr = next_wr;
            }
        }
    }
}

int reflect_index(int index)
{
    if (index < 0) {
        return -index;
    }
    if (index >= kSampleCount) {
        return 2 * kSampleCount - index - 2;
    }
    return index;
}

float mel_energy(const float *power, int mel)
{
    const float left = g_mel_edges_hz[mel];
    const float center = g_mel_edges_hz[mel + 1];
    const float right = g_mel_edges_hz[mel + 2];
    const float area_norm = 2.0f / (right - left);
    float sum = 0.0f;
    for (int bin = 0; bin < kNumFftBins; ++bin) {
        const float hz = static_cast<float>(bin * kSampleRate) / kNfft;
        float weight = 0.0f;
        if (hz >= left && hz <= center) {
            weight = (hz - left) / (center - left);
        } else if (hz > center && hz <= right) {
            weight = (right - hz) / (right - center);
        }
        sum += power[bin] * weight * area_norm;
    }
    return sum;
}
}  // namespace

extern "C" bool mfcc_init()
{
    for (int i = 0; i < kNfft; ++i) {
        // scipy.signal.get_window("hann", n_fft, fftbins=True)
        g_hann_window[i] =
            0.5f - 0.5f * std::cos(2.0f * kPi * i / kNfft);
    }

    const float min_mel = hz_to_mel(0.0f);
    const float max_mel = hz_to_mel(kSampleRate * 0.5f);
    for (int i = 0; i < kNumMelBins + 2; ++i) {
        g_mel_edges_hz[i] = mel_to_hz(
            min_mel + (max_mel - min_mel) * i / (kNumMelBins + 1));
    }

    g_initialized = true;
    ESP_LOGI(TAG, "librosa log-mel init: sr=%d samples=%d fft=%d hop=%d mel=%d frames=%d",
             kSampleRate, kSampleCount, kNfft, kHopLength,
             kNumMelBins, kNumFrames);
    return true;
}

extern "C" bool mfcc_compute(const int16_t *audio, float *output)
{
    if (audio == nullptr || output == nullptr) {
        return false;
    }
    if (!g_initialized) {
        mfcc_init();
    }

    float max_db = -INFINITY;
    // librosa.feature.mfcc defaults to a 128-bin Slaney mel spectrogram.
    // This model was trained with librosa's default n_mels, not 64.

    for (int frame = 0; frame < kNumFrames; ++frame) {
        if ((frame & 15) == 0) {
            vTaskDelay(1);
        }
        std::memset(g_fft_imag, 0, sizeof(g_fft_imag));
        const int start = frame * kHopLength - kNfft / 2;
        for (int i = 0; i < kNfft; ++i) {
            const int sample = reflect_index(start + i);
            g_fft_real[i] =
                (static_cast<float>(audio[sample]) / 32768.0f) *
                g_hann_window[i];
        }
        fft_radix2(g_fft_real, g_fft_imag);
        for (int bin = 0; bin < kNumFftBins; ++bin) {
            g_power[bin] = g_fft_real[bin] * g_fft_real[bin] +
                           g_fft_imag[bin] * g_fft_imag[bin];
        }
        for (int mel = 0; mel < kNumMelBins; ++mel) {
            const float db =
                10.0f * std::log10(std::max(kAmin, mel_energy(g_power, mel)));
            g_mel_db[mel * kNumFrames + frame] = db;
            max_db = std::max(max_db, db);
        }
    }

    const float floor_db = max_db - kTopDb;
    for (int mfcc = 0; mfcc < kNumMfcc; ++mfcc) {
        if ((mfcc & 3) == 0) {
            vTaskDelay(1);
        }
        const float dct_scale =
            mfcc == 0 ? std::sqrt(1.0f / kNumMelBins)
                      : std::sqrt(2.0f / kNumMelBins);
        double sum = 0.0;
        double sum_squares = 0.0;

        for (int frame = 0; frame < kNumFrames; ++frame) {
            float coefficient = 0.0f;
            for (int mel = 0; mel < kNumMelBins; ++mel) {
                const float log_power =
                    std::max(g_mel_db[mel * kNumFrames + frame], floor_db) -
                    max_db;
                coefficient += log_power * std::cos(
                    kPi * mfcc * (2.0f * mel + 1.0f) /
                    (2.0f * kNumMelBins));
            }
            coefficient *= dct_scale;
            output[mfcc * kNumFrames + frame] = coefficient;
            sum += coefficient;
            sum_squares += static_cast<double>(coefficient) * coefficient;
        }

        const float mean = static_cast<float>(sum / kNumFrames);
        const float variance = static_cast<float>(
            sum_squares / kNumFrames - static_cast<double>(mean) * mean);
        const float stddev = std::sqrt(std::max(variance, 0.0f)) + 1.0e-6f;
        for (int frame = 0; frame < kNumFrames; ++frame) {
            float &value = output[mfcc * kNumFrames + frame];
            value = (value - mean) / stddev;
        }
    }
    return true;
}
