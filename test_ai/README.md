# CrySense Lab

Local demo for real CrySense TFLite inference. The Next.js app uses models and
reports from the parent repository, with a resident Python worker on the host CPU.
No cloud AI service or API key is required.

## Start on Windows

Requires Node.js 20.9+ and Python 3.10–3.12 x64 (TensorFlow 2.18.1).

```powershell
cd D:\IT\IOT-SmartCry\test_ai
py -3.11 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r python\requirements.txt
npm ci
npm run dev -- --hostname 127.0.0.1
```

Open http://localhost:3000. When dependencies are already installed, only the last
command is needed. Python is detected at `.venv/Scripts/python.exe` on Windows or
`.venv/bin/python` on Linux/macOS. Set `CRYSENSE_PYTHON` for another compatible
Python environment. Run Next from this directory.

## Demo

1. Select a held-out sample, upload audio, or record up to 60 seconds.
2. Choose detector, INT8/Float32 and threshold. Press **Phân tích âm thanh**.
3. Inspect waveform, log-mel preview, one-second cry scores, five-second group
   scores, source audio properties, DSP/inference timing and per-window details.
4. Export JSON/CSV, or open **Thông số & đánh giá model** for test metrics,
   confusion matrices, class reports, dataset counts, confidence intervals,
   DSP contracts and deployment status.

Microphone use requires localhost or HTTPS and the user's permission. Files are
limited to 20 MiB and 60 seconds. FFmpeg is supplied by `imageio-ffmpeg`. Uploads
are deleted after processing. Inference is serialized and has a 120-second timeout.
Restart Next after changing `python/worker.py` or replacing model artifacts.
Use this as a local demo, not a publicly exposed multi-user inference server.

## Models

| Purpose | Artifact directory | Input |
| --- | --- | --- |
| Default YAMNet prefix4 + extra cries | `../baby-cry-dection/output_v4_transfer_extra/20261030T053545_884140Z` | 1 s, 16 kHz, YAMNet log-mel, 98 × 64 × 1 |
| Alternative DS-CNN Recall | `../baby-cry-dection/output_v4_recall/20261030T050110_610697Z` | 1 s, 16 kHz, log-mel, 49 × 40 × 1 |
| DS-CNN four-group MFCC | `../baby-emotion/output_v3_4class/20261029T173658_011411Z` | 5 s, 16 kHz, MFCC, 20 × 309 × 1 |

Both formats use real TFLite artifacts. INT8 input uses round-to-nearest-even and
clipping; outputs are dequantized and group logits receive stable softmax. DSP
follows exported contracts, verified against reference PCM/features. There is no
peak normalization or AGC.

The detector runs on non-overlapping one-second windows and right-pads the tail
with zero. A file is positive when any window crosses the chosen threshold. The
classifier runs only on five-second windows overlapping positive detector windows;
short windows are padded. Group scores are the unweighted mean of window softmax
scores. This demo aggregation is not the ESP32 confirmation state machine.

Saved model metrics use center-cropped evaluation windows; scanning whole files
can produce different aggregate decisions. Supplied test samples are not
independent prospective validation. Threshold changes do not alter saved metrics.
Confidence scores are not calibrated probabilities of real needs. Detectors have
not passed the project's validation gate; actual precision, recall and FPR are
visible. Four-group labels are research suggestions, not medical diagnoses.

## Verification

```powershell
.\.venv\Scripts\python.exe python\test_inference.py -v
node --test scripts\smoke-test.mjs
npx tsc --noEmit
npm run build
```

Start the demo server before the HTTP tests. Python checks cover reference DSP for
all three models, stored test predictions, silence gating and short-input padding.
HTTP checks cover real inference for both detectors/formats and invalid inputs.
No training artifacts are changed.
