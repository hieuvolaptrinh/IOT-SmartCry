"""SmartCry four-class training, logging and evaluation.

Run `python train.py --help` for options. This is a standalone Python pipeline;
it does not read train.ipynb and never installs packages at runtime.
"""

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


class TeeStream:
    """Keep Python prints/warnings/Keras output in both the console and train.log."""

    def __init__(self, console, log_file, lock):
        self.console, self.log_file, self.lock = console, log_file, lock

    def write(self, message):
        with self.lock:
            self.console.write(message)
            if not self.log_file.closed:
                self.log_file.write(message.replace("\r", "\n"))
                self.log_file.flush()
        return len(message)

    def flush(self):
        with self.lock:
            self.console.flush()
            if not self.log_file.closed:
                self.log_file.flush()

    def close(self):
        # Third-party logging (absl/TensorFlow) can retain this stream until
        # interpreter shutdown. This wrapper owns neither stream.
        pass

    @property
    def closed(self):
        return False

    def isatty(self):
        return False

    @property
    def encoding(self):
        return getattr(self.console, "encoding", "utf-8")

    def fileno(self):
        return self.console.fileno()


def parse_args(argv=None):
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(
        description="Train/evaluate SmartCry: belly_pain, hungry, lonely_scared, tired_discomfort.",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
        epilog="Examples: python train.py --audit-only | python train.py --quick | python train.py --epochs 80 --features mfcc logmel",
    )
    parser.add_argument(
        "--data-dir",
        type=Path,
        default=here / "dataset",
        help="Parent of the four class folders",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=here / "output_v3_4class",
        help="Parent directory for timestamped runs",
    )
    parser.add_argument(
        "--features", nargs="+", choices=["mfcc", "logmel"], default=["mfcc", "logmel"]
    )
    parser.add_argument(
        "--epochs",
        type=int,
        default=None,
        help="Maximum student epochs (80 normally, 2 with --quick)",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=None,
        help="Must be a positive multiple of four (32 normally, 16 with --quick)",
    )
    parser.add_argument(
        "--min-epochs",
        type=int,
        default=None,
        help="Early-stopping warm-up (20 normally, capped at --epochs)",
    )
    parser.add_argument(
        "--patience",
        type=int,
        default=None,
        help="Early-stopping patience (15 normally, 2 with --quick)",
    )
    parser.add_argument("--learning-rate", type=float, default=5e-4)
    parser.add_argument(
        "--seed", type=int, default=42, help="Training/augmentation seed"
    )
    parser.add_argument(
        "--split-seed", type=int, default=42, help="Independent, fixed data-split seed"
    )
    parser.add_argument(
        "--split-manifest", type=Path, help="Reuse an existing clean_split_manifest.csv"
    )
    parser.add_argument(
        "--source-groups",
        type=Path,
        help="CSV of verified IDs: relative_path,source_group",
    )
    parser.add_argument(
        "--bootstrap-draws",
        type=int,
        default=None,
        help="Source-group bootstrap draws (1000 normally, 30 with --quick)",
    )
    parser.add_argument(
        "--teacher",
        action="store_true",
        help="Also train/export the optional MobileNet teacher",
    )
    parser.add_argument(
        "--distill",
        action="store_true",
        help="Also compare KD candidates; implies --teacher",
    )
    parser.add_argument("--teacher-head-epochs", type=int, default=None)
    parser.add_argument("--teacher-finetune-epochs", type=int, default=None)
    parser.add_argument(
        "--tensorboard",
        action="store_true",
        help="Write optional TensorBoard event files",
    )
    parser.add_argument("--cpu", action="store_true", help="Hide GPUs for this process")
    parser.add_argument(
        "--quick",
        action="store_true",
        help="Integration smoke run; never accepted for deployment",
    )
    parser.add_argument(
        "--audit-only",
        action="store_true",
        help="Decode/audit/split data and plot distributions without training",
    )
    parser.add_argument(
        "--no-zip",
        action="store_true",
        help="Skip the final ZIP; all run artifacts remain on disk",
    )
    parser.add_argument("--log-level", choices=["INFO", "DEBUG"], default="INFO")
    args = parser.parse_args(argv)
    defaults = {
        "epochs": 2 if args.quick else 80,
        "batch_size": 16 if args.quick else 32,
        "patience": 2 if args.quick else 15,
        "bootstrap_draws": 30 if args.quick else 1000,
        "teacher_head_epochs": 1 if args.quick else 20,
        "teacher_finetune_epochs": 1 if args.quick else 20,
    }
    for name, default in defaults.items():
        if getattr(args, name) is None:
            setattr(args, name, default)
        if getattr(args, name) < 1:
            parser.error(f"--{name.replace('_', '-')} must be positive")
    if args.min_epochs is None:
        args.min_epochs = min(1 if args.quick else 20, args.epochs)
    if not 1 <= args.min_epochs <= args.epochs:
        parser.error("--min-epochs must be between 1 and --epochs")
    if args.batch_size % 4:
        parser.error("--batch-size must be divisible by four")
    if not 0 < args.learning_rate < float("inf"):
        parser.error("--learning-rate must be finite and positive")
    if (
        min(args.seed, args.split_seed) < 0
        or max(args.seed, args.split_seed) > 2**31 - 21
    ):
        parser.error("Seeds must be between 0 and 2**31-21")
    if len(args.features) != len(set(args.features)):
        parser.error("--features must not contain duplicates")
    args.data_dir = args.data_dir.expanduser().resolve()
    args.output_dir = args.output_dir.expanduser().resolve()
    if not args.data_dir.is_dir():
        parser.error(f"Dataset does not exist: {args.data_dir}")
    if args.output_dir.is_relative_to(args.data_dir):
        parser.error("--output-dir must be outside the dataset directory")
    for name in ("source_groups", "split_manifest"):
        value = getattr(args, name)
        if value is not None:
            value = value.expanduser().resolve()
            if not value.is_file():
                parser.error(f"File does not exist: {value}")
            setattr(args, name, value)
    return args


def write_manifest(run_dir):
    manifest = {}
    for path in sorted(run_dir.rglob("*")):
        relative = path.relative_to(run_dir)
        if (
            not path.is_file()
            or relative.parts[0] == "_tmp"
            or path.name == "artifact_manifest.json"
        ):
            continue
        digest = hashlib.sha256()
        with path.open("rb") as handle:
            for block in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(block)
        manifest[relative.as_posix()] = {
            "bytes": path.stat().st_size,
            "sha256": digest.hexdigest(),
        }
    (run_dir / "artifact_manifest.json").write_text(
        json.dumps(manifest, indent=2), encoding="utf-8"
    )


def main(argv=None):
    args = parse_args(argv)
    started = time.perf_counter()
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S_%fZ")
    args.run_dir = args.output_dir / (("smoke_" if args.quick else "") + stamp)
    args.run_dir.mkdir(parents=True, exist_ok=False)
    scratch = args.run_dir / "_tmp"
    scratch.mkdir()
    # Work around restricted temp directories and keep transient ML files out of the archive.
    tempfile.tempdir = str(scratch)
    for name in ("TEMP", "TMP", "TMPDIR"):
        os.environ[name] = str(scratch)
    os.environ.setdefault("NUMBA_CACHE_DIR", str(scratch / "numba"))
    os.environ.setdefault("MPLCONFIGDIR", str(scratch / "matplotlib"))
    os.environ["MPLBACKEND"] = "Agg"
    os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
    if args.cpu:
        os.environ["CUDA_VISIBLE_DEVICES"] = "-1"
    command = {k: str(v) if isinstance(v, Path) else v for k, v in vars(args).items()}
    (args.run_dir / "command.json").write_text(
        json.dumps(command, indent=2), encoding="utf-8"
    )
    logger = logging.getLogger("smartcry.train")
    logger.setLevel(getattr(logging, args.log_level))
    logger.propagate = False
    exit_code = 0
    result = {"mode": "audit" if args.audit_only else "training", "status": "failed"}
    lock = threading.RLock()
    with (args.run_dir / "train.log").open(
        "w", encoding="utf-8", buffering=1
    ) as log_file:
        out, err = (
            TeeStream(sys.stdout, log_file, lock),
            TeeStream(sys.stderr, log_file, lock),
        )
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            handler = logging.StreamHandler(sys.stdout)
            handler.setFormatter(
                logging.Formatter(
                    "%(asctime)s | %(levelname)s | %(message)s", "%Y-%m-%d %H:%M:%S"
                )
            )
            logger.addHandler(handler)
            try:
                logger.info("Run directory: %s", args.run_dir)
                logger.info("Logs: train.log; progress: *_history.csv; figures: plots/")
                result = run(args, logger)
                result["status"] = "completed"
            except KeyboardInterrupt:
                exit_code = 130
                result["status"] = "interrupted"
                logger.warning(
                    "Interrupted. Saved checkpoints/CSV logs remain in %s", args.run_dir
                )
            except Exception as exc:
                exit_code = 1
                result["error"] = f"{type(exc).__name__}: {exc}"
                logger.exception(
                    'Run failed; inspect train.log. Install dependencies with: python -m pip install -r "%s"',
                    Path(__file__).with_name("requirements.txt"),
                )
            finally:
                if exit_code:
                    for history in args.run_dir.glob("student_*_history.csv"):
                        try:
                            plot_training_history(
                                args.run_dir,
                                history.stem.removesuffix("_history"),
                                [
                                    "belly_pain",
                                    "hungry",
                                    "lonely_scared",
                                    "tired_discomfort",
                                ],
                            )
                        except Exception:
                            logger.debug(
                                "Could not plot partial history", exc_info=True
                            )
                result["elapsed_seconds"] = round(time.perf_counter() - started, 2)
                result["output_dir"] = str(args.run_dir)
                (args.run_dir / "summary.json").write_text(
                    json.dumps(result, indent=2, allow_nan=False), encoding="utf-8"
                )
                logger.info(
                    "Status=%s; elapsed=%.1fs; output=%s",
                    result["status"],
                    result["elapsed_seconds"],
                    args.run_dir,
                )
                logger.removeHandler(handler)
                handler.close()
    write_manifest(args.run_dir)
    if not exit_code and not args.audit_only and not args.no_zip:
        archive_dir = args.output_dir / "exports"
        archive_dir.mkdir(exist_ok=True)
        archive = archive_dir / f"smartcry_4class_{args.run_dir.name}.zip"
        with zipfile.ZipFile(archive, "w", compression=zipfile.ZIP_DEFLATED) as package:
            for path in sorted(args.run_dir.rglob("*")):
                relative = path.relative_to(args.run_dir)
                if path.is_file() and relative.parts[0] != "_tmp":
                    package.write(path, relative.as_posix())
        print("ZIP:", archive, flush=True)
    print("Summary:", args.run_dir / "summary.json", flush=True)
    return exit_code


