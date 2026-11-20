"""Generate clean studio-quality Vietnamese AI TTS voice prompts for SmartCry ESP32.

Outputs uncompressed 16 kHz, 16-bit signed PCM, mono WAV files into SmartCry-ESP32/sound/
with gentle high-pass filtering and peak normalization tailored for MAX98357A mini speakers.
"""

import argparse
import asyncio
import struct
import wave
from pathlib import Path

import edge_tts
import miniaudio
import numpy as np
from scipy.signal import butter, sosfiltfilt

SAMPLE_RATE = 16000
TARGET_PEAK = 0.94  # -0.5 dBFS: maximum clean loudness without hard clipping
TARGET_RMS = 0.25   # Broadcast speech loudness (~2x louder perceived voice on 3W speaker)
HIGHPASS_HZ = 180.0  # Cut low-end chest resonance that buzzes on unboxed mini 3W speakers

DEFAULT_VOICE = "vi-VN-NamMinhNeural"
DEFAULT_PROMPTS = {
    "hungry.wav": "Chú ý, bé đang khóc, có thể bé đang đói bụng.",
    "belly_pain.wav": "Chú ý, bé đang khóc, có thể bé bị đau bụng.",
    "lonely_scared.wav": "Chú ý, bé đang khóc, bé có thể đang sợ hãi hoặc cần vỗ về.",
    "tired_discomfort.wav": "Chú ý, bé đang khóc, có thể bé đang mệt mỏi hoặc khó chịu.",
}


async def synthesize_mp3(text: str, voice: str, rate: str, retries: int = 4) -> bytes:
    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        try:
            communicate = edge_tts.Communicate(text=text, voice=voice, rate=rate)
            chunks: list[bytes] = []
            async for chunk in communicate.stream():
                if chunk["type"] == "audio":
                    chunks.append(chunk["data"])
            if chunks:
                return b"".join(chunks)
            last_err = RuntimeError(f"No audio bytes received from Edge TTS for: {text!r}")
        except Exception as exc:  # noqa: BLE001
            last_err = exc
        if attempt < retries:
            await asyncio.sleep(1.5 * attempt)
    raise RuntimeError(f"Edge TTS failed after {retries} attempts for {text!r}: {last_err}")


def process_audio(mp3_bytes: bytes) -> np.ndarray:
    decoded = miniaudio.decode(
        mp3_bytes,
        output_format=miniaudio.SampleFormat.SIGNED16,
        nchannels=1,
        sample_rate=SAMPLE_RATE,
    )
    samples = np.frombuffer(decoded.samples, dtype=np.int16).astype(np.float64) / 32768.0
    if samples.size == 0:
        raise RuntimeError("Decoded audio is empty")

    # 1. Remove DC offset and sub-bass below 120 Hz for clean mini-speaker playback
    samples -= np.mean(samples)
    sos = butter(2, HIGHPASS_HZ / (SAMPLE_RATE / 2.0), btype="high", output="sos")
    samples = sosfiltfilt(sos, samples)

    # 2. Trim leading/trailing silence with small 40 ms safety padding
    peak_raw = float(np.max(np.abs(samples)))
    if peak_raw > 0:
        active = np.flatnonzero(np.abs(samples) > peak_raw * 0.015)
        if active.size > 0:
            pad = int(SAMPLE_RATE * 0.04)
            start = max(0, int(active[0]) - pad)
            end = min(samples.size, int(active[-1]) + pad)
            samples = samples[start:end]

    # 3. Loudness boost with transparent soft-knee limiter (tanh) so voice is
    #    loud & punchy on a mini 3W speaker without harsh digital clipping.
    rms = float(np.sqrt(np.mean(samples * samples)))
    if rms > 1e-6:
        samples = samples * (TARGET_RMS / rms)
        samples = np.tanh(samples * 1.4) / np.tanh(1.4)
    peak = float(np.max(np.abs(samples)))
    if peak > 0:
        samples = samples * (TARGET_PEAK / peak)

    # 4. Short fade-in (15 ms) and fade-out (25 ms) to prevent I2S click/pop
    fade_in = min(int(SAMPLE_RATE * 0.015), samples.size // 4)
    fade_out = min(int(SAMPLE_RATE * 0.025), samples.size // 4)
    if fade_in > 1:
        samples[:fade_in] *= np.linspace(0.0, 1.0, fade_in)
    if fade_out > 1:
        samples[-fade_out:] *= np.linspace(1.0, 0.0, fade_out)

    pcm16 = np.clip(np.rint(samples * 32767.0), -32768, 32767).astype("<i2")
    return pcm16


def write_pcm_wav(path: Path, pcm16: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SAMPLE_RATE)
        wav.writeframes(pcm16.tobytes())


def verify_wav_contract(path: Path) -> str:
    with wave.open(str(path), "rb") as wav:
        params = wav.getparams()
        assert params.nchannels == 1, f"Expected mono, got {params.nchannels}"
        assert params.sampwidth == 2, f"Expected 16-bit, got {params.sampwidth}"
        assert params.framerate == SAMPLE_RATE, f"Expected {SAMPLE_RATE} Hz, got {params.framerate}"
        raw = wav.readframes(params.nframes)
    samples = struct.unpack("<" + "h" * (len(raw) // 2), raw)
    peak = max(abs(s) for s in samples)
    rms = (sum(s * s for s in samples) / len(samples)) ** 0.5
    dur = len(samples) / SAMPLE_RATE
    return f"{path.name}: {dur:.2f}s, {path.stat().st_size} bytes, peak={peak}/32767 ({peak/32767*100:.1f}%), rms={rms:.0f}"


async def generate_all(output_dir: Path, voice: str, rate: str) -> None:
    print(f"Generating {len(DEFAULT_PROMPTS)} AI voice prompts using {voice} (rate={rate})...")
    for idx, (filename, text) in enumerate(DEFAULT_PROMPTS.items()):
        if idx > 0:
            await asyncio.sleep(1.0)
        mp3_bytes = await synthesize_mp3(text, voice=voice, rate=rate)
        pcm16 = process_audio(mp3_bytes)
        out_path = output_dir / filename
        write_pcm_wav(out_path, pcm16)
        print("  OK ->", verify_wav_contract(out_path))


def main() -> None:
    root = Path(__file__).resolve().parents[1]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=root / "SmartCry-ESP32" / "sound",
        help="Output directory for generated WAV files",
    )
    parser.add_argument("--voice", default=DEFAULT_VOICE, help="Edge TTS voice name")
    parser.add_argument("--rate", default="+0%", help="Speaking rate adjustment, e.g. -5%%, +0%%, +5%%")
    args = parser.parse_args()
    asyncio.run(generate_all(args.out_dir, voice=args.voice, rate=args.rate))


if __name__ == "__main__":
    main()
