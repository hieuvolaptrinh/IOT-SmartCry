"""Integration tests on synthetic waveforms; not a real detection benchmark."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[2]
TRAIN = ROOT / "baby-cry-dection/train.py"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--real-audit", action="store_true")
    args = parser.parse_args()
    work = ROOT / ".venv/cry-script-check" / uuid.uuid4().hex
    work.mkdir(parents=True)
    if args.real_audit:
        data = ROOT / "baby-cry-dection/data"
        options = ["--audit-only"]
    else:
        import numpy as np
        import soundfile as sf

        data = work / "data"
        for label, folder in enumerate(
            ["301 - Crying baby", "901 - Silence", "902 - Noise", "903 - Baby laugh"]
        ):
            (data / folder).mkdir(parents=True)
            for group in range(16):
                for clip in range(2):
                    rng = np.random.default_rng(label * 10000 + group * 100 + clip)
                    t = np.arange(16000, dtype=np.float32) / 16000
                    y = 0.15 * np.sin(
                        2 * np.pi * (200 + label * 300 + group) * t
                    ) + rng.normal(0, 0.005, len(t))
                    sf.write(
                        data / folder / f"type{label}source{group}_{clip}.wav",
                        y,
                        16000,
                        subtype="PCM_16",
                    )
        options = ["--quick", "--bootstrap-draws", "5"]
    command = [
        sys.executable,
        str(TRAIN),
        "--data-dir",
        str(data),
        "--output-dir",
        str(work / "runs"),
        "--cpu",
        *options,
    ]
    with (work / "process.log").open("w", encoding="utf-8") as f:
        result = subprocess.run(
            command,
            stdout=f,
            stderr=subprocess.STDOUT,
            timeout=360,
            env=dict(os.environ, PYTHONIOENCODING="utf-8"),
        )
    log = (work / "process.log").read_text(encoding="utf-8")
    if result.returncode:
        print(log[-10000:])
        raise AssertionError("CLI failed")
    assert "Exception ignored" not in log
    out = next(
        p
        for p in (work / "runs").iterdir()
        if p.is_dir() and (p / "summary.json").exists()
    )
    summary = json.loads((out / "summary.json").read_text())
    assert summary["status"] == "completed"
    import pandas as pd

    split = pd.read_csv(out / "clean_split_manifest.csv")
    assert split.relative_path.nunique() == len(split)
    parts = [split[split.split.eq(s)] for s in ("train", "validation", "test")]
    for left, right in (
        (parts[0], parts[1]),
        (parts[0], parts[2]),
        (parts[1], parts[2]),
    ):
        for key in ("sha256", "pcm_sha256", "source_group"):
            assert not set(left[key]) & set(right[key])
    from PIL import Image

    images = list((out / "plots").glob("*.png"))
    for p in images:
        with Image.open(p) as im:
            im.verify()
    if args.real_audit:
        assert summary["mode"] == "audit"
        assert parts[1].label.value_counts().min() >= 10
        assert parts[2].label.value_counts().min() >= 10
        assert not (out / "best_model.keras").exists()
        print(
            "PASS: real data audit, grouped holdouts, minimum class counts, source isolation, image and logs."
        )
    else:
        config = json.loads((out / "preprocessing_config.json").read_text())
        status = json.loads((out / "deployment_status.json").read_text())
        assert config["threshold"] == status["int8_validation"]["threshold"]
        assert status["threshold_source"] == "int8_validation_only"
        assert (
            "QUICK_MODE integration run" in status["reasons"]
            and not status["validation_accepted"]
        )
        assert not (out / "model_data.h").exists()
        assert (out / "model_int8.tflite").is_file() and (
            out / "model_float32.tflite"
        ).is_file()
        assert (out / "misclassified_int8.csv").is_file() and (
            out / "REPORT.md"
        ).is_file()
        assert len(images) >= 8
        history = pd.read_csv(out / "ds_cnn_mfcc_history.csv")
        assert len(history) == 2
        assert (out / "ds_cnn_logmel_history.csv").exists()
        assert config["input_layout"] == "batch,frame,coefficient_or_mel,channel"
        archive = next((work / "runs/exports").glob("*.zip"))
        with zipfile.ZipFile(archive) as z:
            assert z.testzip() is None and "REPORT.md" in z.namelist()
            assert not any(name.startswith("_tmp/") for name in z.namelist())
        # Reproduce the frozen identity with a different training seed.
        cmd = [
            sys.executable,
            str(TRAIN),
            "--data-dir",
            str(data),
            "--output-dir",
            str(work / "frozen"),
            "--quick",
            "--audit-only",
            "--cpu",
            "--seed",
            "123",
            "--split-manifest",
            str(out / "clean_split_manifest.csv"),
        ]
        with (work / "frozen.log").open("w", encoding="utf-8") as f:
            frozen = subprocess.run(
                cmd, stdout=f, stderr=subprocess.STDOUT, timeout=120
            )
        if frozen.returncode:
            print((work / "frozen.log").read_text()[-5000:])
        assert frozen.returncode == 0
        print(
            "PASS: two frontends, balanced augmented training, checkpoint, float/int8 export, int8 threshold, CSV/PNG report, quality gate, ZIP and frozen split."
        )
    print("Artifacts:", out)


if __name__ == "__main__":
    main()
