"""Generate the copyright-free reference audio library using stdlib only."""
from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path

RATE = 16_000
ROOT = Path(__file__).resolve().parents[1] / "audio-library"


def save(relative: str, samples: list[float]) -> None:
    path = ROOT / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    peak = max(1.0, max(abs(x) for x in samples))
    pcm = (struct.pack("<h", int(max(-1, min(1, x / peak)) * 32767)) for x in samples)
    with wave.open(str(path), "wb") as wav:
        wav.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
        wav.writeframes(b"".join(pcm))


def tone(notes: list[tuple[float, float]], gain: float = .45) -> list[float]:
    out: list[float] = []
    for frequency, seconds in notes:
        count = int(RATE * seconds)
        fade = max(1, min(int(.04 * RATE), count // 3))
        for i in range(count):
            envelope = min(1.0, i / fade, (count - i - 1) / fade)
            out.append(gain * envelope * math.sin(2 * math.pi * frequency * i / RATE))
    return out


def noise(kind: str, seconds: int = 30) -> list[float]:
    rng = random.Random(20260811)
    out, pink = [], 0.0
    for i in range(RATE * seconds):
        white = rng.uniform(-1, 1)
        pink = .985 * pink + .015 * white
        value = white * .11 if kind == "white" else pink * .55
        edge = min(1.0, i / (3 * RATE), (RATE * seconds - i - 1) / (3 * RATE))
        out.append(value * max(0.0, edge))
    return out


def main() -> None:
    save("alerts/cry_detected.wav", tone([(880, .18), (0, .08), (1175, .28)]))
    save("alerts/device_offline.wav", tone([(660, .22), (0, .08), (440, .38)]))
    save("alerts/low_battery.wav", tone([(523, .16), (0, .10), (523, .16)]))
    melody = [(261.63, .75), (329.63, .75), (392.00, 1.5), (329.63, .75),
              (293.66, .75), (261.63, 1.5)]
    save("lullabies/gentle_cradle.wav", tone(melody * 5, .22))
    save("noise/white_noise.wav", noise("white"))
    save("noise/pink_noise.wav", noise("pink"))
    heartbeat = []
    for i in range(RATE * 30):
        phase = (i / RATE) % 1.0
        pulse = math.exp(-80 * phase) + .55 * math.exp(-100 * max(0, phase - .18)) if phase < .35 else 0
        edge = min(1.0, i / (3 * RATE), (RATE * 30 - i - 1) / (3 * RATE))
        heartbeat.append(.35 * pulse * math.sin(2 * math.pi * 70 * i / RATE) * max(0, edge))
    save("noise/heartbeat.wav", heartbeat)


if __name__ == "__main__":
    main()
