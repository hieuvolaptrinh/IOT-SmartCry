"""Integration checks for standalone train.py (generated audio, never a real F1 evaluation)."""

import argparse
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[2]
TRAIN = ROOT / "baby-emotion" / "train.py"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=["smoke", "audit"], default="smoke")
    args = parser.parse_args()
    work = ROOT / ".venv" / "emotion-script-validation" / uuid.uuid4().hex
    work.mkdir(parents=True)
    spec = importlib.util.spec_from_file_location("smartcry_train_validation", TRAIN)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    assert "tensorflow" not in sys.modules, (
        "Importing train.py must not start TensorFlow/training."
    )
    help_result = subprocess.run(
        [sys.executable, str(TRAIN), "--help"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    assert help_result.returncode == 0 and "--audit-only" in help_result.stdout
    bad = subprocess.run(
        [sys.executable, str(TRAIN), "--batch-size", "7"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    assert bad.returncode == 2 and "divisible by four" in bad.stderr

    if args.mode == "smoke":
        import numpy as np
        import soundfile as sf

        data = work / "dataset"
        classes = ["belly_pain", "hungry", "lonely_scared", "tired_discomfort"]
        for label, (name, code) in enumerate(zip(classes, ["bp", "hu", "lo", "dc"])):
            folder = data / name
            folder.mkdir(parents=True)
            for group in range(12):
                identity = uuid.UUID(int=1 + label * 100 + group)
                for clip in range(2):
                    rng = np.random.default_rng(label * 1000 + group * 10 + clip)
                    t = np.arange(16000, dtype=np.float32) / 16000
                    y = 0.15 * np.sin(
                        2 * np.pi * (180 + 200 * label + group) * t
                    ) + rng.normal(0, 0.005, len(t))
                    sf.write(
                        folder / f"{identity}-{clip}-{code}.wav",
                        y,
                        16000,
                        subtype="PCM_16",
                    )
        extra = ["--quick", "--tensorboard", "--bootstrap-draws", "4"]
    else:
        data = ROOT / "baby-emotion" / "dataset"
        extra = ["--audit-only"]
    command = [
        sys.executable,
        str(TRAIN),
        "--data-dir",
        str(data),
        "--output-dir",
        str(work / "runs"),
        "--cpu",
        *extra,
    ]
    env = dict(os.environ, PYTHONIOENCODING="utf-8")
    with (work / "process.log").open("w", encoding="utf-8") as handle:
        process = subprocess.run(
            command, stdout=handle, stderr=subprocess.STDOUT, env=env, timeout=420
        )
    if process.returncode:
        print((work / "process.log").read_text(encoding="utf-8")[-9000:])
        raise AssertionError(
            f"CLI failed with code {process.returncode}; log={work / 'process.log'}"
        )
    assert "Exception ignored in atexit" not in (work / "process.log").read_text(
        encoding="utf-8"
    )
    outputs = [
        p for p in (work / "runs").iterdir() if p.is_dir() and p.name != "exports"
    ]
    assert len(outputs) == 1
    output = outputs[0]
    summary = json.loads((output / "summary.json").read_text(encoding="utf-8"))
    assert summary["status"] == "completed"
    log = (output / "train.log").read_text(encoding="utf-8")
    assert "Configure runtime" in log and "Split independent source groups" in log
    figures = list((output / "plots").glob("*.png"))
    from PIL import Image

    for figure in figures:
        with Image.open(figure) as image:
            image.verify()
    manifest = json.loads(
        (output / "artifact_manifest.json").read_text(encoding="utf-8")
    )
    assert "train.log" in manifest and "summary.json" in manifest
    assert not any(key.startswith("_tmp/") for key in manifest)

    if args.mode == "audit":
        assert summary["mode"] == "audit" and len(figures) == 2
        assert not (output / "emotion_student.keras").exists()
        print(
            "PASS: real-data audit, split, persistent logs, distribution plots, manifest."
        )
    else:
        assert len(figures) >= 16, [p.name for p in figures]
        for feature in ("mfcc", "logmel"):
            assert (output / f"student_{feature}_hard_history.csv").is_file()
            assert (output / "plots" / f"training_student_{feature}_hard.png").is_file()
        assert (output / "REPORT.md").is_file()
        assert (output / "test_predictions_student_int8.csv").is_file()
        assert (output / "misclassified_student_int8.csv").is_file()
        assert (output / "emotion_student_int8.tflite").is_file()
        assert not (output / "emotion_student_data.h").exists()
        assert "Checkpoint updated" in log and "epoch=1/2" in log
        assert list((output / "tensorboard").rglob("events.out.tfevents.*"))
        status = json.loads(
            (output / "deployment_status.json").read_text(encoding="utf-8")
        )
        assert (
            not status["validation_accepted"]
            and "QUICK_MODE smoke run" in status["reasons"]
        )
        archive = next((work / "runs" / "exports").glob("*.zip"))
        with zipfile.ZipFile(archive) as package:
            assert package.testzip() is None
            assert (
                "REPORT.md" in package.namelist()
                and "plots/confusion_student_int8.png" in package.namelist()
            )
            assert not any(path.startswith("_tmp/") for path in package.namelist())
        # Frozen split must be usable from the CLI even when the training seed changes.
        frozen_command = [
            sys.executable,
            str(TRAIN),
            "--data-dir",
            str(data),
            "--output-dir",
            str(work / "frozen"),
            "--quick",
            "--cpu",
            "--audit-only",
            "--seed",
            "99",
            "--split-manifest",
            str(output / "clean_split_manifest.csv"),
        ]
        with (work / "frozen.log").open("w", encoding="utf-8") as handle:
            frozen = subprocess.run(
                frozen_command,
                stdout=handle,
                stderr=subprocess.STDOUT,
                env=env,
                timeout=120,
            )
        if frozen.returncode:
            print((work / "frozen.log").read_text(encoding="utf-8")[-5000:])
        assert frozen.returncode == 0
        frozen_output = next((work / "frozen").iterdir())
        identity = json.loads(
            (output / "split_identity.json").read_text(encoding="utf-8")
        )
        reused = json.loads(
            (frozen_output / "split_identity.json").read_text(encoding="utf-8")
        )
        assert identity["sha256"] == reused["sha256"]
        print(
            f"PASS: standalone CLI, two-candidate training, TensorBoard, float/int8 export, {len(figures)} figures, "
            "prediction CSVs, report, quality gate, ZIP, frozen split reuse."
        )
    print("Artifacts:", output)


if __name__ == "__main__":
    main()
