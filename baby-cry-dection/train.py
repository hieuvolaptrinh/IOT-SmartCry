"""Standalone cry/non-cry training. Install requirements.txt, then run --help."""

from __future__ import annotations

import argparse
import contextlib
from datetime import datetime, timezone
import hashlib
import json
import logging
import os
from pathlib import Path
import sys
import tempfile
import threading
import time
import zipfile

FOLDERS = ["301 - Crying baby", "901 - Silence", "902 - Noise", "903 - Baby laugh"]
NAMES = ["non_cry", "cry"]


class Tee:
    def __init__(self, console, file, lock):
        self.console, self.file, self.lock = console, file, lock

    def write(self, text):
        with self.lock:
            self.console.write(text)
            if not self.file.closed:
                self.file.write(text.replace("\r", "\n"))
                self.file.flush()
        return len(text)

    def flush(self):
        self.console.flush()
        if not self.file.closed:
            self.file.flush()

    def close(self):
        pass

    def isatty(self):
        return False

    @property
    def closed(self):
        return False

    @property
    def encoding(self):
        return getattr(self.console, "encoding", "utf-8")


def arguments(argv=None):
    here = Path(__file__).resolve().parent
    p = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.ArgumentDefaultsHelpFormatter
    )
    p.add_argument("--data-dir", type=Path, default=here / "data")
    p.add_argument("--output-dir", type=Path, default=here / "output_v3")
    p.add_argument(
        "--features", nargs="+", choices=["mfcc", "logmel"], default=["mfcc", "logmel"]
    )
    p.add_argument(
        "--architectures", nargs="+", choices=["ds_cnn", "tiny_cnn"], default=["ds_cnn"]
    )
    p.add_argument("--epochs", type=int, default=None)
    p.add_argument("--batch-size", type=int, default=32)
    p.add_argument("--min-epochs", type=int, default=None)
    p.add_argument("--patience", type=int, default=12)
    p.add_argument("--learning-rate", type=float, default=5e-4)
    p.add_argument("--duration", type=float, choices=[1.0, 2.0], default=1.0)
    p.add_argument("--min-recall", type=float, default=0.90)
    p.add_argument("--min-precision", type=float, default=0.80)
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--split-seed", type=int, default=42)
    p.add_argument(
        "--split-manifest", type=Path, help="Reuse a v3 clean_split_manifest.csv"
    )
    p.add_argument(
        "--source-groups", type=Path, help="Verified relative_path,source_group CSV"
    )
    p.add_argument("--bootstrap-draws", type=int, default=None)
    p.add_argument("--cpu", action="store_true")
    p.add_argument(
        "--quick",
        action="store_true",
        help="Two-epoch integration test; never deployment accepted",
    )
    p.add_argument("--audit-only", action="store_true")
    p.add_argument("--no-zip", action="store_true")
    a = p.parse_args(argv)
    a.epochs = a.epochs if a.epochs is not None else (2 if a.quick else 80)
    a.min_epochs = (
        a.min_epochs
        if a.min_epochs is not None
        else min(a.epochs, 1 if a.quick else 15)
    )
    a.bootstrap_draws = (
        a.bootstrap_draws
        if a.bootstrap_draws is not None
        else (30 if a.quick else 1000)
    )
    if min(a.epochs, a.batch_size, a.min_epochs, a.patience, a.bootstrap_draws) < 1:
        p.error("Epochs, batch, patience and draws must be positive")
    if a.batch_size % 2:
        p.error("--batch-size must be even")
    if a.min_epochs > a.epochs:
        p.error("--min-epochs cannot exceed --epochs")
    if not 0 < a.learning_rate < float("inf"):
        p.error("Learning rate must be finite and positive")
    if not 0 < a.min_recall <= 1 or not 0 < a.min_precision <= 1:
        p.error("Precision/recall targets must be in (0,1]")
    if min(a.seed, a.split_seed) < 0 or max(a.seed, a.split_seed) > 2**31 - 21:
        p.error("Invalid seed")
    if len(set(a.features)) != len(a.features) or len(set(a.architectures)) != len(
        a.architectures
    ):
        p.error("Duplicate candidates")
    a.data_dir = a.data_dir.expanduser().resolve()
    a.output_dir = a.output_dir.expanduser().resolve()
    if not a.data_dir.is_dir():
        p.error(f"Dataset not found: {a.data_dir}")
    if a.output_dir.is_relative_to(a.data_dir):
        p.error("Output must be outside the dataset")
    for field in ("split_manifest", "source_groups"):
        path = getattr(a, field)
        if path:
            path = path.expanduser().resolve()
            if not path.is_file():
                p.error(f"Missing file: {path}")
            setattr(a, field, path)
    return a


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def dump(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False), encoding="utf-8")


