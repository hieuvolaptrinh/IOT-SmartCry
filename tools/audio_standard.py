"""Normalize and validate SmartCry WAV assets."""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import wave
from pathlib import Path

RATE, CHANNELS, WIDTH = 16_000, 1, 2


def validate(root: Path) -> int:
    manifest_path = root / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    errors: list[str] = []
    for track in manifest["tracks"]:
        path = root / track["file"]
        if not path.is_file():
            errors.append(f"missing: {track['file']}")
            continue
        try:
            with wave.open(str(path), "rb") as wav:
                actual = (wav.getframerate(), wav.getnchannels(), wav.getsampwidth(), wav.getcomptype())
                expected = (RATE, CHANNELS, WIDTH, "NONE")
                if actual != expected:
                    errors.append(f"invalid format: {track['file']} {actual}, expected {expected}")
                track["duration_seconds"] = round(wav.getnframes() / wav.getframerate(), 3)
        except (wave.Error, EOFError) as exc:
            errors.append(f"invalid WAV: {track['file']}: {exc}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Validated {len(manifest['tracks'])} SmartCry audio files")
    return 0


def normalize(source: Path, destination: Path) -> int:
    destination.parent.mkdir(parents=True, exist_ok=True)
    command = ["ffmpeg", "-y", "-i", str(source), "-ac", "1", "-ar", str(RATE),
               "-c:a", "pcm_s16le", "-af", "highpass=f=40,alimiter=limit=0.891",
               str(destination)]
    return subprocess.run(command, check=False).returncode


def main() -> int:
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    check = commands.add_parser("validate")
    check.add_argument("root", type=Path)
    convert = commands.add_parser("normalize")
    convert.add_argument("source", type=Path)
    convert.add_argument("destination", type=Path)
    args = parser.parse_args()
    return validate(args.root) if args.command == "validate" else normalize(args.source, args.destination)


if __name__ == "__main__":
    raise SystemExit(main())
