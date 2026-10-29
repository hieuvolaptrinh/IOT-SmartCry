"""Validate notebook syntax, audit real data, or smoke-test training/export.

Run from the repo root or baby-emotion directory:
  python baby-emotion/tools/validate_notebook.py --mode static
  python baby-emotion/tools/validate_notebook.py --mode audit
  python baby-emotion/tools/validate_notebook.py --mode smoke

Smoke uses generated waveforms and writes only beneath .venv/emotion-validation-work.
Synthetic scores test plumbing, not baby-state recognition quality.
"""

import argparse
import ast
import json
import os
import tempfile
from pathlib import Path
import uuid

ROOT = Path(__file__).resolve().parents[2]
NOTEBOOK = ROOT / "baby-emotion" / "train.ipynb"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--mode", choices=["static", "audit", "smoke"], default="static"
    )
    args = parser.parse_args()
    notebook = json.loads(NOTEBOOK.read_text(encoding="utf-8"))
    assert notebook["nbformat"] == 4
    ids = [c["id"] for c in notebook["cells"]]
    assert len(ids) == len(set(ids))
    sources = []
    for i, cell in enumerate(notebook["cells"]):
        if cell["cell_type"] != "code":
            continue
        source = "".join(cell["source"])
        if any(line.startswith("%") for line in source.splitlines()):
            continue
        ast.parse(source)
        assert cell["execution_count"] is None and cell["outputs"] == []
        sources.append((i, source))
    print(
        f"PASS: {len(sources)} Python cells parse; IDs/output metadata valid.",
        flush=True,
    )
    if args.mode == "static":
        return

    os.environ.setdefault("MPLBACKEND", "Agg")
    os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
    # Keep notebook caches in the test workspace too.
    work = ROOT / ".venv" / "emotion-validation-work"
    work.mkdir(parents=True, exist_ok=True)
    # Keras creates temporary HDF5 files while saving .keras archives. Keep these
    # in the writable workspace, including under restricted desktop runners.
    scratch = work / "tmp"
    scratch.mkdir(exist_ok=True)
    tempfile.tempdir = str(scratch)
    for name in ("TMP", "TEMP", "TMPDIR"):
        os.environ[name] = str(scratch)
    os.environ.setdefault("NUMBA_CACHE_DIR", str(work / "numba-cache"))
    os.environ.setdefault("MPLCONFIGDIR", str(work / "matplotlib"))
    import numpy as np
    import soundfile as sf

    if args.mode == "smoke":
        dataset = work / ("synthetic_" + uuid.uuid4().hex) / "dataset"
        classes = ["belly_pain", "hungry", "lonely_scared", "tired_discomfort"]
        codes = ["bp", "hu", "lo", "dc"]
        # Twelve source groups per class; two distinct clips per source.
        for label, (name, code) in enumerate(zip(classes, codes)):
            folder = dataset / name
            folder.mkdir(parents=True)
            for group in range(12):
                uid = uuid.UUID(int=1 + label * 100 + group)
                for clip in range(2):
                    rng = np.random.default_rng(label * 1000 + group * 10 + clip)
                    t = np.arange(16000, dtype=np.float32) / 16000
                    y = 0.15 * np.sin(2 * np.pi * (180 + 200 * label + group) * t)
                    y += rng.normal(0, 0.005, len(t))
                    sf.write(
                        folder / f"{uid}-{clip}-{code}.wav", y, 16000, subtype="PCM_16"
                    )
    else:
        dataset = ROOT / "baby-emotion" / "dataset"

    namespace = {"__name__": "__notebook_validation__"}
    for index, source in sources:
        source = source.replace(
            "DATASET_DIR_OVERRIDE = None", f"DATASET_DIR_OVERRIDE = {str(dataset)!r}"
        )
        source = source.replace(
            "OUTPUT_ROOT_OVERRIDE = None",
            f"OUTPUT_ROOT_OVERRIDE = {str(work / args.mode)!r}",
        )
        if args.mode == "smoke":
            source = source.replace("QUICK_MODE = False", "QUICK_MODE = True")
        print(f"Execute cell {index}", flush=True)
        exec(compile(source, f"{NOTEBOOK}:cell{index}", "exec"), namespace)
        if args.mode == "audit" and "split_fingerprint" in namespace:
            print("PASS: actual dataset audit + group split.", flush=True)
            print("Audit artifacts:", namespace["OUTPUT_DIR"])
            return

    # These regressions catch the previous first-epoch checkpoint and one-label export bugs.
    improved = namespace["checkpoint_improved"]
    assert improved(0.25, 0.9, 0.25, 1.0)
    assert improved(0.30, 1.5, 0.25, 0.9)
    assert not improved(0.20, 0.1, 0.25, 0.9)
    assert not improved(0.25, 1.1, 0.25, 1.0)
    cfg = namespace["CFG"]
    perfect = np.eye(cfg.NUM_CLASSES) * 4
    metrics = namespace["multiclass_metrics"](np.arange(cfg.NUM_CLASSES), perfect)
    assert metrics["macro_f1"] == 1.0
    collapsed = namespace["multiclass_metrics"](
        np.arange(cfg.NUM_CLASSES), np.tile([0, 3, 0, 0], (4, 1))
    )
    assert namespace["quality_reasons"](collapsed, 0.1)

    sequence = namespace["BalancedAudioSequence"](
        namespace["train_df"], "mfcc", {"mean": 0.0, "std": 1.0}
    )
    X, y = sequence[0]
    assert X.shape == (cfg.BATCH_SIZE, cfg.STUDENT_N_MFCC, cfg.STUDENT_FRAMES, 1)
    assert np.all(np.bincount(y, minlength=4) == cfg.BATCH_SIZE // 4)
    X2, y2 = sequence[0]
    assert np.array_equal(X, X2) and np.array_equal(y, y2)
    sequence.on_epoch_end()
    X3, _ = sequence[0]
    assert not np.array_equal(X, X3)

    output = namespace["OUTPUT_DIR"]
    status = json.loads((output / "deployment_status.json").read_text(encoding="utf-8"))
    assert not status["validation_accepted"]
    assert "QUICK_MODE smoke run" in status["reasons"]
    assert not (output / "emotion_student_data.h").exists()
    config = json.loads(
        (output / "student_preprocessing_config.json").read_text(encoding="utf-8")
    )
    assert config["classes"] == cfg.CLASSES and config["center"] is False
    pcm = (
        np.fromfile(output / "frontend_reference.pcm", dtype="<i2").astype(np.float32)
        / 32768.0
    )
    expected = namespace["normalize_feature"](
        namespace["raw_feature"](pcm, config["feature"]),
        config["feature"],
        config["train_statistics"],
    )
    assert np.array_equal(np.load(output / "frontend_reference_features.npy"), expected)
    assert set(namespace["y_train"][namespace["calibration_idx"]]) == {0, 1, 2, 3}
    print(
        "PASS: two-candidate fit, checkpoint reload, float/int8 export, test report, balanced augmentation, "
        "quality gate, four-class mapping and PCM/frontend fixture.",
        flush=True,
    )
    print("Smoke artifacts:", output)


if __name__ == "__main__":
    main()