def run(a, out, log):
    import re
    from functools import lru_cache
    import subprocess
    import numpy as np
    import pandas as pd
    import librosa
    import imageio_ffmpeg
    import matplotlib.pyplot as plt
    import seaborn as sns
    from tqdm.auto import tqdm
    from sklearn.model_selection import StratifiedGroupKFold
    from sklearn.metrics import (
        average_precision_score,
        roc_auc_score,
        classification_report,
        precision_recall_curve,
    )
    import tensorflow as tf
    from tensorflow import keras
    from tensorflow.keras import layers

    keras.utils.set_random_seed(a.seed)
    for gpu in tf.config.list_physical_devices("GPU"):
        try:
            tf.config.experimental.set_memory_growth(gpu, True)
        except RuntimeError:
            pass
    log.info(
        "TensorFlow=%s Keras=%s devices=%s",
        tf.__version__,
        keras.__version__,
        tf.config.list_physical_devices(),
    )
    plots = out / "plots"
    plots.mkdir()
    sr, nfft, hop, win = 16000, 512, 320, 480
    samples = int(sr * a.duration)
    frames = 1 + (samples - nfft) // hop
    expected = set(FOLDERS)
    actual = {
        p.name
        for p in a.data_dir.iterdir()
        if p.is_dir() and not p.name.startswith(".")
    }
    if actual != expected:
        raise ValueError(f"Expected {FOLDERS}; found {sorted(actual)}")
    dump(
        out / "run_config.json",
        dict(
            sample_rate=sr,
            n_fft=nfft,
            hop=hop,
            win=win,
            frames=frames,
            tensorflow=tf.__version__,
            keras=keras.__version__,
            librosa=librosa.__version__,
            **{k: str(v) if isinstance(v, Path) else v for k, v in vars(a).items()},
        ),
    )

    @lru_cache(maxsize=256)
    def decode(path):
        try:
            y, _ = librosa.load(path, sr=sr, mono=True)
        except Exception:
            result = subprocess.run(
                [
                    imageio_ffmpeg.get_ffmpeg_exe(),
                    "-nostdin",
                    "-v",
                    "error",
                    "-i",
                    str(path),
                    "-f",
                    "f32le",
                    "-ac",
                    "1",
                    "-ar",
                    str(sr),
                    "pipe:1",
                ],
                capture_output=True,
                timeout=60,
            )
            if result.returncode:
                raise ValueError(result.stderr.decode(errors="replace")[-500:])
            y = np.frombuffer(result.stdout, dtype="<f4").copy()
        y = np.asarray(y, np.float32)
        if len(y) < sr // 4 or not np.isfinite(y).all():
            raise ValueError("Too short or invalid audio")
        return y

    class Union:
        def __init__(self):
            self.parents = {}

        def find(self, x):
            self.parents.setdefault(x, x)
            if self.parents[x] != x:
                self.parents[x] = self.find(self.parents[x])
            return self.parents[x]

        def merge(self, x, y):
            x, y = self.find(x), self.find(y)
            if x != y:
                self.parents[max(x, y)] = min(x, y)

    def source(path):
        # ESC/Freesound ID, not its dataset fold prefix or excerpt suffix.
        m = re.match(r"^(\d+)-(\d+)-[a-z](?:\.[^.]+)?$", path.name, re.I)
        if m:
            return "freesound:" + m.group(2)
        stem = re.sub(r"^(?:aug-|generated\d+_)", "", path.stem.lower())
        stem = re.sub(r"\s*(?:-\s*)?copy.*$", "", stem)
        m = re.match(r"^(.+)_\d+$", stem)
        return ("recording:" + m.group(1)) if m else ("file:" + stem)

    log.info("1/7 Audit raw files, decoded PCM, labels and recording sources")
    overrides = {}
    if a.source_groups:
        ov = pd.read_csv(a.source_groups, dtype=str)
        if (
            not {"relative_path", "source_group"} <= set(ov)
            or ov.relative_path.duplicated().any()
            or ov.source_group.isna().any()
        ):
            raise ValueError("Invalid source-group override CSV")
        overrides = dict(zip(ov.relative_path, ov.source_group))
    rows = []
    for folder in FOLDERS:
        for p in sorted((a.data_dir / folder).rglob("*")):
            if not p.is_file() or p.suffix.lower() not in {
                ".wav",
                ".mp3",
                ".flac",
                ".ogg",
                ".m4a",
                ".3gp",
            }:
                continue
            rel = p.relative_to(a.data_dir).as_posix()
            row = dict(
                path=str(p),
                relative_path=rel,
                folder=folder,
                label=int(folder == FOLDERS[0]),
                sha256=digest(p),
                source_group="verified:" + overrides[rel]
                if rel in overrides
                else source(p),
                status="keep",
                reason="original",
            )
            if (
                p.name.lower().startswith(("aug-", "generated"))
                or "copy" in p.name.lower()
            ):
                row.update(status="exclude", reason="pregenerated_or_copy")
            rows.append(row)
    if not rows:
        raise ValueError("No audio found")
    manifest = pd.DataFrame(rows)
    uf = Union()
    for key in ("sha256", "pcm_sha256"):
        if key == "pcm_sha256":
            for i, row in tqdm(
                manifest[manifest.status.eq("keep")].iterrows(),
                total=int(manifest.status.eq("keep").sum()),
                desc="Decode audit",
            ):
                try:
                    y = decode(row.path)
                    manifest.loc[i, "pcm_sha256"] = hashlib.sha256(
                        np.rint(np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()
                    ).hexdigest()
                    manifest.loc[i, "seconds"] = len(y) / sr
                    manifest.loc[i, "rms"] = float(np.sqrt(np.mean(y * y)))
                except Exception as exc:
                    manifest.loc[i, ["status", "reason"]] = [
                        "exclude",
                        f"decode_failure: {type(exc).__name__}: {exc}",
                    ]
        subset = manifest if key == "sha256" else manifest[manifest.status.eq("keep")]
        for _, group in subset.groupby(key):
            ids = sorted(set(group.source_group))
            for identity in ids:
                uf.merge(ids[0], identity)
            kept = group[group.status.eq("keep")]
            if len(kept) < 2:
                continue
            if kept.label.nunique() > 1:
                manifest.loc[kept.index, ["status", "reason"]] = [
                    "exclude",
                    key + "_label_conflict",
                ]
            else:
                manifest.loc[kept.index[1:], ["status", "reason"]] = [
                    "exclude",
                    key + "_duplicate",
                ]
    manifest["source_group"] = [uf.find(x) for x in manifest.source_group]
    manifest.to_csv(out / "data_manifest.csv", index=False)
    clean = manifest[manifest.status.eq("keep")].copy().reset_index(drop=True)
    if set(clean.folder) != expected:
        raise ValueError(
            "Audit left an empty semantic class; inspect data_manifest.csv"
        )
    log.info(
        "Usable=%d/%d; counts=%s; sources=%s",
        len(clean),
        len(manifest),
        clean.folder.value_counts().to_dict(),
        clean.groupby("folder").source_group.nunique().to_dict(),
    )

    log.info("2/7 Source-disjoint split; require useful binary validation/test sizes")
    minimum = 2 if a.quick else 10
    if a.split_manifest:
        frozen = pd.read_csv(a.split_manifest)
        if frozen.relative_path.duplicated().any() or set(frozen.relative_path) != set(
            clean.relative_path
        ):
            raise ValueError("Frozen dataset membership changed")
        frozen = frozen.set_index("relative_path").loc[clean.relative_path]
        for key in ("sha256", "pcm_sha256", "source_group", "label", "folder"):
            if not np.array_equal(frozen[key].to_numpy(), clean[key].to_numpy()):
                raise ValueError("Frozen identity changed: " + key)
        parts = [
            np.flatnonzero(frozen.split.to_numpy() == s)
            for s in ("train", "validation", "test")
        ]
    else:
        best = None
        for seed in range(a.split_seed, a.split_seed + 20):
            splitter = StratifiedGroupKFold(5, shuffle=True, random_state=seed)
            folds = [
                idx
                for _, idx in splitter.split(
                    np.zeros((len(clean), 1)), clean.label, clean.source_group
                )
            ]
            for vi in range(5):
                for ti in range(5):
                    if vi == ti:
                        continue
                    val, test = folds[vi], folds[ti]
                    train = np.setdiff1d(np.arange(len(clean)), np.r_[val, test])
                    choices = [train, val, test]
                    if any(
                        len(p) == 0 or clean.iloc[p].label.nunique() != 2
                        for p in choices
                    ):
                        continue
                    if set(clean.iloc[train].folder) != expected:
                        continue
                    if np.any(
                        np.bincount(clean.iloc[train].label, minlength=2)
                        < 0.4 * np.bincount(clean.label, minlength=2)
                    ):
                        continue
                    if any(
                        len(p) < 0.15 * len(clean)
                        or clean.iloc[p].label.value_counts().min() < minimum
                        or clean.iloc[p].groupby("label").source_group.nunique().min()
                        < 2
                        for p in (val, test)
                    ):
                        continue
                    totals = np.bincount(clean.label, minlength=2)
                    score = sum(
                        np.abs(
                            np.bincount(clean.iloc[p].label, minlength=2) / totals
                            - target
                        ).sum()
                        for p, target in zip(choices, [0.6, 0.2, 0.2])
                    )
                    score += (
                        3
                        * np.abs(
                            np.array([len(p) for p in choices]) / len(clean)
                            - [0.6, 0.2, 0.2]
                        ).sum()
                    )
                    # Threshold tuning needs difficult negatives on validation.
                    score += 0.8 * len(
                        expected - set(clean.iloc[val].folder)
                    ) + 0.3 * len(expected - set(clean.iloc[test].folder))
                    if best is None or score < best[0]:
                        best = (score, choices)
        if best is None:
            # Very large silence/laugh groups can make every five-fold pair
            # infeasible. Search whole-group assignments, never individual clips.
            log.info(
                "Five-fold pairs cannot satisfy the size constraints; search recording-group assignments"
            )
            identities = np.unique(clean.source_group.to_numpy())
            group_lookup = {g: i for i, g in enumerate(identities)}
            row_group = np.asarray([group_lookup[g] for g in clean.source_group])
            rare = [
                list(sub.source_group.unique())
                for _, sub in clean.groupby("folder")
                if sub.source_group.nunique() <= 2
            ]
            rng_split = np.random.default_rng(a.split_seed)
            totals = np.bincount(clean.label, minlength=2)
            for _ in range(2500):
                assignment = rng_split.choice(
                    3, len(identities), p=[0.45, 0.275, 0.275]
                )
                for available in rare:
                    assignment[group_lookup[rng_split.choice(available)]] = 0
                choices = [np.flatnonzero(assignment[row_group] == j) for j in range(3)]
                tr, va, te = choices
                if any(
                    len(p) == 0 or clean.iloc[p].label.nunique() != 2 for p in choices
                ):
                    continue
                if set(clean.iloc[tr].folder) != expected or np.any(
                    np.bincount(clean.iloc[tr].label, minlength=2) < 0.4 * totals
                ):
                    continue
                if any(
                    len(p) < 0.15 * len(clean)
                    or clean.iloc[p].label.value_counts().min() < minimum
                    or clean.iloc[p].groupby("label").source_group.nunique().min() < 2
                    for p in (va, te)
                ):
                    continue
                score = sum(
                    np.abs(
                        np.bincount(clean.iloc[p].label, minlength=2) / totals - target
                    ).sum()
                    for p, target in zip(choices, [0.6, 0.2, 0.2])
                )
                score += (
                    3
                    * np.abs(
                        np.asarray([len(p) for p in choices]) / len(clean)
                        - [0.6, 0.2, 0.2]
                    ).sum()
                )
                score += 0.8 * len(expected - set(clean.iloc[va].folder)) + 0.3 * len(
                    expected - set(clean.iloc[te].folder)
                )
                if best is None or score < best[0]:
                    best = (score, choices)
        if best is None:
            raise ValueError(
                "No adequate grouped split: collect independent sources; do not split sibling excerpts randomly"
            )
        parts = best[1]
    if set(np.concatenate(parts)) != set(range(len(clean))) or sum(
        map(len, parts)
    ) != len(clean):
        raise ValueError("Invalid split membership")
    for name, p in zip(("train", "validation", "test"), parts):
        clean.loc[p, "split"] = name
    train, val, test = [clean.iloc[p].copy().reset_index(drop=True) for p in parts]
    if set(train.folder) != expected or np.any(
        np.bincount(train.label, minlength=2)
        < 0.4 * np.bincount(clean.label, minlength=2)
    ):
        raise ValueError(
            "Training split must retain all categories and at least 40% of each binary label"
        )
    for part in (val, test):
        if (
            len(part) < 0.15 * len(clean)
            or part.label.nunique() != 2
            or part.label.value_counts().min() < minimum
            or part.groupby("label").source_group.nunique().min() < 2
        ):
            raise ValueError("Holdout is too small or lacks independent binary sources")
    for left, right in ((train, val), (train, test), (val, test)):
        for key in ("source_group", "sha256", "pcm_sha256"):
            if set(left[key]) & set(right[key]):
                raise ValueError("Split leakage: " + key)
    clean.to_csv(out / "clean_split_manifest.csv", index=False)
    fingerprint = hashlib.sha256(
        clean[["relative_path", "sha256", "source_group", "split"]]
        .to_csv(index=False)
        .encode()
    ).hexdigest()
    coverage = {
        name: sorted(expected - set(df.folder))
        for name, df in [("validation", val), ("test", test)]
    }
    dump(
        out / "data_summary.json",
        dict(
            raw=len(manifest),
            clean=len(clean),
            split=clean.split.value_counts().to_dict(),
            missing_semantic_coverage=coverage,
            split_sha256=fingerprint,
            provenance="filename heuristic unless verified IDs supplied",
        ),
    )
    table = (
        pd.crosstab(clean.folder, clean.split)
        .reindex(FOLDERS)
        .reindex(columns=["train", "validation", "test"], fill_value=0)
    )
    table.to_csv(out / "split_counts.csv")
    log.info("Split:\n%s", table.to_string())
    if any(coverage.values()):
        log.warning(
            "Missing evaluation coverage %s. A single recording cannot populate independent splits.",
            coverage,
        )
    fig, axes = plt.subplots(1, 2, figsize=(13, 5))
    pd.DataFrame(
        {"raw": manifest.folder.value_counts(), "usable": clean.folder.value_counts()}
    ).reindex(FOLDERS).plot.bar(ax=axes[0], rot=20)
    table.plot.bar(ax=axes[1], rot=20)
    axes[0].set_title("Before / after audit")
    axes[1].set_title("Recording-disjoint splits")
    fig.tight_layout()
    fig.savefig(plots / "data_distribution.png", dpi=160)
    plt.close(fig)
    if a.audit_only:
        return dict(mode="audit", clean=len(clean), missing_coverage=coverage)

    def window(path, rng=None):
        y = decode(str(path))
        if len(y) > samples:
            start = (
                int(rng.integers(0, len(y) - samples + 1))
                if rng is not None
                else (len(y) - samples) // 2
            )
            y = y[start : start + samples]
        else:
            y = np.pad(y, (0, samples - len(y)))
        return y.astype(np.float32, copy=True)

    def feature(y, kind):
        mel = librosa.feature.melspectrogram(
            y=y,
            sr=sr,
            n_fft=nfft,
            win_length=win,
            hop_length=hop,
            window="hann",
            center=False,
            n_mels=128 if kind == "mfcc" else 40,
            norm="slaney",
            htk=False,
            power=2.0,
        )
        db = librosa.power_to_db(mel, ref=1.0, amin=1e-10, top_db=80.0)
        x = (
            librosa.feature.mfcc(S=db, n_mfcc=20, dct_type=2, norm="ortho")
            if kind == "mfcc"
            else db
        )
        if kind == "mfcc":
            x = (x - x.mean(axis=1, keepdims=True)) / (
                x.std(axis=1, keepdims=True) + 1e-6
            )
        if x.shape[1] != frames or not np.isfinite(x).all():
            raise ValueError("Invalid feature shape/values")
        return x.T[..., None].astype(np.float32)

    def normalize(x, kind, stats):
        return (
            ((x - stats["mean"]) / stats["std"]).astype(np.float32)
            if kind == "logmel"
            else x
        )

    def matrix(df, kind):
        return np.stack([feature(window(p), kind) for p in tqdm(df.path, desc=kind)])

    def metrics(y, prob, threshold):
        y = np.asarray(y, int)
        prob = np.asarray(prob, float)
        if not np.isfinite(prob).all():
            raise ValueError("Non-finite predictions")
        pred = prob >= threshold
        tp = int(np.sum(pred & (y == 1)))
        fp = int(np.sum(pred & (y == 0)))
        fn = int(np.sum(~pred & (y == 1)))
        tn = int(np.sum(~pred & (y == 0)))
        precision = tp / max(tp + fp, 1)
        recall = tp / max(tp + fn, 1)
        specificity = tn / max(tn + fp, 1)
        return dict(
            precision=precision,
            recall=recall,
            f1=2 * tp / max(2 * tp + fp + fn, 1),
            specificity=specificity,
            false_positive_rate=1 - specificity,
            accuracy=(tp + tn) / len(y),
            balanced_accuracy=(recall + specificity) / 2,
            pr_auc=float(average_precision_score(y, prob)),
            roc_auc=float(roc_auc_score(y, prob)),
            confusion_matrix=[[tn, fp], [fn, tp]],
            threshold=float(threshold),
        )

    def tune(y, prob):
        scores = np.unique(prob)
        thresholds = np.unique(
            np.r_[np.linspace(0, 1, 201), (scores[:-1] + scores[1:]) / 2]
        )
        rows = [metrics(y, prob, float(t)) for t in thresholds]
        feasible = [
            r
            for r in rows
            if r["recall"] >= a.min_recall and r["precision"] >= a.min_precision
        ]
        result = max(
            feasible or rows,
            key=lambda r: (r["f1"], r["specificity"], r["precision"], r["threshold"]),
        )
        return result, bool(feasible), rows

    def bce(y, p):
        p = np.clip(p, 1e-7, 1 - 1e-7)
        return float(-(y * np.log(p) + (1 - y) * np.log(1 - p)).mean())

    noise_paths = train[train.folder.eq(FOLDERS[2])].path.tolist()

    class Batches(keras.utils.Sequence):
        def __init__(self, kind, stats):
            super().__init__()
            self.kind = kind
            self.stats = stats
            self.epoch = 0
            self.positive = [
                g.path.tolist()
                for _, g in train[train.label.eq(1)].groupby("source_group")
            ]
            self.negative = {
                folder: [g.path.tolist() for _, g in sub.groupby("source_group")]
                for folder, sub in train[train.label.eq(0)].groupby("folder")
            }

        def __len__(self):
            return int(np.ceil(len(train) / a.batch_size))

        def on_epoch_end(self):
            self.epoch += 1

        def __getitem__(self, i):
            rng = np.random.default_rng(a.seed + 100003 * self.epoch + i)
            X = []
            labels = []
            for j in range(a.batch_size):
                label = j % 2
                groups = (
                    self.positive
                    if label
                    else self.negative[rng.choice(sorted(self.negative))]
                )
                paths = groups[int(rng.integers(len(groups)))]
                y = window(rng.choice(paths), rng)
                y *= rng.uniform(0.75, 1.25)
                if noise_paths and rng.random() < 0.4:
                    noise = window(rng.choice(noise_paths), rng)
                    scale = np.sqrt(np.mean(y * y) + 1e-12) / max(
                        np.sqrt(np.mean(noise * noise)), 1e-6
                    )
                    y += noise * scale / (10 ** (rng.uniform(10, 30) / 20))
                if rng.random() < 0.3:
                    y += rng.normal(
                        0, np.sqrt(np.mean(y * y) + 1e-12) / 100, len(y)
                    ).astype(np.float32)
                x = normalize(
                    feature(np.clip(y, -1, 1), self.kind), self.kind, self.stats
                )
                if rng.random() < 0.5:
                    width = int(rng.integers(1, 5))
                    start = int(rng.integers(0, frames - width + 1))
                    x[start : start + width] = 0
                if rng.random() < 0.3:
                    width = int(rng.integers(1, 3))
                    start = int(rng.integers(0, x.shape[1] - width + 1))
                    x[:, start : start + width] = 0
                X.append(x)
                labels.append(label)
            order = rng.permutation(a.batch_size)
            return np.stack(X)[order], np.asarray(labels, np.float32)[order]

    def build(shape, architecture):
        inp = keras.Input(shape)
        x = layers.Conv2D(16, 3, padding="same", strides=(2, 1), use_bias=False)(inp)
        x = layers.BatchNormalization(momentum=0.9)(x)
        x = layers.ReLU()(x)
        for filters in (24, 32, 48):
            if architecture == "ds_cnn":
                x = layers.DepthwiseConv2D(
                    3, strides=(2, 1), padding="same", use_bias=False
                )(x)
                x = layers.BatchNormalization(momentum=0.9)(x)
                x = layers.ReLU()(x)
                x = layers.Conv2D(filters, 1, use_bias=False)(x)
            else:
                x = layers.Conv2D(
                    filters, 3, strides=(2, 1), padding="same", use_bias=False
                )(x)
            x = layers.BatchNormalization(momentum=0.9)(x)
            x = layers.ReLU()(x)
        x = layers.GlobalAveragePooling2D()(x)
        x = layers.Dropout(0.25)(x)
        return keras.Model(inp, layers.Dense(1, activation="sigmoid")(x))

    def history_plot(name):
        h = pd.read_csv(out / (name + "_history.csv"))
        fig, axes = plt.subplots(1, 2, figsize=(12, 4))
        for column in ("train_pr_auc", "val_pr_auc"):
            axes[0].plot(h.epoch, h[column], label=column)
        for column in ("train_bce", "val_bce"):
            axes[1].plot(h.epoch, h[column], label=column)
        for ax in axes:
            ax.set_xlabel("Epoch")
            ax.grid(alpha=0.25)
            ax.legend()
        axes[0].set_title("Average precision")
        axes[1].set_title("Clean binary cross-entropy")
        fig.suptitle(name)
        fig.tight_layout()
        fig.savefig(plots / (name + "_training.png"), dpi=160)
        plt.close(fig)

    log.info(
        "3/7 Train standalone candidates; train-only augmentation, balanced recording/category sampling"
    )
    ytrain = train.label.to_numpy()
    yval = val.label.to_numpy()
    candidates = []
    features = {}

    class Checkpoint(keras.callbacks.Callback):
        def __init__(self, name, X, V):
            super().__init__()
            self.name = name
            self.X = X
            self.V = V
            self.best = -1.0
            self.best_ce = float("inf")
            self.epoch = 0
            self.wait = 0
            self.rows = []

        def on_epoch_begin(self, epoch, logs=None):
            self.start = time.perf_counter()

        def on_epoch_end(self, epoch, logs=None):
            trainprob = self.model.predict(self.X, verbose=0).ravel()
            valprob = self.model.predict(self.V, verbose=0).ravel()
            ap = float(average_precision_score(yval, valprob))
            ce = bce(yval, valprob)
            logs["val_bce"] = ce
            self.rows.append(
                dict(
                    epoch=epoch + 1,
                    objective_loss=float(logs["loss"]),
                    train_pr_auc=float(average_precision_score(ytrain, trainprob)),
                    val_pr_auc=ap,
                    train_bce=bce(ytrain, trainprob),
                    val_bce=ce,
                    prob_min=float(valprob.min()),
                    prob_max=float(valprob.max()),
                    learning_rate=float(
                        keras.backend.get_value(self.model.optimizer.learning_rate)
                    ),
                    seconds=time.perf_counter() - self.start,
                )
            )
            if ap > self.best + 1e-5 or (
                abs(ap - self.best) <= 1e-5 and ce < self.best_ce - 1e-4
            ):
                self.best, self.best_ce, self.epoch = ap, ce, epoch + 1
                self.wait = 0
                self.model.save(out / (self.name + ".keras"))
                log.info(
                    "Checkpoint %s epoch=%d AP=%.4f BCE=%.4f",
                    self.name,
                    epoch + 1,
                    ap,
                    ce,
                )
            else:
                self.wait += 1
            log.info(
                "%s epoch=%d/%d train_AP=%.4f val_AP=%.4f val_BCE=%.4f score_range=[%.4f,%.4f]",
                self.name,
                epoch + 1,
                a.epochs,
                self.rows[-1]["train_pr_auc"],
                ap,
                ce,
                valprob.min(),
                valprob.max(),
            )
            pd.DataFrame(self.rows).to_csv(
                out / (self.name + "_history.csv"), index=False
            )
            if epoch + 1 >= a.min_epochs and self.wait >= a.patience:
                self.model.stop_training = True

    for kind in a.features:
        X = matrix(train, kind)
        V = matrix(val, kind)
        stats = dict(
            mean=float(X.mean()) if kind == "logmel" else 0.0,
            std=max(float(X.std()), 1e-6) if kind == "logmel" else 1.0,
        )
        X, V = normalize(X, kind, stats), normalize(V, kind, stats)
        features[kind] = (X, V, stats)
        for architecture in a.architectures:
            keras.utils.set_random_seed(a.seed)
            name = f"{architecture}_{kind}"
            model = build(X.shape[1:], architecture)
            model.compile(
                keras.optimizers.AdamW(
                    learning_rate=a.learning_rate, weight_decay=1e-4, clipnorm=1.0
                ),
                "binary_crossentropy",
            )
            log.info(
                "Candidate=%s shape=%s parameters=%d",
                name,
                X.shape[1:],
                model.count_params(),
            )
            callback = Checkpoint(name, X, V)
            model.fit(
                Batches(kind, stats),
                epochs=a.epochs,
                callbacks=[
                    callback,
                    keras.callbacks.ReduceLROnPlateau(
                        monitor="val_bce", patience=5, factor=0.5, min_lr=1e-6
                    ),
                    keras.callbacks.TerminateOnNaN(),
                ],
                verbose=2,
            )
            model = keras.models.load_model(out / (name + ".keras"), compile=False)
            prob = model.predict(V, verbose=0).ravel()
            scored, feasible, rows = tune(yval, prob)
            pd.DataFrame(
                [{k: v for k, v in r.items() if k != "confusion_matrix"} for r in rows]
            ).to_csv(out / (name + "_validation_thresholds.csv"), index=False)
            candidates.append(
                dict(
                    name=name,
                    feature=kind,
                    architecture=architecture,
                    params=model.count_params(),
                    best_epoch=callback.epoch,
                    validation=scored,
                    constraints_met=feasible,
                )
            )
            dump(out / "candidates.json", candidates)
            history_plot(name)
    pool = [r for r in candidates if r["constraints_met"]] or candidates
    selected = max(
        pool, key=lambda r: (r["validation"]["f1"], r["validation"]["pr_auc"])
    )
    log.info("4/7 Selected using validation only: %s", selected)
    model = keras.models.load_model(out / (selected["name"] + ".keras"), compile=False)
    model.save(out / "best_model.keras")
    kind = selected["feature"]
    X, V, stats = features[kind]

    log.info("5/7 Export float32/int8; calibration covers every training category")
    rng = np.random.default_rng(a.seed)
    calibration = np.concatenate(
        [
            rng.choice(g.index.to_numpy(), min(50, len(g)), replace=False)
            for _, g in train.groupby("folder")
        ]
    )
    rng.shuffle(calibration)

    def representative():
        for i in calibration:
            yield [X[i : i + 1].astype(np.float32)]

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    float_content = converter.convert()
    (out / "model_float32.tflite").write_bytes(float_content)
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.representative_dataset = representative
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
    converter.inference_input_type = tf.int8
    converter.inference_output_type = tf.int8
    content = converter.convert()
    (out / "model_int8.tflite").write_bytes(content)

    def infer_tflite(blob, data):
        it = tf.lite.Interpreter(model_content=blob)
        it.allocate_tensors()
        inp = it.get_input_details()[0]
        output = it.get_output_details()[0]
        values = []
        for x in data:
            xx = x[None].astype(np.float32)
            if inp["dtype"] == np.int8:
                scale, zero = inp["quantization"]
                xx = np.clip(np.rint(xx / scale) + zero, -128, 127).astype(np.int8)
            it.set_tensor(inp["index"], xx)
            it.invoke()
            value = float(it.get_tensor(output["index"]).ravel()[0])
            if output["dtype"] == np.int8:
                scale, zero = output["quantization"]
                value = (value - zero) * scale
            values.append(value)
        return np.asarray(values), it

    val_float, _ = infer_tflite(float_content, V)
    val_int8, it = infer_tflite(content, V)
    tuned, feasible, threshold_rows = tune(yval, val_int8)
    threshold = tuned["threshold"]
    pd.DataFrame(
        [
            {k: v for k, v in r.items() if k != "confusion_matrix"}
            for r in threshold_rows
        ]
    ).to_csv(out / "int8_validation_thresholds.csv", index=False)
    fig, ax = plt.subplots(figsize=(9, 5))
    for column in ("precision", "recall", "f1"):
        ax.plot(
            [r["threshold"] for r in threshold_rows],
            [r[column] for r in threshold_rows],
            label=column,
        )
    ax.axvline(
        threshold, color="gray", linestyle="--", label=f"selected={threshold:.4f}"
    )
    ax.set(xlabel="Threshold", ylabel="Validation score", ylim=(0, 1.05))
    ax.legend()
    ax.grid(alpha=0.25)
    fig.tight_layout()
    fig.savefig(plots / "threshold_validation.png", dpi=160)
    plt.close(fig)
    reasons = []
    if not feasible:
        reasons.append(
            "Int8 validation cannot meet both requested precision and recall"
        )
    if any(coverage.values()):
        reasons.append(
            "Validation/test lack semantic coverage; collect independent silence/laugh/noise/cry sources"
        )
    if a.quick:
        reasons.append("QUICK_MODE integration run")
    if len(content) > 256 * 1024:
        reasons.append("Flash budget exceeded")
    reference = metrics(yval, val_float, threshold)
    if reference["f1"] - tuned["f1"] > 0.03:
        reasons.append("Quantization validation F1 drop exceeds .03")
    if not np.allclose(
        model.predict(V, verbose=0).ravel(), val_float, atol=1e-3, rtol=1e-3
    ):
        reasons.append("Keras/float-TFLite parity failed")
    ops = sorted({op["op_name"] for op in it._get_ops_details()} - {"DELEGATE"})
    supported = {"CONV_2D", "DEPTHWISE_CONV_2D", "MEAN", "FULLY_CONNECTED", "LOGISTIC"}
    if set(ops) - supported:
        reasons.append(
            "Additional TFLite Micro operator support needed: "
            + str(set(ops) - supported)
        )
    accepted = not reasons
    dump(
        out / "deployment_status.json",
        dict(
            validation_accepted=accepted,
            reasons=reasons,
            hardware_validated=False,
            int8_validation=tuned,
            float_validation_same_threshold=reference,
            threshold_source="int8_validation_only",
            required_operators=ops,
        ),
    )
    inp, output = it.get_input_details()[0], it.get_output_details()[0]
    config = dict(
        classes=NAMES,
        feature=kind,
        input_shape=list(X.shape[1:]),
        input_layout="batch,frame,coefficient_or_mel,channel",
        sample_rate=sr,
        duration_seconds=a.duration,
        n_samples=samples,
        n_fft=nfft,
        hop_length=hop,
        win_length=win,
        center=False,
        window="periodic Hann centered and zero-padded to n_fft",
        power=2.0,
        n_mels=128 if kind == "mfcc" else 40,
        n_mfcc=20 if kind == "mfcc" else None,
        mel_scale="slaney",
        mel_norm="slaney",
        fmin=0,
        fmax=8000,
        db_ref=1.0,
        db_amin=1e-10,
        db_top=80,
        dct_type=2 if kind == "mfcc" else None,
        dct_norm="ortho" if kind == "mfcc" else None,
        normalization="per-coefficient per-example z-score"
        if kind == "mfcc"
        else "scalar train mean/std",
        normalization_epsilon=1e-6,
        train_statistics=stats,
        threshold=threshold,
        input_quantization=list(inp["quantization"]),
        output_quantization=list(output["quantization"]),
        output="sigmoid cry score; dequantize then compare >= threshold",
        pcm_scale=32768.0,
        crop="center; right-zero pad short files",
        split_sha256=fingerprint,
        required_operators=ops,
        int8_bytes=len(content),
    )
    dump(out / "preprocessing_config.json", config)
    if accepted:
        values = [f"0x{b:02x}" for b in content]
        lines = [
            "// Update frontend, threshold and Micro resolver with preprocessing_config.json.",
            "#pragma once",
            "#include <stdint.h>",
            f"const unsigned int smartcry_model_len = {len(content)};",
            "alignas(16) const unsigned char smartcry_model[] = {",
        ]
        lines += [
            "  " + ", ".join(values[i : i + 12]) + ","
            for i in range(0, len(values), 12)
        ]
        lines += ["};"]
        (out / "model_data.h").write_text("\n".join(lines) + "\n", encoding="utf-8")
    pcm = np.clip(np.rint(window(val.iloc[0].path) * 32768), -32768, 32767).astype(
        "<i2"
    )
    (out / "frontend_reference.pcm").write_bytes(pcm.tobytes())
    np.save(
        out / "frontend_reference_features.npy",
        normalize(feature(pcm.astype(np.float32) / 32768, kind), kind, stats),
    )

    log.info("6/7 Final test once, after model/threshold selection; no test retuning")
    T = normalize(matrix(test, kind), kind, stats)
    ytest = test.label.to_numpy()
    score_float, _ = infer_tflite(float_content, T)
    score_int8, _ = infer_tflite(content, T)
    formats = {
        "keras": model.predict(T, verbose=0).ravel(),
        "float32": score_float,
        "int8": score_int8,
    }
    results = {}
    for name, prob in formats.items():
        m = metrics(ytest, prob, threshold)
        pred = (prob >= threshold).astype(int)
        report = classification_report(
            ytest,
            pred,
            labels=[0, 1],
            target_names=NAMES,
            output_dict=True,
            zero_division=0,
        )
        m["classification_report"] = report
        boots = []
        groups = test.source_group.to_numpy()
        unique = np.unique(groups)
        brng = np.random.default_rng(a.seed)
        for _ in range(a.bootstrap_draws):
            chosen = brng.choice(unique, len(unique), replace=True)
            idx = np.concatenate([np.flatnonzero(groups == g) for g in chosen])
            if len(np.unique(ytest[idx])) < 2:
                continue
            bm = metrics(ytest[idx], prob[idx], threshold)
            boots.append([bm["f1"], bm["precision"], bm["recall"]])
        m["group_bootstrap_95_ci"] = (
            {
                k: np.percentile(np.asarray(boots)[:, i], [2.5, 97.5]).tolist()
                for i, k in enumerate(["f1", "precision", "recall"])
            }
            if boots
            else {}
        )
        m["valid_bootstrap_draws"] = len(boots)
        results[name] = m
        log.info(
            "TEST %s threshold=%.5f precision=%.4f recall=%.4f F1=%.4f FPR=%.4f matrix=%s",
            name,
            threshold,
            m["precision"],
            m["recall"],
            m["f1"],
            m["false_positive_rate"],
            m["confusion_matrix"],
        )
        pd.DataFrame(report).T.to_csv(out / f"classification_report_{name}.csv")
        decisions = test[["relative_path", "folder", "source_group", "label"]].copy()
        decisions["cry_score"] = prob
        decisions["predicted"] = pred
        decisions["correct"] = pred == ytest
        decisions.to_csv(out / f"test_predictions_{name}.csv", index=False)
        decisions.loc[~decisions.correct].to_csv(
            out / f"misclassified_{name}.csv", index=False
        )
        subgroup = decisions.groupby("folder").agg(
            files=("predicted", "size"),
            predicted_cry=("predicted", "sum"),
            correct=("correct", "sum"),
        )
        subgroup["accuracy"] = subgroup.correct / subgroup.files
        subgroup.to_csv(out / f"subgroup_test_{name}.csv")
        fig, axes = plt.subplots(1, 3, figsize=(16, 4.5))
        cm = np.asarray(m["confusion_matrix"])
        sns.heatmap(
            cm,
            annot=True,
            fmt="d",
            xticklabels=NAMES,
            yticklabels=NAMES,
            cmap="Blues",
            ax=axes[0],
        )
        sns.heatmap(
            cm / np.maximum(cm.sum(axis=1, keepdims=True), 1),
            annot=True,
            fmt=".2f",
            vmin=0,
            vmax=1,
            xticklabels=NAMES,
            yticklabels=NAMES,
            cmap="Blues",
            ax=axes[1],
        )
        axes[0].set_title("Counts")
        axes[1].set_title("Normalized by actual label")
        for ax in axes[:2]:
            ax.set_xlabel("Predicted")
            ax.set_ylabel("Actual")
        precision, recall, _ = precision_recall_curve(ytest, prob)
        axes[2].plot(recall, precision, label=f"AP={m['pr_auc']:.3f}")
        axes[2].axhline(
            ytest.mean(), color="gray", linestyle="--", label="Class prevalence"
        )
        axes[2].set(xlabel="Recall", ylabel="Precision", xlim=(0, 1), ylim=(0, 1.05))
        axes[2].legend()
        fig.suptitle(name + " final test")
        fig.tight_layout()
        fig.savefig(plots / f"evaluation_{name}.png", dpi=160)
        plt.close(fig)
    dump(
        out / "metrics.json",
        dict(
            selected=selected,
            candidates=candidates,
            threshold_source="int8_validation_only",
            validation_int8=tuned,
            threshold=threshold,
            test=results,
            split_sha256=fingerprint,
            test_usage="final reporting only; never used to choose model or threshold",
        ),
    )
    fig, ax = plt.subplots(figsize=(9, 5))
    pd.DataFrame(
        {
            name: {
                k: r[k] for k in ("precision", "recall", "f1", "false_positive_rate")
            }
            for name, r in results.items()
        }
    ).T.plot.bar(ax=ax, rot=0)
    ax.set_ylim(0, 1.05)
    ax.set_title("Selected model formats - final test")
    fig.tight_layout()
    fig.savefig(plots / "model_comparison.png", dpi=160)
    plt.close(fig)
    log.info("7/7 Verify exports; save report")
    restored = keras.models.load_model(out / "best_model.keras", compile=False)
    if restored.predict(V[:1], verbose=0).shape != (1, 1):
        raise ValueError("Reloaded model shape mismatch")
    lines = [
        "# Cry detection training report",
        "",
        "QUICK integration test; scores are not deployment evidence."
        if a.quick
        else "Selection used validation only; test reported after selection.",
        "",
        f"Selected: {selected['name']}, epoch {selected['best_epoch']}, parameters {selected['params']}.",
        f"Threshold selected on int8 validation: {threshold:.6f}.",
        "",
        f"Usable files: {len(clean)}/{len(manifest)}. Missing coverage: {coverage}.",
        "",
        "| Format | Precision | Recall | F1 | FPR |",
        "| --- | ---: | ---: | ---: | ---: |",
    ]
    for name, m in results.items():
        lines.append(
            f"| {name} | {m['precision']:.4f} | {m['recall']:.4f} | {m['f1']:.4f} | {m['false_positive_rate']:.4f} |"
        )
    lines += [
        "",
        "## Deployment status",
        "",
        "Validation accepted; hardware/frontend/resolver still need verification."
        if accepted
        else "Diagnostic export only; no C header.",
    ]
    lines += ["- " + reason for reason in reasons]
    lines += ["", "## Figures", ""] + [
        f"![{p.stem}](plots/{p.name})" for p in sorted(plots.glob("*.png"))
    ]
    lines += [
        "",
        "See train.log, *_history.csv, int8_validation_thresholds.csv, test_predictions_*.csv, misclassified_*.csv and subgroup_test_*.csv.",
        "Filename-derived groups are a provenance heuristic. Collect independent recording sources; copying/clipping a recording cannot fill independent evaluation splits.",
        "Threshold and feature extraction are part of the model contract. Update firmware DSP, window size, threshold and operator resolver together.",
        "Per-window false-positive rate is not false alarms per hour. Validate complete continuous recordings separately.",
    ]
    (out / "REPORT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    log.info("Accepted=%s; reasons=%s; output=%s", accepted, reasons, out)
    return dict(
        mode="training",
        selected=selected["name"],
        clean=len(clean),
        int8_test=results["int8"],
        validation_accepted=accepted,
    )


def main(argv=None):
    a = arguments(argv)
    started = time.perf_counter()
    out = a.output_dir / (
        ("smoke_" if a.quick else "")
        + datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S_%fZ")
    )
    out.mkdir(parents=True, exist_ok=False)
    scratch = out / "_tmp"
    scratch.mkdir()
    tempfile.tempdir = str(scratch)
    for key in ("TMP", "TEMP", "TMPDIR"):
        os.environ[key] = str(scratch)
    os.environ.setdefault("MPLCONFIGDIR", str(scratch / "matplotlib"))
    # Share the numba cache across runs, but keep it outside exported run folders.
    os.environ.setdefault("NUMBA_CACHE_DIR", str(a.output_dir / ".cache" / "numba"))
    os.environ.setdefault("TF_DETERMINISTIC_OPS", "1")
    os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
    os.environ["MPLBACKEND"] = "Agg"
    if a.cpu:
        os.environ["CUDA_VISIBLE_DEVICES"] = "-1"
    dump(
        out / "command.json",
        {k: str(v) if isinstance(v, Path) else v for k, v in vars(a).items()},
    )
    lock = threading.RLock()
    logger = logging.getLogger("cry_train")
    logger.setLevel(logging.INFO)
    logger.propagate = False
    status = dict(status="failed")
    code = 0
    with (out / "train.log").open("w", encoding="utf-8", buffering=1) as file:
        with (
            contextlib.redirect_stdout(Tee(sys.stdout, file, lock)),
            contextlib.redirect_stderr(Tee(sys.stderr, file, lock)),
        ):
            handler = logging.StreamHandler(sys.stdout)
            handler.setFormatter(
                logging.Formatter("%(asctime)s | %(levelname)s | %(message)s")
            )
            logger.addHandler(handler)
            try:
                logger.info("Run=%s; data=%s", out, a.data_dir)
                status = run(a, out, logger)
                status["status"] = "completed"
            except KeyboardInterrupt:
                code = 130
                status["status"] = "interrupted"
                logger.warning(
                    "Interrupted; existing checkpoints/CSV logs remain available"
                )
            except Exception as exc:
                code = 1
                status["error"] = f"{type(exc).__name__}: {exc}"
                logger.exception(
                    "Failed; install dependencies from requirements.txt and inspect this log"
                )
            finally:
                status.update(
                    output_dir=str(out),
                    elapsed_seconds=round(time.perf_counter() - started, 2),
                )
                dump(out / "summary.json", status)
                logger.info(
                    "Status=%s elapsed=%.1fs output=%s",
                    status["status"],
                    status["elapsed_seconds"],
                    out,
                )
                logger.removeHandler(handler)
                handler.close()
    files = {
        p.relative_to(out).as_posix(): dict(bytes=p.stat().st_size, sha256=digest(p))
        for p in sorted(out.rglob("*"))
        if p.is_file() and p.relative_to(out).parts[0] != "_tmp"
    }
    dump(out / "artifact_manifest.json", files)
    if not code and not a.no_zip and not a.audit_only:
        exports = a.output_dir / "exports"
        exports.mkdir(exist_ok=True)
        archive = exports / f"cry_detection_{out.name}.zip"
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
            for p in sorted(out.rglob("*")):
                relative = p.relative_to(out)
                if p.is_file() and relative.parts[0] != "_tmp":
                    z.write(p, relative.as_posix())
        print("ZIP:", archive)
    print("Output:", out)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
