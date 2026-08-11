#include "cry_features.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
constexpr int kSampleRate = 16000;
constexpr int kSampleCount = 16000;
constexpr int kNfft = 512;
constexpr int kWinLength = 480;
constexpr int kHopLength = 320;
constexpr int kFrames = 49;
constexpr int kMelBins = 128;
constexpr int kMfcc = 20;
constexpr int kFftBins = kNfft / 2 + 1;
constexpr float kPi = 3.14159265358979323846f;
constexpr float kAmin = 1.0e-10f;
constexpr float kTopDb = 80.0f;

float g_window[kNfft];
float g_mel_edges[kMelBins + 2];
float g_real[kNfft];
float g_imag[kNfft];
float g_power[kFftBins];
float g_mel_db[kMelBins * kFrames];
bool g_initialized = false;

float hz_to_mel(float hz)
{
    constexpr float f_sp = 200.0f / 3.0f;
    constexpr float min_log_hz = 1000.0f;
    constexpr float min_log_mel = min_log_hz / f_sp;
    constexpr float log_step = 0.0687517774f;  // log(6.4) / 27
    return hz < min_log_hz
               ? hz / f_sp
               : min_log_mel + std::log(hz / min_log_hz) / log_step;
}

float mel_to_hz(float mel)
{
    constexpr float f_sp = 200.0f / 3.0f;
    constexpr float min_log_hz = 1000.0f;
    constexpr float min_log_mel = min_log_hz / f_sp;
    constexpr float log_step = 0.0687517774f;
    return mel < min_log_mel
               ? mel * f_sp
               : min_log_hz * std::exp(log_step * (mel - min_log_mel));
}

void initialize()
{
    std::memset(g_window, 0, sizeof(g_window));
    const int offset = (kNfft - kWinLength) / 2;
    for (int i = 0; i < kWinLength; ++i) {
        // scipy's periodic Hann window, centered and zero-padded to n_fft.
        g_window[offset + i] =
            0.5f - 0.5f * std::cos(2.0f * kPi * i / kWinLength);
    }

    const float min_mel = hz_to_mel(0.0f);
    const float max_mel = hz_to_mel(kSampleRate * 0.5f);
    for (int i = 0; i < kMelBins + 2; ++i) {
        g_mel_edges[i] = mel_to_hz(
            min_mel + (max_mel - min_mel) * i / (kMelBins + 1));
    }
    g_initialized = true;
}

void fft(float *real, float *imag)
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

float mel_energy(int mel)
{
    const float left = g_mel_edges[mel];
    const float center = g_mel_edges[mel + 1];
    const float right = g_mel_edges[mel + 2];
    const float area_norm = 2.0f / (right - left);
    float sum = 0.0f;
    for (int bin = 0; bin < kFftBins; ++bin) {
        const float hz = static_cast<float>(bin * kSampleRate) / kNfft;
        float weight = 0.0f;
        if (hz >= left && hz <= center) {
            weight = (hz - left) / (center - left);
        } else if (hz > center && hz <= right) {
            weight = (right - hz) / (right - center);
        }
        sum += g_power[bin] * weight * area_norm;
    }
    return sum;
}
}  // namespace

extern "C" bool cry_features_compute(const int16_t *audio, float *output)
{
    if (!audio || !output) {
        return false;
    }
    if (!g_initialized) {
        initialize();
    }

    float max_db = -INFINITY;
    for (int frame = 0; frame < kFrames; ++frame) {
        if ((frame & 7) == 0) {
            taskYIELD();
        }
        std::memset(g_imag, 0, sizeof(g_imag));
        const int start = frame * kHopLength;
        for (int i = 0; i < kNfft; ++i) {
            g_real[i] =
                (static_cast<float>(audio[start + i]) / 32768.0f) * g_window[i];
        }
        fft(g_real, g_imag);
        for (int bin = 0; bin < kFftBins; ++bin) {
            g_power[bin] = g_real[bin] * g_real[bin] +
                           g_imag[bin] * g_imag[bin];
        }
        for (int mel = 0; mel < kMelBins; ++mel) {
            const float db =
                10.0f * std::log10(std::max(kAmin, mel_energy(mel)));
            g_mel_db[mel * kFrames + frame] = db;
            max_db = std::max(max_db, db);
        }
    }

    const float floor_db = max_db - kTopDb;
    for (int mfcc = 0; mfcc < kMfcc; ++mfcc) {
        const float scale = mfcc == 0 ? std::sqrt(1.0f / kMelBins)
                                      : std::sqrt(2.0f / kMelBins);
        double sum = 0.0;
        double sum_squares = 0.0;
        for (int frame = 0; frame < kFrames; ++frame) {
            float coefficient = 0.0f;
            for (int mel = 0; mel < kMelBins; ++mel) {
                const float log_power =
                    std::max(g_mel_db[mel * kFrames + frame], floor_db) - max_db;
                coefficient += log_power * std::cos(
                    kPi * mfcc * (2.0f * mel + 1.0f) / (2.0f * kMelBins));
            }
            coefficient *= scale;
            output[frame * kMfcc + mfcc] = coefficient;
            sum += coefficient;
            sum_squares += static_cast<double>(coefficient) * coefficient;
        }

        const float mean = static_cast<float>(sum / kFrames);
        const float variance = static_cast<float>(
            sum_squares / kFrames - static_cast<double>(mean) * mean);
        const float stddev = std::sqrt(std::max(variance, 0.0f)) + 1.0e-6f;
        for (int frame = 0; frame < kFrames; ++frame) {
            float &value = output[frame * kMfcc + mfcc];
            value = (value - mean) / stddev;
        }
    }
    return true;
}