def plot_dataset_audit(output_dir, manifest, clean, classes):
    import matplotlib.pyplot as plt
    import numpy as np
    import pandas as pd

    folder = output_dir / "plots"
    folder.mkdir(exist_ok=True)
    labels = [name.replace("_", "\n") for name in classes]
    raw = manifest.class_name.value_counts().reindex(classes, fill_value=0)
    kept = clean.class_name.value_counts().reindex(classes, fill_value=0)
    groups = (
        clean.groupby("class_name")
        .source_group.nunique()
        .reindex(classes, fill_value=0)
    )
    fig, axes = plt.subplots(1, 2, figsize=(12, 5))
    x = np.arange(len(classes))
    axes[0].bar(x - 0.2, raw, 0.4, label="Raw files")
    axes[0].bar(x + 0.2, kept, 0.4, label="Usable files")
    axes[0].set_xticks(x, labels)
    axes[0].set_title("Before / after audit")
    axes[0].set_ylabel("Files")
    axes[0].legend()
    bars = axes[1].bar(x, groups, color="#33858b")
    axes[1].bar_label(bars)
    axes[1].set_xticks(x, labels)
    axes[1].set_title("Independent groups (provenance heuristic)")
    axes[1].set_ylabel("Groups")
    fig.tight_layout()
    fig.savefig(folder / "data_distribution.png", dpi=160)
    plt.close(fig)
    table = pd.crosstab(clean.class_name, clean.split).reindex(classes, fill_value=0)
    table = table.reindex(columns=["train", "validation", "test"], fill_value=0)
    fig, ax = plt.subplots(figsize=(10, 5))
    table.set_axis(labels).plot.bar(
        ax=ax, rot=0, color=["#33858b", "#e8a33e", "#7c66ab"]
    )
    for container in ax.containers:
        ax.bar_label(container, fontsize=8)
    ax.set_title("Group-disjoint data split")
    ax.set_ylabel("Files")
    ax.set_xlabel("")
    fig.tight_layout()
    fig.savefig(folder / "split_distribution.png", dpi=160)
    plt.close(fig)
    table.to_csv(output_dir / "split_distribution.csv")


def plot_training_history(output_dir, name, classes):
    import matplotlib.pyplot as plt
    import pandas as pd

    history = pd.read_csv(output_dir / (name + "_history.csv"))
    if history.empty:
        return
    folder = output_dir / "plots"
    folder.mkdir(exist_ok=True)
    fig, axes = plt.subplots(2, 2, figsize=(12, 8))
    panels = [
        (["train_macro_f1", "val_macro_f1"], "Clean train / validation macro-F1"),
        (["train_hard_ce", "val_hard_ce"], "Hard-label cross-entropy"),
        (["objective_loss"], "Augmented training objective"),
        (["learning_rate"], "Learning rate"),
    ]
    for ax, (columns, title) in zip(axes.flat, panels):
        for column in columns:
            if column in history:
                ax.plot(history.epoch, history[column], marker=".", label=column)
        ax.set_title(title)
        ax.set_xlabel("Epoch")
        ax.grid(alpha=0.25)
        ax.legend(fontsize=8)
    axes[0, 0].set_ylim(0, 1.02)
    fig.suptitle(name)
    fig.tight_layout()
    fig.savefig(folder / ("training_" + name + ".png"), dpi=160)
    plt.close(fig)
    fig, axes = plt.subplots(2, 2, figsize=(12, 7), sharey=True)
    for ax, label in zip(axes.flat, classes):
        for split, style in [("train", "--"), ("val", "-")]:
            column = f"{split}_recall_{label}"
            if column in history:
                ax.plot(history.epoch, history[column], style, label=split)
        ax.set_title(label)
        ax.set_xlabel("Epoch")
        ax.set_ylabel("Recall")
        ax.set_ylim(0, 1.02)
        ax.legend()
        ax.grid(alpha=0.25)
    fig.suptitle("Recall per class: " + name)
    fig.tight_layout()
    fig.savefig(folder / ("recall_" + name + ".png"), dpi=160)
    plt.close(fig)


