#include "cry_features.h"
#include "cry_model_config.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

namespace {
constexpr int kSampleRate = CRY_MODEL_SAMPLE_RATE;
constexpr int kSampleCount = CRY_MODEL_SAMPLES;
constexpr int kNfft = CRY_MODEL_NFFT;
constexpr int kWinLength = CRY_MODEL_WIN_LENGTH;
constexpr int kHopLength = CRY_MODEL_HOP;
constexpr int kFrames = CRY_MODEL_FRAMES;
constexpr int kMelBins = CRY_MODEL_MEL_BINS;
constexpr int kMfcc = CRY_MODEL_FEATURE_BINS;
static_assert((kFrames - 1) * kHopLength + (CRY_MODEL_USE_YAMNET ? kWinLength : kNfft) <= kSampleCount, "DSP window exceeds audio buffer");
constexpr int kFftBins = kNfft / 2 + 1;
constexpr float kPi = 3.14159265358979323846f;
constexpr float kAmin = 1.0e-10f;
constexpr float kTopDb = 80.0f;

float g_window[kNfft];
float g_mel_edges[kMelBins + 2];
float g_real[kNfft];
float g_imag[kNfft];
float g_power[kFftBins];
float g_twiddle_real[kNfft / 2];
float g_twiddle_imag[kNfft / 2];
#if !CRY_MODEL_USE_YAMNET
float g_mel_db[kMelBins * kFrames];
#endif
// Sparse triangular filters: an FFT bin belongs to at most two mel bands.
float g_filter_weights[2 * kFftBins];
int g_filter_offsets[kMelBins];
int g_filter_first[kMelBins];
int g_filter_last[kMelBins];
bool g_initialized = false;

float hz_to_mel(float hz)
{
#if CRY_MODEL_USE_YAMNET
    return 1127.0f * std::log1p(hz / 700.0f);
#else
    constexpr float f_sp = 200.0f / 3.0f;
    constexpr float min_log_hz = 1000.0f;
    constexpr float min_log_mel = min_log_hz / f_sp;
    constexpr float log_step = 0.0687517774f;  // log(6.4) / 27
    return hz < min_log_hz
               ? hz / f_sp
               : min_log_mel + std::log(hz / min_log_hz) / log_step;
#endif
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
    const int offset = CRY_MODEL_USE_YAMNET ? 0 : (kNfft - kWinLength) / 2;
    for (int i = 0; i < kWinLength; ++i) {
        // scipy's periodic Hann window, centered and zero-padded to n_fft.
        g_window[offset + i] =
            static_cast<float>(0.5 - 0.5 * std::cos(6.28318530717958647692 * i / kWinLength));
    }
    for (int i = 0; i < kNfft / 2; ++i) {
        const double angle = 6.28318530717958647692 * i / kNfft;
        g_twiddle_real[i] = static_cast<float>(std::cos(angle));
        g_twiddle_imag[i] = static_cast<float>(std::sin(angle));
    }

    const float min_mel = hz_to_mel(CRY_MODEL_MEL_MIN_HZ);
    const float max_mel = hz_to_mel(CRY_MODEL_MEL_MAX_HZ);
    for (int i = 0; i < kMelBins + 2; ++i) {
        const float mel = min_mel + (max_mel - min_mel) * i / (kMelBins + 1);
        g_mel_edges[i] = CRY_MODEL_USE_YAMNET ? mel : mel_to_hz(mel);
    }
    int offset_weights = 0;
    for (int mel = 0; mel < kMelBins; ++mel) {
        g_filter_offsets[mel] = offset_weights;
        g_filter_first[mel] = g_filter_last[mel] = 0;
        const float left = g_mel_edges[mel], center = g_mel_edges[mel+1], right = g_mel_edges[mel+2];
        const float norm = CRY_MODEL_USE_YAMNET ? 1.0f : 2.0f / (right-left);
        bool found = false;
        for (int bin = 0; bin < kFftBins; ++bin) {
            const float hz = static_cast<float>(bin*kSampleRate) / kNfft;
            const float coordinate = CRY_MODEL_USE_YAMNET ? hz_to_mel(hz) : hz;
            const float weight = std::max(0.0f, std::min((coordinate-left)/(center-left), (right-coordinate)/(right-center))) * norm;
            if (weight > 0) {
                if (offset_weights >= 2*kFftBins) return;
                if (!found) { g_filter_first[mel] = bin; found = true; }
                g_filter_last[mel] = bin + 1;
                g_filter_weights[offset_weights++] = weight;
            }
        }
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
        for (int base = 0; base < kNfft; base += len) {
            for (int i = 0; i < len / 2; ++i) {
                // Precomputed twiddles avoid cumulative recurrence error in
                // low-energy bins before YAMNet's natural logarithm.
                const float wr = g_twiddle_real[i * (kNfft / len)];
                const float wi = g_twiddle_imag[i * (kNfft / len)];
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
            }
        }
    }
}

float mel_energy(int mel)
{
    float sum = 0.0f;
    for (int bin = g_filter_first[mel]; bin < g_filter_last[mel]; ++bin) {
        sum += g_power[bin] * g_filter_weights[g_filter_offsets[mel] + bin - g_filter_first[mel]];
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
        if (!g_initialized) return false;
    }

#if !CRY_MODEL_USE_YAMNET
    float max_db = -INFINITY;
#endif
    for (int frame = 0; frame < kFrames; ++frame) {
        if ((frame & 7) == 0) {
            taskYIELD();
        }
        std::memset(g_imag, 0, sizeof(g_imag));
        std::memset(g_real, 0, sizeof(g_real));
        const int start = frame * kHopLength;
        for (int i = 0; i < (CRY_MODEL_USE_YAMNET ? kWinLength : kNfft); ++i) {
            g_real[i] =
                (static_cast<float>(audio[start + i]) / 32768.0f) * g_window[i];
        }
        fft(g_real, g_imag);
        for (int bin = 0; bin < kFftBins; ++bin) {
            g_power[bin] = g_real[bin] * g_real[bin] +
                           g_imag[bin] * g_imag[bin];
#if CRY_MODEL_USE_YAMNET
            g_power[bin] = std::sqrt(g_power[bin]);
#endif
        }
        for (int mel = 0; mel < kMelBins; ++mel) {
            const float db =
                CRY_MODEL_USE_YAMNET ? std::log(mel_energy(mel) + CRY_MODEL_LOG_OFFSET) :
                10.0f * std::log10(std::max(kAmin, mel_energy(mel)));
#if CRY_MODEL_USE_YAMNET
            output[frame * kMelBins + mel] = db;
#else
            g_mel_db[mel * kFrames + frame] = db;
            max_db = std::max(max_db, db);
#endif
        }
    }

#if !CRY_MODEL_USE_YAMNET
    const float floor_db = max_db - kTopDb;
#if CRY_MODEL_USE_LOGMEL
    for (int frame = 0; frame < kFrames; ++frame) {
        for (int mel = 0; mel < kMelBins; ++mel) {
            // Python log-mel uses ref=1.0; do NOT subtract the example maximum.
            const float value = std::max(g_mel_db[mel * kFrames + frame], floor_db);
            output[frame * kMelBins + mel] = (value - CRY_MODEL_TRAIN_MEAN) / CRY_MODEL_TRAIN_STD;
        }
    }
#else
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
#endif
#endif
    return true;
}
