# SmartCry audio standard

This directory contains the normalized playback library for SmartCry.

## Canonical formats

- AI input: WAV, PCM signed 16-bit little-endian, 16 kHz, mono, 1 second
  (16,000 samples). This matches `baby-cry-dection/output/preprocessing_config.json`.
- Device playback: WAV, PCM signed 16-bit little-endian, 16 kHz, mono.
- Long-form distribution (mobile/backend only): AAC or MP3, 44.1 kHz, 96–192
  kbps. Decode and resample before sending to the ESP32.

Files are grouped into `alerts`, `lullabies`, and `noise`. `manifest.json` is the
source of truth for category, playback behavior, volume, duration, and license.
All included sounds are deterministically synthesized by
`tools/generate_audio_library.py`, so they have no third-party copyright.

## Safety defaults

- The volume values in the manifest are software defaults, not calibrated SPL.
- Calibrate the final speaker at the baby's position and keep it at or below
  50 dBA for continuous sleep sounds.
- Alerts target the caregiver device. Do not play alerts beside the crib by
  default.
- Noise stops after 30 minutes unless the caregiver explicitly restarts it.
- Playback must apply the fade values from the manifest and never jump directly
  to full scale.

## Rebuild and validate

```powershell
python tools/generate_audio_library.py
python tools/audio_standard.py validate audio-library
python tools/audio_standard.py normalize input.wav output.wav
```

Normalization requires `ffmpeg`; validation uses only the Python standard
library.