def save_evaluation_artifacts(
    output_dir,
    classes,
    test_df,
    y_test,
    formats,
    test_results,
    candidates,
    selected,
    rejection_reasons,
    quick_mode,
):
    import matplotlib.pyplot as plt
    import numpy as np
    import pandas as pd
    import seaborn as sns
    from scipy.special import softmax
    from sklearn.metrics import (
        average_precision_score,
        precision_recall_curve,
        roc_auc_score,
        roc_curve,
    )

    folder = output_dir / "plots"
    folder.mkdir(exist_ok=True)
    display_labels = [name.replace("_", "\n") for name in classes]
    comparison = []
    for name, logits in formats.items():
        metrics = test_results[name]
        matrix = np.asarray(metrics["confusion_matrix"])
        normalized = matrix / np.maximum(matrix.sum(axis=1, keepdims=True), 1)
        fig, axes = plt.subplots(1, 2, figsize=(13, 5))
        for ax, values, fmt, title in zip(
            axes,
            [matrix, normalized],
            ["d", ".2f"],
            ["Counts", "Normalized by actual class"],
        ):
            sns.heatmap(
                values,
                annot=True,
                fmt=fmt,
                cmap="Blues",
                xticklabels=display_labels,
                yticklabels=display_labels,
                ax=ax,
                vmin=0,
                vmax=1 if fmt == ".2f" else None,
            )
            ax.set_title(title)
            ax.set_xlabel("Predicted")
            ax.set_ylabel("Actual")
            ax.tick_params(axis="y", rotation=0)
        fig.suptitle(name + " - final test")
        fig.tight_layout()
        fig.savefig(folder / ("confusion_" + name + ".png"), dpi=160)
        plt.close(fig)

        report = pd.DataFrame(metrics["classification_report"]).T
        report.to_csv(output_dir / ("classification_report_" + name + ".csv"))
        per_class = report.loc[classes, ["precision", "recall", "f1-score"]]
        fig, ax = plt.subplots(figsize=(10, 5))
        per_class.set_axis(display_labels).plot.bar(
            ax=ax, rot=0, color=["#33858b", "#e8a33e", "#7c66ab"]
        )
        ax.set_ylim(0, 1.1)
        ax.set_title(name + " - per-class test metrics")
        ax.set_ylabel("Score")
        ax.set_xlabel("")
        for container in ax.containers:
            ax.bar_label(container, fmt="%.2f", fontsize=7)
        fig.tight_layout()
        fig.savefig(folder / ("per_class_" + name + ".png"), dpi=160)
        plt.close(fig)

        probabilities = softmax(np.asarray(logits), axis=1)
        predicted = probabilities.argmax(axis=1)
        predictions = test_df[["relative_path", "source_group", "class_name"]].copy()
        predictions = predictions.rename(columns={"class_name": "actual_label"})
        predictions["predicted_label"] = [classes[i] for i in predicted]
        predictions["confidence"] = probabilities.max(axis=1)
        predictions["correct"] = predicted == y_test
        for i, label in enumerate(classes):
            predictions["probability_" + label] = probabilities[:, i]
        predictions.to_csv(
            output_dir / ("test_predictions_" + name + ".csv"), index=False
        )
        predictions.loc[~predictions.correct].to_csv(
            output_dir / ("misclassified_" + name + ".csv"), index=False
        )

        fig, axes = plt.subplots(1, 2, figsize=(13, 5))
        curve_metrics = {}
        for i, label in enumerate(classes):
            binary = (y_test == i).astype(int)
            if np.unique(binary).size < 2:
                continue
            precision, recall, _ = precision_recall_curve(binary, probabilities[:, i])
            ap = float(average_precision_score(binary, probabilities[:, i]))
            fpr, tpr, _ = roc_curve(binary, probabilities[:, i])
            auc = float(roc_auc_score(binary, probabilities[:, i]))
            axes[0].plot(recall, precision, label=f"{label} AP={ap:.3f}")
            axes[1].plot(fpr, tpr, label=f"{label} AUC={auc:.3f}")
            curve_metrics[label] = dict(
                average_precision=ap, roc_auc=auc, support=int(binary.sum())
            )
        axes[0].set_title("One-vs-rest precision-recall")
        axes[0].set_xlabel("Recall")
        axes[0].set_ylabel("Precision")
        axes[1].plot([0, 1], [0, 1], "--", color="gray")
        axes[1].set_title("One-vs-rest ROC")
        axes[1].set_xlabel("False positive rate")
        axes[1].set_ylabel("True positive rate")
        for ax in axes:
            ax.set_xlim(0, 1)
            ax.set_ylim(0, 1.05)
            ax.legend(fontsize=8)
            ax.grid(alpha=0.25)
        fig.suptitle(name + " - final test scores")
        fig.tight_layout()
        fig.savefig(folder / ("curves_" + name + ".png"), dpi=160)
        plt.close(fig)
        (output_dir / ("curve_metrics_" + name + ".json")).write_text(
            json.dumps(curve_metrics, indent=2), encoding="utf-8"
        )
        comparison.append(
            dict(
                model=name,
                macro_f1=metrics["macro_f1"],
                balanced_accuracy=metrics["balanced_accuracy"],
                accuracy=metrics["accuracy"],
            )
        )

    comparison = pd.DataFrame(comparison).set_index("model")
    comparison.to_csv(output_dir / "test_model_comparison.csv")
    fig, ax = plt.subplots(figsize=(11, 6))
    comparison.plot.bar(ax=ax, rot=20, color=["#33858b", "#e8a33e", "#7c66ab"])
    ax.axhline(
        test_results["majority_only"]["macro_f1"],
        linestyle="--",
        color="gray",
        label="Majority-only macro-F1",
    )
    ax.set_ylim(0, 1.1)
    ax.set_title("Selected model formats - final test")
    ax.set_ylabel("Score")
    ax.set_xlabel("")
    ax.legend(fontsize=8)
    fig.tight_layout()
    fig.savefig(folder / "model_comparison.png", dpi=160)
    plt.close(fig)
    rows = [
        dict(
            name=c["name"],
            feature=c["feature"],
            distillation=c["distillation"],
            params=c["params"],
            best_epoch=c["best_epoch"],
            validation_macro_f1=c["validation"]["macro_f1"],
            validation_hard_ce=c["validation"]["hard_ce"],
            validation_accepted=c["validation_accepted"],
        )
        for c in candidates
    ]
    pd.DataFrame(rows).to_csv(output_dir / "validation_candidates.csv", index=False)
    audit = json.loads((output_dir / "data_summary.json").read_text(encoding="utf-8"))
    lines = [
        "# SmartCry training report",
        "",
        "**QUICK RUN: integration test only; not deployment evidence.**"
        if quick_mode
        else "Model selection used validation only; test was evaluated after selection.",
        "",
        f"Selected candidate: **{selected['name']}**, feature={selected['feature']}, parameters={selected['params']}, best epoch={selected['best_epoch']}.",
        "",
        f"Usable recordings: {audit['usable']} / {audit['raw']}; split: {audit['split_counts']}.",
        "",
        "## Validation selection",
        "",
        "| Candidate | Epoch | Macro-F1 | Hard CE | Accepted |",
        "| --- | ---: | ---: | ---: | --- |",
    ]
    for row in rows:
        lines.append(
            f"| {row['name']} | {row['best_epoch']} | {row['validation_macro_f1']:.4f} | {row['validation_hard_ce']:.4f} | {row['validation_accepted']} |"
        )
    lines += [
        "",
        "## Final test",
        "",
        "| Format | Macro-F1 | Balanced accuracy | Accuracy |",
        "| --- | ---: | ---: | ---: |",
    ]
    for name, row in comparison.iterrows():
        lines.append(
            f"| {name} | {row.macro_f1:.4f} | {row.balanced_accuracy:.4f} | {row.accuracy:.4f} |"
        )
    lines += [
        "",
        f"Majority-only test macro-F1: {test_results['majority_only']['macro_f1']:.4f}.",
        "",
        "## Export status",
        "",
        "Validation gate passed; hardware validation is still required."
        if not rejection_reasons
        else "Diagnostic export; no C header was emitted.",
    ]
    lines += ["- " + reason for reason in rejection_reasons]
    lines += [
        "",
        "Four-class enum/alarm mapping and the selected DSP frontend must be updated together on ESP32.",
        "",
        "## Figures",
        "",
        "![Data](plots/data_distribution.png)",
        "![Split](plots/split_distribution.png)",
        "![Selected model formats](plots/model_comparison.png)",
    ]
    for row in rows:
        name = row["name"]
        lines += [
            f"![Training {name}](plots/training_{name}.png)",
            f"![Recall {name}](plots/recall_{name}.png)",
        ]
    for name in formats:
        lines += [
            f"![Confusion {name}](plots/confusion_{name}.png)",
            f"![Class metrics {name}](plots/per_class_{name}.png)",
            f"![PR/ROC {name}](plots/curves_{name}.png)",
        ]
    lines += [
        "",
        "## Files to inspect",
        "",
        "- `train.log`: console log and errors.",
        "- `*_history.csv`: epoch loss/F1/recall/prediction counts/learning rate.",
        "- `test_predictions_*.csv` and `misclassified_*.csv`: individual test decisions and scores.",
        "- `classification_report_*.csv`, `metrics.json`: test metrics and source-group intervals.",
        "- `student_preprocessing_config.json`, `class_mapping.json`, `frontend_reference*`: deployment/DSP contract.",
        "",
        "Filename-derived source groups are a provenance heuristic, not proof of child-independent evaluation.",
    ]
    (output_dir / "REPORT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def run(args, logger):
    """Execute the standalone four-class pipeline; no notebook dependency."""

    logger.info("1/10 Configure runtime")
    import os, re, sys, json, random, hashlib, shutil, warnings
    from pathlib import Path
    from datetime import datetime, timezone
    from collections import Counter
    from functools import lru_cache

    os.environ.setdefault("TF_DETERMINISTIC_OPS", "1")
    import numpy as np
    import pandas as pd
    import librosa
    import subprocess
    import imageio_ffmpeg
    import matplotlib.pyplot as plt
    import seaborn as sns
    from tqdm.auto import tqdm
    from scipy.special import softmax
    from sklearn.model_selection import StratifiedGroupKFold
    from sklearn.metrics import (
        accuracy_score,
        classification_report,
        confusion_matrix,
        f1_score,
        recall_score,
    )
    import tensorflow as tf
    from tensorflow import keras
    from tensorflow.keras import layers

    SEED = args.seed
    random.seed(SEED)
    np.random.seed(SEED)
    keras.utils.set_random_seed(SEED)
    for gpu in tf.config.list_physical_devices("GPU"):
        try:
            tf.config.experimental.set_memory_growth(gpu, True)
        except RuntimeError:
            pass
    QUICK_MODE = args.quick
    RUN_TEACHER = args.teacher or args.distill
    RUN_DISTILLATION = args.distill
    SOURCE_GROUPS_OVERRIDE = args.source_groups
    SPLIT_MANIFEST_OVERRIDE = args.split_manifest

    class CFG:
        CLASSES = ["belly_pain", "hungry", "lonely_scared", "tired_discomfort"]
        NUM_CLASSES = len(CLASSES)
        AUDIO_EXTS = {".wav", ".ogg", ".mp3", ".flac", ".m4a", ".3gp"}
        SAMPLE_RATE = 16000
        DURATION = 5
        N_SAMPLES = 80000
        STUDENT_N_FFT = 1024
        STUDENT_HOP = 256
        STUDENT_N_MFCC = 20
        STUDENT_FRAMES = 1 + (N_SAMPLES - STUDENT_N_FFT) // STUDENT_HOP
        FEATURES = ("mfcc", "logmel")
        LOGMEL_BINS = 40
        MFCC_MELS = 128
        BATCH_SIZE = 16 if QUICK_MODE else 32
        STUDENT_EPOCHS = 2 if QUICK_MODE else 80
        MIN_EPOCHS = 1 if QUICK_MODE else 20
        STUDENT_PATIENCE = 2 if QUICK_MODE else 15
        LR = 5e-4
        WEIGHT_DECAY = 1e-4
        F1_DELTA = 1e-4
        CE_DELTA = 1e-4
        KD_ALPHA = 0.90
        KD_TEMPERATURE = 2.0
        N_SPLITS = 5
        SPLIT_SEED = args.seed
        SPLIT_SEEDS = 20
        MIN_HOLDOUT_CLASS_FILES = 2 if QUICK_MODE else 5
        MIN_HOLDOUT_CLASS_GROUPS = 2
        MIN_HOLDOUT_FRACTION = 0.12
        MIN_VAL_MACRO_F1 = 0.45
        MIN_VAL_CLASS_RECALL = 0.10
        MAX_QUANT_F1_DROP = 0.03
        MAX_STUDENT_INT8_BYTES = 180 * 1024
        BOOTSTRAP_DRAWS = 30 if QUICK_MODE else 1000
        # Optional legacy image-pretrained teacher comparison, with corrected frozen BN.
        N_MELS = 128
        N_FFT = 2048
        HOP_LENGTH = 512
        F_MIN = 20
        F_MAX = 8000
        IMG_SIZE = 224
        HEAD_EPOCHS = 1 if QUICK_MODE else 20
        FINETUNE_EPOCHS = 1 if QUICK_MODE else 20
        PATIENCE = 1 if QUICK_MODE else 7
        LR_HEAD = 5e-4
        LR_FINETUNE = 5e-5
        LABEL_SMOOTHING = 0.03
        MIXUP_ALPHA = 0.1

    CFG.FEATURES = tuple(args.features)
    CFG.BATCH_SIZE = args.batch_size
    CFG.STUDENT_EPOCHS = args.epochs
    CFG.MIN_EPOCHS = args.min_epochs
    CFG.STUDENT_PATIENCE = args.patience
    CFG.LR = args.learning_rate
    CFG.SPLIT_SEED = args.split_seed
    CFG.BOOTSTRAP_DRAWS = args.bootstrap_draws
    CFG.HEAD_EPOCHS = args.teacher_head_epochs
    CFG.FINETUNE_EPOCHS = args.teacher_finetune_epochs
    DATASET_DIR = args.data_dir
    OUTPUT_DIR = args.run_dir
    actual = {
        p.name
        for p in DATASET_DIR.iterdir()
        if p.is_dir() and not p.name.startswith(".")
    }
    if actual != set(CFG.CLASSES):
        raise ValueError(
            f"Expected four class folders {CFG.CLASSES}; found {sorted(actual)}"
        )

    def write_json(name, value):
        (OUTPUT_DIR / name).write_text(
            json.dumps(value, indent=2, ensure_ascii=False, allow_nan=False),
            encoding="utf-8",
        )

    run_config = {k: getattr(CFG, k) for k in vars(CFG) if k.isupper()}
    run_config["AUDIO_EXTS"] = sorted(CFG.AUDIO_EXTS)
    write_json(
        "run_config.json",
        dict(
            run_config,
            seed=SEED,
            quick_mode=QUICK_MODE,
            run_teacher=RUN_TEACHER,
            run_distillation=RUN_DISTILLATION,
            tensorflow=tf.__version__,
            librosa=librosa.__version__,
            dataset=str(DATASET_DIR),
        ),
    )
    if RUN_TEACHER:
        import torch
        import torch.nn as nn
        import torch.nn.functional as F
        import torch.optim as optim
        import torchaudio
        import torchaudio.transforms as AT
        import torchaudio.functional as AF
        from torch.utils.data import Dataset, DataLoader, WeightedRandomSampler
        from torchvision import models

        torch.manual_seed(SEED)
        if torch.cuda.is_available():
            torch.cuda.manual_seed_all(SEED)
        DEVICE = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print("Dataset:", DATASET_DIR, "\nRun:", OUTPUT_DIR, "\nClasses:", CFG.CLASSES)
    logger.info(
        "TensorFlow=%s Keras=%s; devices=%s",
        tf.__version__,
        keras.__version__,
        tf.config.list_physical_devices(),
    )
    logger.info(
        "Features=%s; epochs=%d; min_epochs=%d; batch=%d; seed=%d; split_seed=%d",
        CFG.FEATURES,
        CFG.STUDENT_EPOCHS,
        CFG.MIN_EPOCHS,
        CFG.BATCH_SIZE,
        SEED,
        CFG.SPLIT_SEED,
    )
    logger.info(
        "Teacher=%s; distillation=%s; quick=%s",
        RUN_TEACHER,
        RUN_DISTILLATION,
        QUICK_MODE,
    )

    logger.info("2/10 Audit exact duplicates and labels")
    UUID_RE = re.compile(
        r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", re.I
    )
    GENERIC_RE = re.compile(r"^\d+c\.[^.]+$", re.I)
    CODE_TO_CLASS = {
        "bp": "belly_pain",
        "bu": "belly_pain",
        "hu": "hungry",
        "lo": "lonely_scared",
        "sc": "lonely_scared",
        "ti": "tired_discomfort",
        "dc": "tired_discomfort",
        "ch": "tired_discomfort",
    }

    def file_hash(path):
        h = hashlib.sha256()
        with open(path, "rb") as f:
            for block in iter(lambda: f.read(1024 * 1024), b""):
                h.update(block)
        return h.hexdigest()

    def encoded_class(filename):
        m = re.search(r"-([a-z]{2})\.[^.]+$", filename.lower())
        if not m:
            m = re.match(r"^(bp|bu|hu|lo|sc|ti|dc|ch)[-_]", filename.lower())
        return CODE_TO_CLASS.get(m.group(1)) if m else None

    def source_id(filename):
        name = filename.lower()
        match = UUID_RE.search(name)
        if match:
            return "uuid:" + match.group(0)
        stem = re.sub(r"^(?:aug-|generated\d+_)", "", Path(name).stem)
        stem = re.sub(r"\s*(?:-\s*)?copy.*$", "", stem)
        match = re.match(r"^(lo|sc|ch|dc|bp|bu|ti)[-_]?\d+$", stem)
        if match:
            return "series:" + match.group(1)
        return "file:" + stem

    class UnionFind:
        def __init__(self):
            self.parent = {}

        def find(self, x):
            self.parent.setdefault(x, x)
            if self.parent[x] != x:
                self.parent[x] = self.find(self.parent[x])
            return self.parent[x]

        def union(self, a, b):
            a, b = self.find(a), self.find(b)
            if a != b:
                self.parent[max(a, b)] = min(a, b)

    def resolve_manifest(rows):
        frame = pd.DataFrame(rows).copy()
        uf = UnionFind()
        for _, group in frame.groupby("sha256", sort=True):
            ids = sorted(set(group.source_hint))
            for sid in ids:
                uf.union(ids[0], sid)
        for _, group in frame[frame.status.eq("pending")].groupby("sha256", sort=True):
            idx = list(group.index)
            if group.class_name.nunique() == 1:
                eligible = [
                    i
                    for i in idx
                    if pd.isna(frame.at[i, "encoded_class"])
                    or frame.at[i, "encoded_class"] == frame.at[i, "class_name"]
                ]
                reason = "canonical_unique_or_same_label"
            else:
                eligible = [
                    i
                    for i in idx
                    if frame.at[i, "encoded_class"] == frame.at[i, "class_name"]
                ]
                if len({frame.at[i, "class_name"] for i in eligible}) != 1:
                    eligible = []
                reason = "trusted_merged_code_resolved_conflict"
            if not eligible:
                frame.loc[idx, ["status", "reason"]] = [
                    "exclude",
                    "unresolved_label_conflict",
                ]
                continue
            eligible.sort(
                key=lambda i: (
                    bool(GENERIC_RE.match(frame.at[i, "filename"])),
                    frame.at[i, "relative_path"],
                )
            )
            frame.loc[idx, ["status", "reason"]] = ["exclude", "exact_duplicate"]
            frame.loc[eligible[0], ["status", "reason"]] = ["keep", reason]
        frame["source_group"] = [uf.find(s) for s in frame.source_hint]
        assert not frame.status.eq("pending").any()
        return frame

    source_overrides = {}
    if SOURCE_GROUPS_OVERRIDE:
        overrides = pd.read_csv(SOURCE_GROUPS_OVERRIDE, dtype=str)
        assert {"relative_path", "source_group"} <= set(overrides.columns)
        assert (
            not overrides.relative_path.duplicated().any()
            and not overrides.source_group.isna().any()
        )
        source_overrides = dict(zip(overrides.relative_path, overrides.source_group))
    rows = []
    for label, class_name in enumerate(CFG.CLASSES):
        for p in sorted((DATASET_DIR / class_name).rglob("*")):
            if not p.is_file() or p.suffix.lower() not in CFG.AUDIO_EXTS:
                continue
            rel = p.relative_to(DATASET_DIR).as_posix()
            lower = p.name.lower()
            pregen = lower.startswith(("aug-", "generated")) or "copy" in lower
            rows.append(
                dict(
                    path=str(p.resolve()),
                    relative_path=rel,
                    filename=p.name,
                    class_name=class_name,
                    label=label,
                    encoded_class=encoded_class(p.name),
                    sha256=file_hash(p),
                    source_hint=(
                        "verified:" + source_overrides[rel]
                        if rel in source_overrides
                        else source_id(p.name)
                    ),
                    status="exclude" if pregen else "pending",
                    reason="pre_generated_or_copy" if pregen else "pending",
                )
            )
    assert rows, "No audio found."
    manifest = resolve_manifest(rows)
    manifest.to_csv(OUTPUT_DIR / "data_manifest.csv", index=False)
    print("Raw:", len(manifest))
    print(manifest.groupby(["class_name", "status"]).size().unstack(fill_value=0))
    print(manifest.reason.value_counts())

    logger.info("3/10 Decode audio and audit PCM")

    def decode_audio(path):
        def decode_ffmpeg():
            command = [
                imageio_ffmpeg.get_ffmpeg_exe(),
                "-nostdin",
                "-v",
                "error",
                "-i",
                str(path),
                "-f",
                "f32le",
                "-acodec",
                "pcm_f32le",
                "-ac",
                "1",
                "-ar",
                str(CFG.SAMPLE_RATE),
                "pipe:1",
            ]
            process = subprocess.run(
                command, capture_output=True, timeout=60, check=False
            )
            if process.returncode:
                raise ValueError(
                    "FFmpeg decode failed: "
                    + process.stderr.decode("utf-8", errors="replace")[-500:]
                )
            return np.frombuffer(process.stdout, dtype="<f4").copy()

        if Path(path).suffix.lower() in {".3gp", ".m4a"}:
            y = decode_ffmpeg()
        else:
            try:
                y, _ = librosa.load(path, sr=CFG.SAMPLE_RATE, mono=True)
            except Exception:
                y = decode_ffmpeg()
        y = np.asarray(y, np.float32)
        if not len(y) or not np.isfinite(y).all():
            raise ValueError("Empty/non-finite audio")
        return y

    audio_rows = []
    for idx, row in tqdm(
        manifest[manifest.status.eq("keep")].iterrows(),
        total=int(manifest.status.eq("keep").sum()),
        desc="PCM audit",
    ):
        try:
            y = decode_audio(row.path)
            if len(y) < CFG.SAMPLE_RATE // 2:
                raise ValueError("Shorter than 0.5 seconds")
            if float(np.sqrt(np.mean(y * y))) < 1e-5:
                raise ValueError("Near-silent recording")
            pcm = np.rint(np.clip(y, -1, 1) * 32767).astype("<i2")
            audio_rows.append(
                dict(
                    index=int(idx),
                    pcm_sha256=hashlib.sha256(pcm.tobytes()).hexdigest(),
                    duration_seconds=len(y) / CFG.SAMPLE_RATE,
                    clipping_fraction=float(np.mean(np.abs(y) >= 0.999)),
                )
            )
        except Exception as exc:
            manifest.loc[idx, ["status", "reason"]] = [
                "exclude",
                "decode_or_quality_failure",
            ]
            manifest.loc[idx, "audit_error"] = f"{type(exc).__name__}: {exc}"
    assert audio_rows, "No usable decoded recordings."
    manifest = manifest.join(pd.DataFrame(audio_rows).set_index("index"))
    uf_pcm = UnionFind()
    for _, group in manifest[manifest.status.eq("keep")].groupby("pcm_sha256"):
        ids = sorted(set(group.source_group))
        for sid in ids:
            uf_pcm.union(ids[0], sid)
        if len(group) < 2:
            continue
        if group.class_name.nunique() > 1:
            manifest.loc[group.index, ["status", "reason"]] = [
                "exclude",
                "decoded_cross_label_conflict",
            ]
        else:
            canonical = sorted(
                group.index, key=lambda i: manifest.at[i, "relative_path"]
            )[0]
            manifest.loc[
                [i for i in group.index if i != canonical], ["status", "reason"]
            ] = ["exclude", "decoded_same_label_duplicate"]
    manifest["source_group"] = [uf_pcm.find(s) for s in manifest.source_group]
    manifest.to_csv(OUTPUT_DIR / "data_manifest.csv", index=False)
    clean = manifest[manifest.status.eq("keep")].copy().reset_index(drop=True)
    assert (
        not clean.sha256.duplicated().any() and not clean.pcm_sha256.duplicated().any()
    )
    assert set(clean.class_name) == set(CFG.CLASSES)
    audit_summary = (
        clean.groupby("class_name")
        .agg(
            files=("path", "size"),
            groups=("source_group", "nunique"),
            seconds=("duration_seconds", "sum"),
        )
        .reindex(CFG.CLASSES)
    )
    audit_summary.to_csv(OUTPUT_DIR / "class_audit.csv")
    print(audit_summary)

    logger.info("4/10 Split independent source groups")

    def choose_group_folds(df, seeds=None):
        y = df.label.to_numpy(dtype=int)
        groups = df.source_group.to_numpy()
        n = min(CFG.N_SPLITS, int(df.groupby("label").source_group.nunique().min()))
        if n < 3:
            raise ValueError("Need at least three independent groups per class.")
        overall = np.bincount(y, minlength=CFG.NUM_CLASSES) / len(y)
        target = np.array([1 - 2 / n, 1 / n, 1 / n])
        best = None
        for seed in (
            range(CFG.SPLIT_SEED, CFG.SPLIT_SEED + CFG.SPLIT_SEEDS)
            if seeds is None
            else seeds
        ):
            splitter = StratifiedGroupKFold(n_splits=n, shuffle=True, random_state=seed)
            folds = [
                idx for _, idx in splitter.split(np.zeros((len(df), 1)), y, groups)
            ]
            for ti in range(n):
                for vi in range(n):
                    if ti == vi:
                        continue
                    test, val = folds[ti], folds[vi]
                    train = np.setdiff1d(np.arange(len(df)), np.r_[test, val])
                    parts = [train, val, test]
                    if any(
                        len(p) == 0 or len(np.unique(y[p])) != CFG.NUM_CLASSES
                        for p in parts
                    ):
                        continue
                    if min(len(val), len(test)) < CFG.MIN_HOLDOUT_FRACTION * len(df):
                        continue
                    valid = all(
                        np.bincount(y[p], minlength=CFG.NUM_CLASSES).min()
                        >= CFG.MIN_HOLDOUT_CLASS_FILES
                        and df.iloc[p].groupby("label").source_group.nunique().min()
                        >= CFG.MIN_HOLDOUT_CLASS_GROUPS
                        for p in (val, test)
                    )
                    if not valid:
                        continue
                    score = sum(
                        np.abs(
                            np.bincount(y[p], minlength=CFG.NUM_CLASSES) / len(p)
                            - overall
                        ).sum()
                        for p in parts
                    )
                    score += (
                        3
                        * np.abs(
                            np.array([len(p) for p in parts]) / len(df) - target
                        ).sum()
                    )
                    # Penalize minority-class allocation errors too, not just majority-dominated proportions.
                    totals = np.bincount(y, minlength=CFG.NUM_CLASSES)
                    score += 2 * sum(
                        np.abs(
                            np.bincount(y[p], minlength=CFG.NUM_CLASSES) / totals
                            - target[j]
                        ).sum()
                        for j, p in enumerate(parts)
                    )
                    if best is None or score < best[0]:
                        best = (score, train, val, test)
        if best is None:
            raise ValueError(
                "No reliable group split. Review provenance / collect minority sources; do not randomly split sibling clips."
            )
        return best[1:]

    if SPLIT_MANIFEST_OVERRIDE:
        frozen = pd.read_csv(SPLIT_MANIFEST_OVERRIDE)
        assert not frozen.relative_path.duplicated().any()
        assert set(frozen.relative_path) == set(clean.relative_path), (
            "Dataset membership changed; version the experiment explicitly."
        )
        frozen = frozen.set_index("relative_path").loc[clean.relative_path]
        for key in ("sha256", "pcm_sha256", "source_group", "class_name"):
            assert np.array_equal(frozen[key].to_numpy(), clean[key].to_numpy()), (
                f"Frozen split identity changed: {key}"
            )
        assert set(frozen.split) == {"train", "validation", "test"}
        train_idx, val_idx, test_idx = [
            np.flatnonzero(frozen.split.to_numpy() == name)
            for name in ("train", "validation", "test")
        ]
        for part in (train_idx, val_idx, test_idx):
            assert len(np.unique(clean.iloc[part].label)) == CFG.NUM_CLASSES
        for part in (val_idx, test_idx):
            assert len(part) >= CFG.MIN_HOLDOUT_FRACTION * len(clean)
            assert (
                np.bincount(clean.iloc[part].label, minlength=CFG.NUM_CLASSES).min()
                >= CFG.MIN_HOLDOUT_CLASS_FILES
            )
            assert (
                clean.iloc[part].groupby("label").source_group.nunique().min()
                >= CFG.MIN_HOLDOUT_CLASS_GROUPS
            )
    else:
        train_idx, val_idx, test_idx = choose_group_folds(clean)
    for name, idx in [
        ("train", train_idx),
        ("validation", val_idx),
        ("test", test_idx),
    ]:
        clean.loc[idx, "split"] = name
    train_df = clean.iloc[train_idx].copy().reset_index(drop=True)
    val_df = clean.iloc[val_idx].copy().reset_index(drop=True)
    test_df = clean.iloc[test_idx].copy().reset_index(drop=True)
    for a, b in [(train_df, val_df), (train_df, test_df), (val_df, test_df)]:
        for key in ("source_group", "sha256", "pcm_sha256"):
            assert not set(a[key]) & set(b[key]), f"Leakage: {key}"
    clean.to_csv(OUTPUT_DIR / "clean_split_manifest.csv", index=False)
    split_fingerprint = hashlib.sha256(
        clean[["relative_path", "sha256", "source_group", "split"]]
        .to_csv(index=False)
        .encode()
    ).hexdigest()
    write_json(
        "split_identity.json",
        dict(
            sha256=split_fingerprint,
            grouping="filename heuristic + exact/PCM unions + optional verified overrides",
        ),
    )
    print(pd.crosstab(clean.class_name, clean.split).reindex(CFG.CLASSES))

    plot_dataset_audit(OUTPUT_DIR, manifest, clean, CFG.CLASSES)
    logger.info(
        "Usable data: %d/%d files; split=%s",
        len(clean),
        len(manifest),
        clean.split.value_counts().to_dict(),
    )
    write_json(
        "data_summary.json",
        dict(
            raw=len(manifest),
            usable=len(clean),
            per_class=clean.class_name.value_counts().reindex(CFG.CLASSES).to_dict(),
            split_counts=clean.split.value_counts().to_dict(),
            split_sha256=split_fingerprint,
        ),
    )
    if args.audit_only:
        logger.info("Audit only: no training or test inference was run.")
        return dict(
            mode="audit",
            classes=CFG.CLASSES,
            data_files=len(clean),
            output_dir=str(OUTPUT_DIR),
        )

    logger.info("5/10 Metrics and majority baseline")
    LABELS = list(range(CFG.NUM_CLASSES))

    def hard_ce(y, logits):
        p = softmax(np.asarray(logits), axis=1)
        return float(
            -np.log(np.clip(p[np.arange(len(y)), np.asarray(y, int)], 1e-9, 1)).mean()
        )

    def multiclass_metrics(y, logits):
        y = np.asarray(y, int)
        pred = np.asarray(logits).argmax(1)
        recalls = recall_score(y, pred, labels=LABELS, average=None, zero_division=0)
        return dict(
            accuracy=float(accuracy_score(y, pred)),
            balanced_accuracy=float(recalls.mean()),
            macro_f1=float(
                f1_score(y, pred, labels=LABELS, average="macro", zero_division=0)
            ),
            weighted_f1=float(
                f1_score(y, pred, labels=LABELS, average="weighted", zero_division=0)
            ),
            hard_ce=hard_ce(y, logits),
            recall_per_class=dict(zip(CFG.CLASSES, map(float, recalls))),
            prediction_counts=dict(
                zip(CFG.CLASSES, map(int, np.bincount(pred, minlength=CFG.NUM_CLASSES)))
            ),
            predicted_classes=int(len(np.unique(pred))),
            confusion_matrix=confusion_matrix(y, pred, labels=LABELS).tolist(),
        )

    def checkpoint_improved(macro, ce, best_macro, best_ce):
        return macro > best_macro + CFG.F1_DELTA or (
            abs(macro - best_macro) <= CFG.F1_DELTA and ce < best_ce - CFG.CE_DELTA
        )

    def quality_reasons(metrics, majority_macro):
        reasons = []
        if metrics["predicted_classes"] < CFG.NUM_CLASSES:
            reasons.append("Not all four classes predicted on validation")
        if metrics["macro_f1"] < max(CFG.MIN_VAL_MACRO_F1, majority_macro + 0.02):
            reasons.append("Validation macro-F1 below acceptance threshold")
        if min(metrics["recall_per_class"].values()) < CFG.MIN_VAL_CLASS_RECALL:
            reasons.append("At least one class has inadequate validation recall")
        return reasons

    y_train = train_df.label.to_numpy(dtype=np.int32)
    y_val = val_df.label.to_numpy(dtype=np.int32)
    majority_label = int(np.bincount(y_train, minlength=CFG.NUM_CLASSES).argmax())
    majority_val = multiclass_metrics(
        y_val, np.tile(np.eye(CFG.NUM_CLASSES)[majority_label], (len(y_val), 1))
    )
    print("Majority-only validation baseline:", majority_val)

    logger.info("6/10 Optional teacher")
    if RUN_TEACHER:

        class EmotionDataset(Dataset):
            def __init__(self, df, augment=False):
                self.df = df.reset_index(drop=True)
                self.augment = augment
                self.mel = AT.MelSpectrogram(
                    sample_rate=CFG.SAMPLE_RATE,
                    n_fft=CFG.N_FFT,
                    hop_length=CFG.HOP_LENGTH,
                    n_mels=CFG.N_MELS,
                    f_min=CFG.F_MIN,
                    f_max=CFG.F_MAX,
                    power=2.0,
                )
                self.db = AT.AmplitudeToDB(stype="power", top_db=80)
                self.fm = AT.FrequencyMasking(15)
                self.tm = AT.TimeMasking(25)

            def __len__(self):
                return len(self.df)

            def waveform(self, path):
                try:
                    wav, sr = torchaudio.load(path)
                    wav = wav.mean(0, keepdim=True)
                except Exception:
                    y, _ = librosa.load(path, sr=CFG.SAMPLE_RATE, mono=True)
                    return torch.tensor(y).float().unsqueeze(0)
                if sr != CFG.SAMPLE_RATE:
                    wav = AT.Resample(sr, CFG.SAMPLE_RATE)(wav)
                return wav

            def __getitem__(self, idx):
                row = self.df.iloc[idx]
                wav = self.waveform(row.path)
                if self.augment:
                    if random.random() < 0.5:
                        wav = torch.roll(wav, random.randint(-8000, 8000), dims=1)
                    if random.random() < 0.5:
                        wav = wav * random.uniform(0.75, 1.25)
                    if random.random() < 0.5:
                        wav = wav + torch.randn_like(wav) * random.uniform(0.001, 0.012)
                if wav.shape[1] > CFG.N_SAMPLES:
                    start = (
                        random.randint(0, wav.shape[1] - CFG.N_SAMPLES)
                        if self.augment
                        else (wav.shape[1] - CFG.N_SAMPLES) // 2
                    )
                    wav = wav[:, start : start + CFG.N_SAMPLES]
                else:
                    wav = F.pad(wav, (0, CFG.N_SAMPLES - wav.shape[1]))
                mel = self.db(self.mel(wav))
                mel = (mel - mel.mean()) / (mel.std() + 1e-6)
                if self.augment:
                    if random.random() < 0.5:
                        mel = self.fm(mel)
                    if random.random() < 0.5:
                        mel = self.tm(mel)
                d1 = AF.compute_deltas(mel)
                d2 = AF.compute_deltas(d1)
                image = torch.cat([mel, d1, d2], 0)
                image = F.interpolate(
                    image.unsqueeze(0),
                    (CFG.IMG_SIZE, CFG.IMG_SIZE),
                    mode="bilinear",
                    align_corners=False,
                ).squeeze(0)
                return image, int(row.label)

        train_ds = EmotionDataset(train_df, True)
        train_eval_ds = EmotionDataset(train_df, False)
        val_ds = EmotionDataset(val_df, False)
        test_ds = EmotionDataset(test_df, False)
        counts = Counter(train_df.label)
        max_count = max(counts.values())
        group_sizes = train_df.groupby(["label", "source_group"]).size().to_dict()
        class_groups = train_df.groupby("label").source_group.nunique().to_dict()
        class_sampler_weight = {k: 1.0 / v for k, v in counts.items()}
        sample_weights = [
            1.0
            / (class_groups[int(r.label)] * group_sizes[(int(r.label), r.source_group)])
            for r in train_df.itertuples()
        ]
        sampler = WeightedRandomSampler(
            sample_weights, len(sample_weights), replacement=True
        )
        kwargs = {
            "batch_size": CFG.BATCH_SIZE,
            "num_workers": 0 if os.name == "nt" else 2,
            "pin_memory": torch.cuda.is_available(),
        }
        train_loader = DataLoader(
            train_ds,
            sampler=sampler,
            drop_last=len(train_ds) >= CFG.BATCH_SIZE,
            **kwargs,
        )
        train_eval_loader = DataLoader(train_eval_ds, shuffle=False, **kwargs)
        val_loader = DataLoader(val_ds, shuffle=False, **kwargs)
        test_loader = DataLoader(test_ds, shuffle=False, **kwargs)
        print("Sampler class weights:", class_sampler_weight)

        class Teacher(nn.Module):
            def __init__(self, num_classes=CFG.NUM_CLASSES):
                super().__init__()
                self.net = models.mobilenet_v3_small(
                    weights=models.MobileNet_V3_Small_Weights.IMAGENET1K_V1
                )
                in_features = self.net.classifier[0].in_features
                self.net.classifier = nn.Sequential(
                    nn.Linear(in_features, 256),
                    nn.Hardswish(),
                    nn.BatchNorm1d(256),
                    nn.Dropout(0.35),
                    nn.Linear(256, num_classes),
                )
                self.freeze_backbone()

            def freeze_backbone(self):
                for p in self.net.features.parameters():
                    p.requires_grad = False

            def unfreeze_last(self, n=4):
                self.freeze_backbone()
                for layer in list(self.net.features.children())[-n:]:
                    for p in layer.parameters():
                        p.requires_grad = True

            def train(self, mode=True):
                super().train(mode)
                if mode:
                    for block in self.net.features:
                        if not any(p.requires_grad for p in block.parameters()):
                            block.eval()
                return self

            def forward(self, x):
                return self.net(x)

        model = Teacher(CFG.NUM_CLASSES).to(DEVICE)
        criterion = nn.CrossEntropyLoss(label_smoothing=CFG.LABEL_SMOOTHING)
        print(
            "Teacher parameters:",
            sum(p.numel() for p in model.parameters()),
            "trainable",
            sum(p.numel() for p in model.parameters() if p.requires_grad),
        )

        def mixup(x, y, alpha):
            if alpha <= 0:
                return x, y, y, 1.0
            lam = np.random.beta(alpha, alpha)
            perm = torch.randperm(x.size(0), device=x.device)
            return lam * x + (1 - lam) * x[perm], y, y[perm], float(lam)

        def infer(model, loader):
            model.eval()
            logits = []
            labels = []
            with torch.no_grad():
                for x, y in loader:
                    logits.append(model(x.to(DEVICE)).cpu().numpy())
                    labels.append(y.numpy())
            logits = np.concatenate(logits)
            labels = np.concatenate(labels)
            return logits, labels, multiclass_metrics(labels, logits)["macro_f1"]

        def train_phase(model, epochs, lr, best, phase):
            optimizer = optim.AdamW(
                [p for p in model.parameters() if p.requires_grad],
                lr=lr,
                weight_decay=CFG.WEIGHT_DECAY,
            )
            scheduler = optim.lr_scheduler.CosineAnnealingLR(
                optimizer, max(1, epochs), eta_min=lr / 100
            )
            wait = 0
            history = []
            progress = -1.0
            for epoch in range(epochs):
                model.train()
                total_loss = 0
                seen = 0
                for x, y in train_loader:
                    x, y = x.to(DEVICE), y.to(DEVICE)
                    x, ya, yb, lam = mixup(x, y, CFG.MIXUP_ALPHA)
                    optimizer.zero_grad()
                    out = model(x)
                    loss = lam * criterion(out, ya) + (1 - lam) * criterion(out, yb)
                    loss.backward()
                    torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
                    optimizer.step()
                    total_loss += loss.item() * len(y)
                    seen += len(y)
                scheduler.step()
                tr_logits, tr_y, _ = infer(model, train_eval_loader)
                val_logits, val_y, _ = infer(model, val_loader)
                tm = multiclass_metrics(tr_y, tr_logits)
                vm = multiclass_metrics(val_y, val_logits)
                row = dict(
                    phase=phase,
                    epoch=epoch + 1,
                    train_loss=total_loss / max(1, seen),
                    train_macro_f1=tm["macro_f1"],
                    val_macro_f1=vm["macro_f1"],
                    val_hard_ce=vm["hard_ce"],
                    val_recall=vm["recall_per_class"],
                    val_prediction_counts=vm["prediction_counts"],
                )
                history.append(row)
                print(row)
                if checkpoint_improved(
                    vm["macro_f1"], vm["hard_ce"], best["score"], best["ce"]
                ):
                    best.update(
                        score=vm["macro_f1"],
                        ce=vm["hard_ce"],
                        epoch=f"{phase}:{epoch + 1}",
                    )
                    torch.save(
                        model.state_dict(), OUTPUT_DIR / "best_teacher_weights.pth"
                    )
                if vm["macro_f1"] > progress + CFG.F1_DELTA:
                    progress = vm["macro_f1"]
                    wait = 0
                else:
                    wait += 1
                if epoch + 1 >= min(8, epochs) and wait >= CFG.PATIENCE:
                    break
            model.load_state_dict(
                torch.load(
                    OUTPUT_DIR / "best_teacher_weights.pth",
                    map_location=DEVICE,
                    weights_only=True,
                )
            )
            return history

        best = dict(score=-1.0, ce=float("inf"), epoch=None)
        history = train_phase(model, CFG.HEAD_EPOCHS, CFG.LR_HEAD, best, "frozen_head")
        model.unfreeze_last(4)
        history += train_phase(
            model, CFG.FINETUNE_EPOCHS, CFG.LR_FINETUNE, best, "fine_tune"
        )
        pd.DataFrame(history).to_csv(
            OUTPUT_DIR / "teacher_training_history.csv", index=False
        )
        TEMPERATURE = 1.0  # No claim that temperature scaling improves argmax/macro-F1.

        teacher_config = {
            "architecture": "MobileNetV3-Small",
            "classes": CFG.CLASSES,
            "sample_rate": CFG.SAMPLE_RATE,
            "duration_seconds": CFG.DURATION,
            "input": "224x224 mel+delta+delta2",
            "temperature": TEMPERATURE,
            "best_validation": best,
        }
        teacher_config["preprocessing"] = dict(
            n_fft=CFG.N_FFT,
            hop_length=CFG.HOP_LENGTH,
            n_mels=CFG.N_MELS,
            fmin=CFG.F_MIN,
            fmax=CFG.F_MAX,
            center=True,
            pad_mode="reflect",
            normalization="per-example global z-score",
            top_db=80,
            delta="torchaudio compute_deltas default",
            resize="bilinear align_corners=False",
        )
        checkpoint = {
            "model_state_dict": model.state_dict(),
            "config": teacher_config,
            "validation_temperature": TEMPERATURE,
        }
        torch.save(checkpoint, OUTPUT_DIR / "emotion_teacher.pth")
        model.eval()
        example = torch.zeros(1, 3, CFG.IMG_SIZE, CFG.IMG_SIZE, device=DEVICE)
        traced = torch.jit.trace(model, example)
        traced.save(str(OUTPUT_DIR / "emotion_teacher_torchscript.pt"))
        torch.onnx.export(
            model,
            example,
            OUTPUT_DIR / "emotion_teacher.onnx",
            input_names=["spectrogram"],
            output_names=["logits"],
            dynamic_axes={"spectrogram": {0: "batch"}, "logits": {0: "batch"}},
            opset_version=17,
            dynamo=False,
        )
        (OUTPUT_DIR / "teacher_config.json").write_text(
            json.dumps(teacher_config, indent=2), encoding="utf-8"
        )
        # The checkpoint and JSON share the exact same four-class preprocessing config.

    logger.info("7/10 Extract train/validation features")

    @lru_cache(maxsize=128)
    def cached_waveform(path):
        return decode_audio(path)

    def prepare_waveform(path, rng=None):
        y = cached_waveform(str(path))
        if len(y) > CFG.N_SAMPLES:
            start = (
                int(rng.integers(0, len(y) - CFG.N_SAMPLES + 1))
                if rng is not None
                else (len(y) - CFG.N_SAMPLES) // 2
            )
            y = y[start : start + CFG.N_SAMPLES]
        else:
            y = np.pad(y, (0, CFG.N_SAMPLES - len(y)))
        y = y.astype(np.float32, copy=True)
        if rng is not None:
            if rng.random() < 0.5:
                y *= rng.uniform(0.8, 1.2)
            if rng.random() < 0.5:
                rms = np.sqrt(np.mean(y * y) + 1e-12)
                snr = rng.uniform(20, 35)
                y += rng.normal(0, rms / (10 ** (snr / 20)), len(y)).astype(np.float32)
            y = np.clip(y, -1, 1)
        return y

    def raw_feature(y, kind):
        n_mels = CFG.MFCC_MELS if kind == "mfcc" else CFG.LOGMEL_BINS
        mel = librosa.feature.melspectrogram(
            y=y,
            sr=CFG.SAMPLE_RATE,
            n_fft=CFG.STUDENT_N_FFT,
            hop_length=CFG.STUDENT_HOP,
            win_length=CFG.STUDENT_N_FFT,
            window="hann",
            center=False,
            n_mels=n_mels,
            fmin=0.0,
            fmax=CFG.SAMPLE_RATE / 2,
            power=2.0,
            htk=False,
            norm="slaney",
        )
        db = librosa.power_to_db(mel, ref=1.0, amin=1e-10, top_db=80)
        if kind == "mfcc":
            x = librosa.feature.mfcc(
                S=db, n_mfcc=CFG.STUDENT_N_MFCC, dct_type=2, norm="ortho"
            )
            x = (x - x.mean(axis=1, keepdims=True)) / (
                x.std(axis=1, keepdims=True) + 1e-6
            )
        elif kind == "logmel":
            x = db
        else:
            raise ValueError(kind)
        assert x.shape == (
            CFG.STUDENT_N_MFCC if kind == "mfcc" else CFG.LOGMEL_BINS,
            CFG.STUDENT_FRAMES,
        ), x.shape
        assert np.isfinite(x).all()
        return x[..., None].astype(np.float32)

    def feature_array(df, kind):
        return np.stack(
            [raw_feature(prepare_waveform(p), kind) for p in tqdm(df.path, desc=kind)]
        )

    def normalize_feature(x, kind, stats):
        return (
            ((x - stats["mean"]) / stats["std"]).astype(np.float32)
            if kind == "logmel"
            else x.astype(np.float32)
        )

    def mask_feature(x, rng):
        x = x.copy()
        if rng.random() < 0.5:
            width = int(rng.integers(1, max(2, x.shape[0] // 8)))
            start = int(rng.integers(0, x.shape[0] - width + 1))
            x[start : start + width] = 0
        if rng.random() < 0.5:
            width = int(rng.integers(1, 21))
            start = int(rng.integers(0, x.shape[1] - width + 1))
            x[:, start : start + width] = 0
        return x

    class BalancedAudioSequence(keras.utils.Sequence):
        def __init__(self, df, kind, stats, teacher_targets=None):
            super().__init__()
            self.df = df.reset_index(drop=True)
            self.kind = kind
            self.stats = stats
            self.teacher_targets = teacher_targets
            self.epoch = 0
            assert CFG.BATCH_SIZE % CFG.NUM_CLASSES == 0
            self.per_class = CFG.BATCH_SIZE // CFG.NUM_CLASSES
            self.groups = {
                k: [
                    g.index.to_numpy()
                    for _, g in self.df[self.df.label.eq(k)].groupby(
                        "source_group", sort=True
                    )
                ]
                for k in LABELS
            }
            assert all(self.groups.values())

        def __len__(self):
            return int(np.ceil(len(self.df) / CFG.BATCH_SIZE))

        def on_epoch_end(self):
            self.epoch += 1

        def __getitem__(self, batch_index):
            rng = np.random.default_rng(SEED + 100003 * self.epoch + int(batch_index))
            indices = []
            for label in LABELS:
                groups = self.groups[label]
                for _ in range(self.per_class):
                    indices.append(
                        int(rng.choice(groups[int(rng.integers(len(groups)))]))
                    )
            rng.shuffle(indices)
            X = [
                mask_feature(
                    normalize_feature(
                        raw_feature(
                            prepare_waveform(self.df.iloc[i].path, rng), self.kind
                        ),
                        self.kind,
                        self.stats,
                    ),
                    rng,
                )
                for i in indices
            ]
            y = self.df.iloc[indices].label.to_numpy(dtype=np.int32)
            if self.teacher_targets is not None:
                y = np.concatenate(
                    [
                        np.eye(CFG.NUM_CLASSES, dtype=np.float32)[y],
                        self.teacher_targets[indices],
                    ],
                    axis=1,
                )
            return np.stack(X), y

    feature_sets = {}
    for kind in CFG.FEATURES:
        train_raw = feature_array(train_df, kind)
        val_raw = feature_array(val_df, kind)
        stats = dict(
            mean=float(train_raw.mean()) if kind == "logmel" else 0.0,
            std=max(float(train_raw.std()), 1e-6) if kind == "logmel" else 1.0,
        )
        feature_sets[kind] = dict(
            train=normalize_feature(train_raw, kind, stats),
            val=normalize_feature(val_raw, kind, stats),
            stats=stats,
        )
    cached_waveform.cache_clear()

    logger.info("8/10 Train and select students")

    def build_student(input_shape, name):
        inp = keras.Input(input_shape, name="audio_features")
        x = layers.Conv2D(16, 3, strides=(2, 2), padding="same", use_bias=False)(inp)
        x = layers.BatchNormalization()(x)
        x = layers.ReLU()(x)
        for filters, stride in [(24, (2, 2)), (32, (1, 2)), (48, (1, 2))]:
            x = layers.DepthwiseConv2D(
                3, strides=stride, padding="same", use_bias=False
            )(x)
            x = layers.BatchNormalization()(x)
            x = layers.ReLU()(x)
            x = layers.Conv2D(filters, 1, use_bias=False)(x)
            x = layers.BatchNormalization()(x)
            x = layers.ReLU()(x)
        x = layers.GlobalAveragePooling2D()(x)
        x = layers.Dropout(0.30)(x)
        return keras.Model(
            inp, layers.Dense(CFG.NUM_CLASSES, name="logits")(x), name=name
        )

    def distillation_loss(target, logits):
        hard, teacher_soft = target[:, : CFG.NUM_CLASSES], target[:, CFG.NUM_CLASSES :]
        ce = keras.losses.categorical_crossentropy(hard, logits, from_logits=True)
        log_student = tf.nn.log_softmax(logits / CFG.KD_TEMPERATURE, axis=1)
        kl = tf.reduce_sum(
            teacher_soft
            * (tf.math.log(tf.clip_by_value(teacher_soft, 1e-7, 1)) - log_student),
            axis=1,
        )
        return CFG.KD_ALPHA * ce + (1 - CFG.KD_ALPHA) * CFG.KD_TEMPERATURE**2 * kl

    class DiagnosticCheckpoint(keras.callbacks.Callback):
        def __init__(self, name, X_train, X_val):
            super().__init__()
            self.name = name
            self.X_train = X_train
            self.X_val = X_val
            self.path = OUTPUT_DIR / (name + ".keras")
            self.rows = []
            self.best_macro = -1.0
            self.best_ce = float("inf")
            self.best_epoch = 0
            self.wait = 0
            self.progress_macro = -1.0
            self.progress_ce = float("inf")

        def on_epoch_begin(self, epoch, logs=None):
            self.epoch_started = time.perf_counter()

        def on_epoch_end(self, epoch, logs=None):
            if logs is None:
                logs = {}
            tm = multiclass_metrics(
                y_train, self.model.predict(self.X_train, verbose=0)
            )
            vm = multiclass_metrics(y_val, self.model.predict(self.X_val, verbose=0))
            logs["val_macro_f1"] = vm["macro_f1"]
            logs["val_hard_ce"] = vm["hard_ce"]
            row = dict(
                epoch=epoch + 1,
                objective_loss=float(logs.get("loss", 0)),
                train_macro_f1=tm["macro_f1"],
                train_hard_ce=tm["hard_ce"],
                val_macro_f1=vm["macro_f1"],
                val_hard_ce=vm["hard_ce"],
                learning_rate=float(
                    tf.keras.backend.get_value(self.model.optimizer.learning_rate)
                ),
            )
            for prefix, m in [("train", tm), ("val", vm)]:
                for label in CFG.CLASSES:
                    row[f"{prefix}_recall_{label}"] = m["recall_per_class"][label]
                    row[f"{prefix}_predicted_{label}"] = m["prediction_counts"][label]
            row["epoch_seconds"] = round(time.perf_counter() - self.epoch_started, 3)
            self.rows.append(row)
            logger.info(
                f"{self.name} epoch={epoch + 1}/{CFG.STUDENT_EPOCHS}: train F1={tm['macro_f1']:.4f}, val F1={vm['macro_f1']:.4f}, val CE={vm['hard_ce']:.4f}, predictions={vm['prediction_counts']}"
            )
            if checkpoint_improved(
                vm["macro_f1"], vm["hard_ce"], self.best_macro, self.best_ce
            ):
                self.best_macro, self.best_ce, self.best_epoch = (
                    vm["macro_f1"],
                    vm["hard_ce"],
                    epoch + 1,
                )
                self.model.save(self.path)
                logger.info(
                    "Checkpoint updated: %s epoch=%d val_macro_F1=%.4f val_CE=%.4f",
                    self.name,
                    self.best_epoch,
                    self.best_macro,
                    self.best_ce,
                )
            progress = vm["macro_f1"] > self.progress_macro + CFG.F1_DELTA
            progress |= (
                abs(vm["macro_f1"] - self.progress_macro) <= CFG.F1_DELTA
                and vm["predicted_classes"] > 1
                and vm["hard_ce"] < self.progress_ce - CFG.CE_DELTA
            )
            if progress:
                self.progress_macro, self.progress_ce = vm["macro_f1"], vm["hard_ce"]
                self.wait = 0
            else:
                self.wait += 1
            pd.DataFrame(self.rows).to_csv(
                OUTPUT_DIR / (self.name + "_history.csv"), index=False
            )
            if epoch + 1 >= CFG.MIN_EPOCHS and self.wait >= CFG.STUDENT_PATIENCE:
                print("Early stop after warm-up; restore the selected checkpoint.")
                self.model.stop_training = True

    teacher_soft_train = None
    if RUN_DISTILLATION:
        train_logits, train_y, _ = infer(model, train_eval_loader)
        assert np.array_equal(train_y, y_train)
        teacher_soft_train = softmax(train_logits / CFG.KD_TEMPERATURE, axis=1).astype(
            np.float32
        )

    candidate_results = []
    for kind in CFG.FEATURES:
        fs = feature_sets[kind]
        for use_kd in [False, True] if RUN_DISTILLATION else [False]:
            name = f"student_{kind}_{'kd' if use_kd else 'hard'}"
            keras.utils.set_random_seed(SEED)
            net = build_student(fs["train"].shape[1:], name)
            loss = (
                distillation_loss
                if use_kd
                else keras.losses.SparseCategoricalCrossentropy(from_logits=True)
            )
            logger.info(
                "Starting %s: input=%s parameters=%d",
                name,
                fs["train"].shape[1:],
                net.count_params(),
            )
            net.summary()
            net.compile(
                optimizer=keras.optimizers.AdamW(
                    learning_rate=CFG.LR, weight_decay=CFG.WEIGHT_DECAY, clipnorm=1.0
                ),
                loss=loss,
            )
            sequence = BalancedAudioSequence(
                train_df, kind, fs["stats"], teacher_soft_train if use_kd else None
            )
            diagnostic = DiagnosticCheckpoint(name, fs["train"], fs["val"])
            callbacks = [
                diagnostic,
                keras.callbacks.ReduceLROnPlateau(
                    monitor="val_hard_ce",
                    mode="min",
                    patience=5,
                    factor=0.5,
                    min_lr=1e-6,
                ),
                keras.callbacks.TerminateOnNaN(),
            ]
            if args.tensorboard:
                callbacks.append(
                    keras.callbacks.TensorBoard(
                        log_dir=str(OUTPUT_DIR / "tensorboard" / name)
                    )
                )
            net.fit(sequence, epochs=CFG.STUDENT_EPOCHS, callbacks=callbacks, verbose=2)
            net = keras.models.load_model(diagnostic.path, compile=False)
            vm = multiclass_metrics(y_val, net.predict(fs["val"], verbose=0))
            reasons = quality_reasons(vm, majority_val["macro_f1"])
            candidate_results.append(
                dict(
                    name=name,
                    feature=kind,
                    distillation=use_kd,
                    path=str(diagnostic.path),
                    best_epoch=diagnostic.best_epoch,
                    params=int(net.count_params()),
                    validation=vm,
                    validation_accepted=not reasons,
                    acceptance_reasons=reasons,
                )
            )
            write_json("candidate_results.json", candidate_results)
            plot_training_history(OUTPUT_DIR, name, CFG.CLASSES)
            logger.info(
                "Candidate done: %s params=%d best_epoch=%d validation_F1=%.4f accepted=%s",
                name,
                net.count_params(),
                diagnostic.best_epoch,
                vm["macro_f1"],
                not reasons,
            )
            del net

    eligible = [
        r for r in candidate_results if r["validation_accepted"]
    ] or candidate_results
    selected = max(
        eligible,
        key=lambda r: (r["validation"]["macro_f1"], -r["validation"]["hard_ce"]),
    )
    student = keras.models.load_model(selected["path"], compile=False)
    student.save(OUTPUT_DIR / "emotion_student.keras")
    selected_feature = selected["feature"]
    selected_stats = feature_sets[selected_feature]["stats"]
    X_train_s = feature_sets[selected_feature]["train"]
    X_val_s = feature_sets[selected_feature]["val"]
    print("Selected using VALIDATION ONLY:", selected)

    logger.info("9/10 Export and validate float32/int8")

    def stratified_calibration_indices(y, per_class=64):
        rng = np.random.default_rng(SEED)
        idx = np.concatenate(
            [
                rng.choice(
                    np.flatnonzero(y == k),
                    min(per_class, int(np.sum(y == k))),
                    replace=False,
                )
                for k in LABELS
            ]
        )
        rng.shuffle(idx)
        return idx

    calibration_idx = stratified_calibration_indices(y_train)
    assert set(y_train[calibration_idx]) == set(LABELS)

    def representative_student():
        for i in calibration_idx:
            yield [X_train_s[i : i + 1].astype(np.float32)]

    converter = tf.lite.TFLiteConverter.from_keras_model(student)
    tflite_float = converter.convert()
    (OUTPUT_DIR / "emotion_student_float32.tflite").write_bytes(tflite_float)
    converter = tf.lite.TFLiteConverter.from_keras_model(student)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    converter.representative_dataset = representative_student
    converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
    converter.inference_input_type = tf.int8
    converter.inference_output_type = tf.int8
    student_tflite = converter.convert()
    (OUTPUT_DIR / "emotion_student_int8.tflite").write_bytes(student_tflite)

    def tflite_predict(content, X):
        it = tf.lite.Interpreter(model_content=content)
        it.allocate_tensors()
        inp, out = it.get_input_details()[0], it.get_output_details()[0]
        result = []
        for x in X:
            xx = x[None].astype(np.float32)
            if inp["dtype"] == np.int8:
                scale, zero = inp["quantization"]
                assert scale > 0
                xx = np.clip(np.rint(xx / scale) + zero, -128, 127).astype(np.int8)
            it.set_tensor(inp["index"], xx)
            it.invoke()
            values = it.get_tensor(out["index"])[0].astype(np.float32)
            if out["dtype"] == np.int8:
                scale, zero = out["quantization"]
                assert scale > 0
                values = (values - zero) * scale
            result.append(values)
        return np.stack(result), it

    keras_val_logits = student.predict(X_val_s, verbose=0)
    float_val_logits, _ = tflite_predict(tflite_float, X_val_s)
    int8_val_logits, student_interpreter = tflite_predict(student_tflite, X_val_s)
    float_val_metrics = multiclass_metrics(y_val, float_val_logits)
    int8_val_metrics = multiclass_metrics(y_val, int8_val_logits)
    release_reasons = list(selected["acceptance_reasons"])
    release_reasons += [
        "int8: " + r
        for r in quality_reasons(int8_val_metrics, majority_val["macro_f1"])
    ]
    if QUICK_MODE:
        release_reasons.append("QUICK_MODE smoke run")
    if len(student_tflite) > CFG.MAX_STUDENT_INT8_BYTES:
        release_reasons.append("Model exceeds flash budget")
    if (
        float_val_metrics["macro_f1"] - int8_val_metrics["macro_f1"]
        > CFG.MAX_QUANT_F1_DROP
    ):
        release_reasons.append("Quantization validation F1 drop exceeds tolerance")
    if not np.allclose(keras_val_logits, float_val_logits, atol=1e-3, rtol=1e-3):
        release_reasons.append("Keras/float-TFLite logits differ beyond tolerance")
    deployment_ready = not release_reasons
    write_json(
        "deployment_status.json",
        dict(
            validation_accepted=deployment_ready,
            reasons=release_reasons,
            hardware_validated=False,
            firmware_update_required=True,
            validation_float32=float_val_metrics,
            validation_int8=int8_val_metrics,
        ),
    )
    if deployment_ready:
        values = [f"0x{b:02x}" for b in student_tflite]
        lines = [
            "// SmartCry v3 FOUR classes; update enum and frontend with config.",
            "#pragma once",
            "#include <stdint.h>",
            f"const unsigned int emotion_student_model_len = {len(student_tflite)};",
            "alignas(16) const unsigned char emotion_student_model[] = {",
        ]
        lines += [
            "  " + ", ".join(values[i : i + 12]) + ","
            for i in range(0, len(values), 12)
        ]
        lines += ["};"]
        (OUTPUT_DIR / "emotion_student_data.h").write_text(
            "\n".join(lines) + "\n", encoding="utf-8"
        )

    inp, out = (
        student_interpreter.get_input_details()[0],
        student_interpreter.get_output_details()[0],
    )
    student_config = dict(
        schema_version=3,
        architecture="DS-CNN",
        classes=CFG.CLASSES,
        class_to_index={name: i for i, name in enumerate(CFG.CLASSES)},
        feature=selected_feature,
        sample_rate=CFG.SAMPLE_RATE,
        mono=True,
        duration_seconds=CFG.DURATION,
        n_samples=CFG.N_SAMPLES,
        crop="center for evaluation; random for train",
        short_audio_padding="right zero",
        pcm_scale=32768.0,
        n_fft=CFG.STUDENT_N_FFT,
        win_length=CFG.STUDENT_N_FFT,
        hop_length=CFG.STUDENT_HOP,
        window="periodic Hann",
        center=False,
        n_mels=CFG.MFCC_MELS if selected_feature == "mfcc" else CFG.LOGMEL_BINS,
        fmin=0.0,
        fmax=CFG.SAMPLE_RATE / 2,
        mel_scale="slaney",
        mel_norm="slaney",
        power=2.0,
        db_ref=1.0,
        db_amin=1e-10,
        db_top=80.0,
        n_mfcc=CFG.STUDENT_N_MFCC if selected_feature == "mfcc" else None,
        dct_type=2 if selected_feature == "mfcc" else None,
        dct_norm="ortho" if selected_feature == "mfcc" else None,
        normalization_epsilon=1e-6,
        normalization="per-coefficient per-example z-score"
        if selected_feature == "mfcc"
        else "scalar train mean/std",
        train_statistics=selected_stats,
        input_layout="batch,coefficient_or_mel,frame,channel",
        input_shape=list(X_train_s.shape[1:]),
        output="logits; dequantize then softmax/argmax",
        input_quantization=list(inp["quantization"]),
        output_quantization=list(out["quantization"]),
        int8_bytes=len(student_tflite),
        selected_candidate=selected["name"],
        split_sha256=split_fingerprint,
    )
    write_json("student_preprocessing_config.json", student_config)
    write_json("class_mapping.json", student_config["class_to_index"])
    # Golden PCM/features: use these together to verify the C++ frontend before live audio.
    golden = prepare_waveform(val_df.iloc[0].path)
    pcm16 = np.clip(np.rint(golden * 32768.0), -32768, 32767).astype("<i2")
    (OUTPUT_DIR / "frontend_reference.pcm").write_bytes(pcm16.tobytes())
    np.save(
        OUTPUT_DIR / "frontend_reference_features.npy",
        normalize_feature(
            raw_feature(pcm16.astype(np.float32) / 32768.0, selected_feature),
            selected_feature,
            selected_stats,
        ),
    )
    print(
        "Validation accepted:",
        deployment_ready,
        "\nReasons:",
        release_reasons,
        "\nint8 bytes:",
        len(student_tflite),
    )

    logger.info("10/10 Final test evaluation")

    def group_bootstrap(y, logits, groups, draws):
        rng = np.random.default_rng(SEED)
        unique = np.unique(groups)
        samples = []
        for _ in range(draws):
            chosen = rng.choice(unique, len(unique), replace=True)
            idx = np.concatenate([np.flatnonzero(groups == g) for g in chosen])
            if len(np.unique(y[idx])) != CFG.NUM_CLASSES:
                continue
            m = multiclass_metrics(y[idx], logits[idx])
            samples.append([m["macro_f1"], m["balanced_accuracy"], m["accuracy"]])
        result = dict(
            requested_draws=draws,
            valid_draws=len(samples),
            conditioning="all four labels present",
        )
        if samples:
            result["intervals_95"] = {
                name: np.percentile(np.asarray(samples)[:, i], [2.5, 97.5]).tolist()
                for i, name in enumerate(["macro_f1", "balanced_accuracy", "accuracy"])
            }
        return result

    X_test_s = normalize_feature(
        feature_array(test_df, selected_feature), selected_feature, selected_stats
    )
    y_test = test_df.label.to_numpy(dtype=np.int32)
    keras_test_logits = student.predict(X_test_s, verbose=0)
    float_test_logits, _ = tflite_predict(tflite_float, X_test_s)
    int8_test_logits, _ = tflite_predict(student_tflite, X_test_s)
    formats = dict(
        student_keras=keras_test_logits,
        student_tflite_float32=float_test_logits,
        student_int8=int8_test_logits,
    )
    if RUN_TEACHER:
        teacher_test_logits, teacher_test_y, _ = infer(model, test_loader)
        assert np.array_equal(teacher_test_y, y_test)
        formats["teacher_mobile"] = teacher_test_logits
    test_results = {
        "majority_only": multiclass_metrics(
            y_test, np.tile(np.eye(CFG.NUM_CLASSES)[majority_label], (len(y_test), 1))
        )
    }
    for name, logits in formats.items():
        m = multiclass_metrics(y_test, logits)
        m["classification_report"] = classification_report(
            y_test,
            logits.argmax(1),
            labels=LABELS,
            target_names=CFG.CLASSES,
            output_dict=True,
            zero_division=0,
        )
        m["group_bootstrap"] = group_bootstrap(
            y_test, logits, test_df.source_group.to_numpy(), CFG.BOOTSTRAP_DRAWS
        )
        test_results[name] = m
        print(
            "\n",
            name,
            "\n",
            classification_report(
                y_test,
                logits.argmax(1),
                labels=LABELS,
                target_names=CFG.CLASSES,
                zero_division=0,
            ),
        )
    write_json(
        "metrics.json",
        dict(
            schema_version=3,
            created_utc=datetime.now(timezone.utc).isoformat(),
            classes=CFG.CLASSES,
            selected=selected,
            validation_candidates=candidate_results,
            validation_only_acceptance=deployment_ready,
            test_usage="final reporting only",
            data=dict(
                raw=len(manifest),
                clean=len(clean),
                split_counts=clean.split.value_counts().to_dict(),
                split_sha256=split_fingerprint,
            ),
            test=test_results,
        ),
    )

    fig, axes = plt.subplots(1, 2, figsize=(13, 5))
    sns.heatmap(
        np.asarray(test_results["student_int8"]["confusion_matrix"]),
        annot=True,
        fmt="d",
        cmap="Blues",
        xticklabels=CFG.CLASSES,
        yticklabels=CFG.CLASSES,
        ax=axes[0],
    )
    axes[0].set_title("Selected int8 — test")
    axes[0].set_xlabel("Predicted")
    axes[0].set_ylabel("Actual")
    axes[0].tick_params(axis="x", rotation=30)
    for candidate in candidate_results:
        h = pd.read_csv(OUTPUT_DIR / (candidate["name"] + "_history.csv"))
        axes[1].plot(h.epoch, h.val_macro_f1, label=candidate["name"])
    axes[1].axhline(
        majority_val["macro_f1"],
        linestyle="--",
        color="gray",
        label="majority baseline",
    )
    axes[1].set_title("Validation histories")
    axes[1].set_xlabel("Epoch")
    axes[1].set_ylabel("Macro-F1")
    axes[1].legend()
    axes[1].grid(alpha=0.3)
    plt.tight_layout()
    plt.savefig(OUTPUT_DIR / "model_comparison.png", dpi=160)
    plt.close(fig)

    logger.info("Save evaluation plots, CSV predictions and human-readable report")
    save_evaluation_artifacts(
        OUTPUT_DIR,
        CFG.CLASSES,
        test_df,
        y_test,
        formats,
        test_results,
        candidate_results,
        selected,
        release_reasons,
        QUICK_MODE,
    )
    loaded = keras.models.load_model(
        OUTPUT_DIR / "emotion_student.keras", compile=False
    )
    assert loaded.predict(X_val_s[:1], verbose=0).shape == (1, CFG.NUM_CLASSES)
    for filename in ("emotion_student_float32.tflite", "emotion_student_int8.tflite"):
        logits, _ = tflite_predict((OUTPUT_DIR / filename).read_bytes(), X_val_s[:1])
        assert logits.shape == (1, CFG.NUM_CLASSES) and np.isfinite(logits).all()
    if RUN_TEACHER:
        import onnx

        onnx.checker.check_model(onnx.load(OUTPUT_DIR / "emotion_teacher.onnx"))
        restored = torch.jit.load(
            str(OUTPUT_DIR / "emotion_teacher_torchscript.pt"), map_location=DEVICE
        )
        with torch.no_grad():
            assert restored(example).shape == (1, CFG.NUM_CLASSES)
    required = [
        "emotion_student.keras",
        "emotion_student_float32.tflite",
        "emotion_student_int8.tflite",
        "class_mapping.json",
        "student_preprocessing_config.json",
        "metrics.json",
        "candidate_results.json",
        "deployment_status.json",
        "run_config.json",
        "data_manifest.csv",
        "clean_split_manifest.csv",
        "split_identity.json",
        "class_audit.csv",
        "frontend_reference.pcm",
        "frontend_reference_features.npy",
        "model_comparison.png",
    ]
    if deployment_ready:
        required.append("emotion_student_data.h")
    if RUN_TEACHER:
        required += [
            "emotion_teacher.pth",
            "emotion_teacher_torchscript.pt",
            "emotion_teacher.onnx",
            "teacher_config.json",
        ]
    assert all((OUTPUT_DIR / name).is_file() for name in required)

    logger.info(
        "Validation accepted=%s; hardware_validated=False; firmware mapping update required.",
        deployment_ready,
    )
    if not deployment_ready:
        logger.warning(
            "Diagnostic export only; no C header. Reasons: %s",
            "; ".join(release_reasons),
        )
    return dict(
        mode="training",
        classes=CFG.CLASSES,
        data_files=len(clean),
        output_dir=str(OUTPUT_DIR),
        selected_candidate=selected["name"],
        selected_feature=selected_feature,
        best_epoch=selected["best_epoch"],
        params=selected["params"],
        validation_macro_f1=selected["validation"]["macro_f1"],
        test_int8_macro_f1=test_results["student_int8"]["macro_f1"],
        validation_accepted=deployment_ready,
        quick_mode=QUICK_MODE,
    )


if __name__ == "__main__":
    raise SystemExit(main())
