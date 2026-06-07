"""
╔══════════════════════════════════════════════════════════════════╗
║  SmartCry — Baby Cry Classification with PyTorch                ║
║  Pipeline: Audio → Mel Spectrogram → MobileNetV2 → Softmax     ║
║                                                                  ║
║  Anti-overfitting strategies (v2 — updated):                     ║
║    1. Class merging: scared + lonely → other (7 classes)         ║
║    2. WeightedRandomSampler (giữ nguyên data, không undersample) ║
║    3. Audio augmentation: time shift, noise, volume, polarity,   ║
║       TIME STRETCH (new)                                         ║
║    4. SpecAugment (frequency & time masking)                     ║
║    5. MixUp augmentation (new) — cực hiệu quả cho small dataset ║
║    6. Focal Loss (γ=2) + Label Smoothing (0.1)                   ║
║    7. Two-phase: frozen backbone → fine-tune last 3 blocks       ║
║    8. Cosine Annealing LR scheduler                              ║
║    9. Early Stopping monitors MACRO F1 (patience=7)              ║
║   10. Dropout 0.5 + Weight Decay 1e-4 + Gradient Clipping       ║
║   11. A/B channel mode: delta vs repeat (configurable)           ║
╚══════════════════════════════════════════════════════════════════╝

Usage:
    python train.py                     # Train with default config
    python train.py --predict file.wav  # Predict a single file
    python train.py --channel repeat    # Train with mel×3 mode
"""

import os
import sys
import json
import random
import logging
import argparse
from pathlib import Path
from datetime import datetime
from collections import Counter

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
import torch.optim as optim
from torch.utils.data import Dataset, DataLoader, WeightedRandomSampler

import torchaudio
import torchaudio.transforms as AT
import torchaudio.functional as AF

from torchvision import models

import librosa
from sklearn.model_selection import train_test_split
from sklearn.metrics import (
    classification_report,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
)

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import seaborn as sns

from tqdm import tqdm
import warnings

warnings.filterwarnings("ignore")


# ╔══════════════════════════════════════════════════════════════╗
# ║  1. CONFIGURATION                                           ║
# ╚══════════════════════════════════════════════════════════════╝


class Config:
    """Tập trung toàn bộ hyperparameters và paths."""

    # ── Paths ──
    BASE_DIR = Path(__file__).resolve().parent
    DATASET_DIR = BASE_DIR / "dataset"
    SAVE_DIR = BASE_DIR / "checkpoints"
    LOG_DIR = BASE_DIR / "logs"

    # ── Audio ──
    SAMPLE_RATE = 16000
    DURATION = 5  # seconds
    N_SAMPLES = SAMPLE_RATE * DURATION  # 80,000

    # ── Mel Spectrogram ──
    N_MELS = 128
    N_FFT = 2048
    HOP_LENGTH = 512
    F_MIN = 20
    F_MAX = 8000

    # ── Model ──
    IMG_SIZE = 224
    DROPOUT = 0.5
    NUM_CLASSES = 7

    # ── Channel Mode ──
    # 'delta'  → 3-ch: mel + delta + delta² (richer info, different distribution)
    # 'repeat' → 3-ch: mel × 3 (same distribution as ImageNet RGB)
    # → A/B test cả 2, so sánh Macro F1
    CHANNEL_MODE = "delta"  # "delta" or "repeat"

    # ── Phase 1: Frozen backbone ──
    BATCH_SIZE = 32
    EPOCHS_FROZEN = 30
    LR_FROZEN = 1e-3

    # ── Phase 2: Fine-tune ──
    EPOCHS_FINETUNE = 20
    LR_FINETUNE = 1e-4
    UNFREEZE_LAYERS = 3

    # ── Regularization ──
    WEIGHT_DECAY = 1e-4
    LABEL_SMOOTHING = 0.1
    FOCAL_GAMMA = 2.0
    PATIENCE = 7  # compromise: 5 quá aggressive, 10 quá chậm
    GRAD_CLIP = 1.0

    # ── MixUp ──
    MIXUP_ALPHA = 0.2  # Beta distribution param, 0 = disabled

    # ── Data Balancing ──
    # KHÔNG undersample — giữ nguyên toàn bộ data + WeightedRandomSampler
    # 7 classes: other/ chứa subfolder lonely/ + scared/
    CLASSES = sorted(
        ["belly_pain", "burping", "cold_hot", "discomfort", "hungry", "other", "tired"]
    )

    # ── Augmentation params ──
    AUG_TIME_SHIFT_RATIO = 0.1  # ±10% of duration
    AUG_NOISE_MIN = 0.001
    AUG_NOISE_MAX = 0.015
    AUG_VOLUME_MIN = 0.7
    AUG_VOLUME_MAX = 1.3
    AUG_FREQ_MASK_PARAM = 15  # max frequency bands to mask
    AUG_TIME_MASK_PARAM = 25  # max time steps to mask
    AUG_TIME_STRETCH_MIN = 0.9  # slow down
    AUG_TIME_STRETCH_MAX = 1.1  # speed up

    # ── Misc ──
    SEED = 42
    NUM_WORKERS = 0 if os.name == "nt" else 4
    AUDIO_EXTENSIONS = {".wav", ".mp3", ".ogg", ".m4a", ".3gp", ".flac"}


# ╔══════════════════════════════════════════════════════════════╗
# ║  2. UTILITIES                                               ║
# ╚══════════════════════════════════════════════════════════════╝


def set_seed(seed: int):
    """Đặt random seed cho reproducibility."""
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    if torch.cuda.is_available():
        torch.cuda.manual_seed_all(seed)
    torch.backends.cudnn.deterministic = True
    torch.backends.cudnn.benchmark = False


def get_device() -> torch.device:
    """Chọn GPU nếu có."""
    if torch.cuda.is_available():
        device = torch.device("cuda")
        gpu_name = torch.cuda.get_device_name(0)
        gpu_mem = torch.cuda.get_device_properties(0).total_memory / (1024**3)
        print(f"🚀 GPU: {gpu_name} ({gpu_mem:.1f} GB)")
    else:
        device = torch.device("cpu")
        print("⚠️  CPU mode — training will be slow!")
    return device


def setup_logging(config: Config) -> logging.Logger:
    """Setup logging."""
    config.LOG_DIR.mkdir(parents=True, exist_ok=True)
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    log_file = config.LOG_DIR / f"train_{timestamp}.log"

    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
        handlers=[logging.FileHandler(log_file), logging.StreamHandler()],
    )
    logger = logging.getLogger("smartcry")
    logger.info(f"Log file: {log_file}")
    return logger


def print_distribution(labels: list, classes: list, title: str = "Distribution"):
    """In phân bố class."""
    counter = Counter(labels)
    total = len(labels)
    print(f"\n📊 {title} (Total: {total})")
    print("─" * 50)
    for idx, name in enumerate(classes):
        count = counter.get(idx, 0)
        pct = 100.0 * count / total if total > 0 else 0
        bar = "█" * int(pct / 2)
        print(f"  {name:>12s}: {count:4d} ({pct:5.1f}%) {bar}")
    print()


# ╔══════════════════════════════════════════════════════════════╗
# ║  3. DATA PREPARATION                                        ║
# ╚══════════════════════════════════════════════════════════════╝


def load_file_paths(config: Config):
    """
    Quét thư mục dataset, thu thập đường dẫn file audio và label.
    Đọc trực tiếp tên folder = tên class.
    Scan RECURSIVE để tìm files trong subfolder (vd: other/lonely/, other/scared/).
    KHÔNG undersample — giữ nguyên toàn bộ data.
    """
    file_paths = []
    labels = []
    skipped = 0

    label_to_idx = {name: idx for idx, name in enumerate(config.CLASSES)}

    for class_name in sorted(os.listdir(config.DATASET_DIR)):
        class_dir = config.DATASET_DIR / class_name
        if not class_dir.is_dir():
            continue

        if class_name not in label_to_idx:
            print(f"  ⚠️ Unknown class '{class_name}' → skipped")
            continue

        label_idx = label_to_idx[class_name]

        # Scan RECURSIVE — tìm files trong cả subfolder
        # Vd: other/lonely/*.wav, other/scared/*.wav đều → label 'other'
        for filepath in class_dir.rglob("*"):
            if not filepath.is_file():
                continue
            ext = filepath.suffix.lower()
            if ext in config.AUDIO_EXTENSIONS:
                file_paths.append(str(filepath))
                labels.append(label_idx)
            else:
                skipped += 1

    if skipped > 0:
        print(f"  ⚠️ Skipped {skipped} files with unsupported extensions")

    print(f"  ✅ Loaded {len(file_paths)} audio files across {len(set(labels))} classes")
    return file_paths, labels


def prepare_splits(file_paths: list, labels: list, config: Config):
    """
    Chia dữ liệu thành train/val/test (70/15/15) với stratification.
    """
    # Split 1: train+val (85%) / test (15%)
    train_val_paths, test_paths, train_val_labels, test_labels = train_test_split(
        file_paths,
        labels,
        test_size=0.15,
        stratify=labels,
        random_state=config.SEED,
    )

    # Split 2: train (70%) / val (15%) — 0.176 × 0.85 ≈ 0.15
    train_paths, val_paths, train_labels, val_labels = train_test_split(
        train_val_paths,
        train_val_labels,
        test_size=0.176,
        stratify=train_val_labels,
        random_state=config.SEED,
    )

    return (
        (train_paths, train_labels),
        (val_paths, val_labels),
        (test_paths, test_labels),
    )


# ╔══════════════════════════════════════════════════════════════╗
# ║  4. DATASET CLASS                                           ║
# ╚══════════════════════════════════════════════════════════════╝


class BabyCryDataset(Dataset):
    """
    PyTorch Dataset cho bài toán phân loại tiếng khóc trẻ em.

    Pipeline xử lý mỗi sample:
        1. Load audio (đa format) → mono waveform @ 16kHz
        2. [Train] Audio augmentation: time stretch, time shift, noise,
           volume, polarity
        3. Pad/trim → đúng 5 giây (80,000 samples)
           (pad/trim SAU augment vì time_stretch thay đổi độ dài)
        4. Mel Spectrogram (128 mel bins)
        5. Convert sang dB scale
        6. Per-sample normalization (zero mean, unit std)
        7. [Train] SpecAugment: frequency & time masking
        8. Tạo 3-channel:
           - mode 'delta': [mel, delta, delta²]
           - mode 'repeat': [mel, mel, mel]
        9. Resize → 224×224 cho MobileNetV2
    """

    def __init__(
        self,
        file_paths: list,
        labels: list,
        config: Config,
        augment: bool = False,
    ):
        self.file_paths = file_paths
        self.labels = labels
        self.config = config
        self.augment = augment

        # Mel Spectrogram transform
        self.mel_transform = AT.MelSpectrogram(
            sample_rate=config.SAMPLE_RATE,
            n_fft=config.N_FFT,
            hop_length=config.HOP_LENGTH,
            n_mels=config.N_MELS,
            f_min=config.F_MIN,
            f_max=config.F_MAX,
            power=2.0,
        )
        self.amp_to_db = AT.AmplitudeToDB(stype="power", top_db=80)

        # SpecAugment
        self.freq_masking = AT.FrequencyMasking(freq_mask_param=config.AUG_FREQ_MASK_PARAM)
        self.time_masking = AT.TimeMasking(time_mask_param=config.AUG_TIME_MASK_PARAM)

    def __len__(self):
        return len(self.file_paths)

    # ── Audio Loading ──

    def _load_audio(self, path: str) -> torch.Tensor:
        """
        Load audio từ bất kỳ format nào.
        Fallback: torchaudio → librosa → silence.
        Returns: waveform shape (1, num_samples)
        """
        try:
            waveform, sr = torchaudio.load(path)
        except Exception:
            try:
                y, sr = librosa.load(path, sr=self.config.SAMPLE_RATE, mono=True)
                return torch.FloatTensor(y).unsqueeze(0)
            except Exception as e:
                print(f"  ⚠️ Cannot load {Path(path).name}: {e}")
                return torch.zeros(1, self.config.N_SAMPLES)

        # Convert to mono
        if waveform.shape[0] > 1:
            waveform = waveform.mean(dim=0, keepdim=True)

        # Resample nếu sample rate khác 16kHz
        if sr != self.config.SAMPLE_RATE:
            resampler = AT.Resample(orig_freq=sr, new_freq=self.config.SAMPLE_RATE)
            waveform = resampler(waveform)

        return waveform

    # ── Pad / Trim ──

    def _pad_or_trim(self, waveform: torch.Tensor) -> torch.Tensor:
        """
        Chuẩn hóa chiều dài audio về đúng N_SAMPLES (5s).
        Gọi SAU augment vì time_stretch thay đổi độ dài.
        """
        n = self.config.N_SAMPLES
        length = waveform.shape[1]

        if length > n:
            if self.augment:
                start = random.randint(0, length - n)
            else:
                start = (length - n) // 2
            waveform = waveform[:, start : start + n]
        elif length < n:
            waveform = F.pad(waveform, (0, n - length), value=0.0)

        return waveform

    # ── Audio-level Augmentation ──

    def _audio_augment(self, waveform: torch.Tensor) -> torch.Tensor:
        """
        Augmentation trên waveform gốc (chỉ dùng cho training).

        1. Time Stretch: thay đổi tốc độ (0.9x-1.1x) — mô phỏng khóc nhanh/chậm
           ⚠️ Thay đổi chiều dài audio → pad/trim sẽ xử lý sau
        2. Time Shift: dịch chuyển audio ±10%
        3. Gaussian Noise: thêm nhiễu môi trường
        4. Volume Change: thay đổi âm lượng ±30%
        5. Polarity Inversion: đảo phase
        """
        cfg = self.config

        # 1. Time Stretch (NEW) — giá trị nhất cho audio augmentation
        #    Dùng librosa phase vocoder, thay đổi tốc độ mà giữ pitch
        if random.random() < 0.3:
            rate = random.uniform(cfg.AUG_TIME_STRETCH_MIN, cfg.AUG_TIME_STRETCH_MAX)
            try:
                waveform_np = waveform.squeeze(0).numpy()
                stretched = librosa.effects.time_stretch(waveform_np, rate=rate)
                waveform = torch.FloatTensor(stretched).unsqueeze(0)
            except Exception:
                pass  # skip if time_stretch fails

        # 2. Time shift
        if random.random() < 0.5:
            shift_max = int(cfg.AUG_TIME_SHIFT_RATIO * cfg.N_SAMPLES)
            shift = random.randint(-shift_max, shift_max)
            waveform = torch.roll(waveform, shifts=shift, dims=1)

        # 3. Gaussian noise
        if random.random() < 0.5:
            noise_level = random.uniform(cfg.AUG_NOISE_MIN, cfg.AUG_NOISE_MAX)
            noise = torch.randn_like(waveform) * noise_level
            waveform = waveform + noise

        # 4. Volume perturbation
        if random.random() < 0.5:
            gain = random.uniform(cfg.AUG_VOLUME_MIN, cfg.AUG_VOLUME_MAX)
            waveform = waveform * gain

        # 5. Polarity inversion
        if random.random() < 0.3:
            waveform = -waveform

        return waveform

    # ── Spectrogram-level Augmentation (SpecAugment) ──

    def _spec_augment(self, mel_spec: torch.Tensor) -> torch.Tensor:
        """SpecAugment: frequency & time masking."""
        if random.random() < 0.5:
            mel_spec = self.freq_masking(mel_spec)
        if random.random() < 0.3:
            mel_spec = self.freq_masking(mel_spec)
        if random.random() < 0.5:
            mel_spec = self.time_masking(mel_spec)
        if random.random() < 0.3:
            mel_spec = self.time_masking(mel_spec)
        return mel_spec

    # ── Main __getitem__ ──

    def __getitem__(self, idx):
        path = self.file_paths[idx]
        label = self.labels[idx]

        # 1. Load audio
        waveform = self._load_audio(path)

        # 2. Audio augmentation TRƯỚC pad/trim
        #    (time_stretch thay đổi chiều dài → pad/trim chuẩn hóa lại)
        if self.augment:
            waveform = self._audio_augment(waveform)

        # 3. Pad/trim to 5s (SAU augment)
        waveform = self._pad_or_trim(waveform)

        # 4-5. Mel Spectrogram → dB
        mel_spec = self.mel_transform(waveform)  # (1, n_mels, time_frames)
        mel_spec = self.amp_to_db(mel_spec)

        # 6. Per-sample normalization → zero mean, unit std
        mel_spec = (mel_spec - mel_spec.mean()) / (mel_spec.std() + 1e-8)

        # 7. SpecAugment (train only)
        if self.augment:
            mel_spec = self._spec_augment(mel_spec)

        # 8. Create 3-channel input
        if self.config.CHANNEL_MODE == "delta":
            # mel + delta (velocity) + delta² (acceleration)
            delta = AF.compute_deltas(mel_spec)
            delta2 = AF.compute_deltas(delta)
            mel_3ch = torch.cat([mel_spec, delta, delta2], dim=0)
        else:
            # mel × 3 (repeat — closer to ImageNet RGB distribution)
            mel_3ch = mel_spec.repeat(3, 1, 1)

        # 9. Resize to 224×224 for MobileNetV2
        mel_3ch = F.interpolate(
            mel_3ch.unsqueeze(0),
            size=(self.config.IMG_SIZE, self.config.IMG_SIZE),
            mode="bilinear",
            align_corners=False,
        ).squeeze(0)

        return mel_3ch, label


# ╔══════════════════════════════════════════════════════════════╗
# ║  5. MODEL — MobileNetV2 Classifier                          ║
# ╚══════════════════════════════════════════════════════════════╝


class BabyCryClassifier(nn.Module):
    """
    MobileNetV2 pretrained (ImageNet) + custom classifier head.

    Two-phase training:
        Phase 1: Freeze toàn bộ backbone, chỉ train classifier head
        Phase 2: Unfreeze 3 inverted residual blocks cuối + classifier
    """

    def __init__(self, num_classes: int = 7, dropout: float = 0.5):
        super().__init__()

        self.backbone = models.mobilenet_v2(
            weights=models.MobileNet_V2_Weights.IMAGENET1K_V1
        )

        # Freeze toàn bộ backbone
        for param in self.backbone.parameters():
            param.requires_grad = False

        # Custom classifier head
        in_features = self.backbone.classifier[1].in_features  # 1280
        self.backbone.classifier = nn.Sequential(
            nn.Dropout(p=dropout),
            nn.Linear(in_features, 256),
            nn.ReLU(inplace=True),
            nn.BatchNorm1d(256),
            nn.Dropout(p=dropout * 0.6),  # 0.3
            nn.Linear(256, num_classes),
        )

    def freeze_backbone(self):
        """Freeze toàn bộ feature extractor."""
        for param in self.backbone.features.parameters():
            param.requires_grad = False

    def unfreeze_last_n(self, n: int = 3):
        """Unfreeze N inverted residual blocks cuối."""
        layers = list(self.backbone.features.children())
        total_layers = len(layers)

        self.freeze_backbone()

        for layer in layers[total_layers - n :]:
            for param in layer.parameters():
                param.requires_grad = True

        unfrozen = sum(
            1 for p in self.backbone.features.parameters() if p.requires_grad
        )
        total_params = sum(1 for p in self.backbone.features.parameters())
        print(
            f"  🔓 Unfroze last {n} blocks: "
            f"{unfrozen}/{total_params} backbone params trainable"
        )

    def forward(self, x):
        return self.backbone(x)

    def count_parameters(self):
        trainable = sum(p.numel() for p in self.parameters() if p.requires_grad)
        total = sum(p.numel() for p in self.parameters())
        return trainable, total


# ╔══════════════════════════════════════════════════════════════╗
# ║  6. FOCAL LOSS                                              ║
# ╚══════════════════════════════════════════════════════════════╝


class FocalLoss(nn.Module):
    """
    Focal Loss: FL(p_t) = -α_t · (1 - p_t)^γ · log(p_t)

    - γ=2: giảm loss 100× cho samples dễ, giữ nguyên cho samples khó
    - α: weight theo class, bù cho imbalance
    - label_smoothing: ngăn overconfident predictions
    """

    def __init__(
        self,
        alpha=None,
        gamma: float = 2.0,
        label_smoothing: float = 0.0,
        reduction: str = "mean",
    ):
        super().__init__()
        self.gamma = gamma
        self.label_smoothing = label_smoothing
        self.reduction = reduction

        if alpha is not None:
            if isinstance(alpha, (list, np.ndarray)):
                self.register_buffer("alpha", torch.FloatTensor(alpha))
            else:
                self.register_buffer("alpha", torch.FloatTensor([alpha]))
        else:
            self.alpha = None

    def forward(self, inputs: torch.Tensor, targets: torch.Tensor) -> torch.Tensor:
        ce_loss = F.cross_entropy(
            inputs,
            targets,
            reduction="none",
            label_smoothing=self.label_smoothing,
        )
        pt = torch.exp(-ce_loss)
        focal_loss = ((1 - pt) ** self.gamma) * ce_loss

        if self.alpha is not None:
            alpha_t = self.alpha[targets]
            focal_loss = alpha_t * focal_loss

        if self.reduction == "mean":
            return focal_loss.mean()
        elif self.reduction == "sum":
            return focal_loss.sum()
        return focal_loss


# ╔══════════════════════════════════════════════════════════════╗
# ║  7. EARLY STOPPING — monitors Macro F1 (higher is better)   ║
# ╚══════════════════════════════════════════════════════════════╝


class EarlyStopping:
    """
    Dừng training khi metric không cải thiện.

    v2: Monitor MACRO F1 thay vì val_loss.
    Macro F1 phản ánh performance trên TẤT CẢ classes đồng đều,
    không bị bias bởi class lớn như accuracy.

    mode='max': metric cao hơn = tốt hơn (F1, accuracy)
    mode='min': metric thấp hơn = tốt hơn (loss)
    """

    def __init__(
        self,
        patience: int = 7,
        min_delta: float = 1e-4,
        path: str = "best_model.pth",
        verbose: bool = True,
        mode: str = "max",  # 'max' for F1, 'min' for loss
    ):
        self.patience = patience
        self.min_delta = min_delta
        self.path = path
        self.verbose = verbose
        self.mode = mode
        self.counter = 0
        self.best_metric = None
        self.early_stop = False
        self.best_epoch = 0

    def _is_improvement(self, metric: float) -> bool:
        """Check if metric improved."""
        if self.best_metric is None:
            return True
        if self.mode == "max":
            return metric > self.best_metric + self.min_delta
        else:
            return metric < self.best_metric - self.min_delta

    def __call__(self, metric: float, model: nn.Module, epoch: int = 0):
        if self._is_improvement(metric):
            self.best_metric = metric
            self.best_epoch = epoch
            self._save(model)
            self.counter = 0
        else:
            self.counter += 1
            if self.verbose:
                metric_name = "F1" if self.mode == "max" else "loss"
                print(
                    f"   ⏳ EarlyStopping: {self.counter}/{self.patience} "
                    f"(best {metric_name}: {self.best_metric:.4f} @ epoch {self.best_epoch + 1})"
                )
            if self.counter >= self.patience:
                self.early_stop = True

    def _save(self, model: nn.Module):
        if self.verbose:
            metric_name = "F1" if self.mode == "max" else "loss"
            print(f"   💾 Saved best model ({metric_name}: {self.best_metric:.4f})")
        torch.save(model.state_dict(), self.path)

    def reset(self):
        """Reset cho phase mới."""
        self.counter = 0
        self.early_stop = False


# ╔══════════════════════════════════════════════════════════════╗
# ║  8. MIXUP                                                   ║
# ╚══════════════════════════════════════════════════════════════╝


def mixup_data(x: torch.Tensor, y: torch.Tensor, alpha: float = 0.2):
    """
    MixUp augmentation — trộn 2 samples trong batch.

    Cách hoạt động:
        x_mixed = λ * x_a + (1-λ) * x_b
        loss = λ * Loss(pred, y_a) + (1-λ) * Loss(pred, y_b)

    Tại sao hiệu quả?
    - Buộc model học decision boundary SMOOTH thay vì memorize
    - Tạo "virtual samples" giữa 2 class → tăng diversity
    - Regularization mạnh, đặc biệt hiệu quả cho small dataset
    - Với audio: trộn tiếng khóc hungry 70% + tired 30% → sample mới hợp lý

    Args:
        x: input tensor (batch_size, C, H, W)
        y: label tensor (batch_size,)
        alpha: Beta distribution param. Nhỏ → λ gần 1 (ít trộn). Lớn → trộn nhiều.

    Returns:
        mixed_x, y_a, y_b, lambda
    """
    if alpha <= 0:
        return x, y, y, 1.0

    lam = np.random.beta(alpha, alpha)
    batch_size = x.size(0)
    index = torch.randperm(batch_size, device=x.device)

    mixed_x = lam * x + (1 - lam) * x[index]
    y_a = y
    y_b = y[index]

    return mixed_x, y_a, y_b, lam


def mixup_criterion(
    criterion: nn.Module,
    pred: torch.Tensor,
    y_a: torch.Tensor,
    y_b: torch.Tensor,
    lam: float,
) -> torch.Tensor:
    """Compute MixUp loss: weighted sum of losses for both labels."""
    return lam * criterion(pred, y_a) + (1 - lam) * criterion(pred, y_b)


# ╔══════════════════════════════════════════════════════════════╗
# ║  9. TRAINING & EVALUATION FUNCTIONS                         ║
# ╚══════════════════════════════════════════════════════════════╝


def create_weighted_sampler(labels: list) -> WeightedRandomSampler:
    """
    Tạo WeightedRandomSampler để cân bằng class trong mỗi batch.
    KHÔNG undersample — dùng sampler thay vì bỏ data.

    Class ít samples (other: 49) → weight cao → được chọn nhiều/batch
    Class nhiều (hungry: 764) → weight thấp → được chọn ít/batch
    """
    counter = Counter(labels)
    total = len(labels)
    num_classes = len(counter)

    class_weights = {
        cls: total / (num_classes * count) for cls, count in counter.items()
    }
    sample_weights = [class_weights[label] for label in labels]

    sampler = WeightedRandomSampler(
        weights=sample_weights,
        num_samples=len(sample_weights),
        replacement=True,
    )

    print("  ⚖️ WeightedRandomSampler weights:")
    for cls_idx in sorted(counter.keys()):
        print(
            f"    Class {cls_idx}: "
            f"count={counter[cls_idx]:4d}, weight={class_weights[cls_idx]:.3f}"
        )

    return sampler


def train_one_epoch(
    model: nn.Module,
    loader: DataLoader,
    criterion: nn.Module,
    optimizer: optim.Optimizer,
    device: torch.device,
    epoch: int,
    total_epochs: int,
    mixup_alpha: float = 0.2,
) -> tuple:
    """
    Train 1 epoch với MixUp augmentation.
    Return (loss, accuracy).
    """
    model.train()
    running_loss = 0.0
    correct = 0
    total = 0

    pbar = tqdm(
        loader,
        desc=f"  Epoch {epoch + 1}/{total_epochs} [Train]",
        leave=False,
        ncols=110,
    )

    for inputs, labels in pbar:
        inputs = inputs.to(device, non_blocking=True)
        labels = labels.to(device, non_blocking=True)

        optimizer.zero_grad()

        # ── MixUp ──
        if mixup_alpha > 0:
            mixed_inputs, y_a, y_b, lam = mixup_data(inputs, labels, mixup_alpha)
            outputs = model(mixed_inputs)
            loss = mixup_criterion(criterion, outputs, y_a, y_b, lam)

            # Accuracy: dùng label gốc (y_a) cho tracking
            _, predicted = outputs.max(1)
            total += labels.size(0)
            correct += (lam * predicted.eq(y_a).float()
                        + (1 - lam) * predicted.eq(y_b).float()).sum().item()
        else:
            outputs = model(inputs)
            loss = criterion(outputs, labels)
            _, predicted = outputs.max(1)
            total += labels.size(0)
            correct += predicted.eq(labels).sum().item()

        loss.backward()

        # Gradient clipping
        torch.nn.utils.clip_grad_norm_(model.parameters(), max_norm=1.0)
        optimizer.step()

        running_loss += loss.item() * inputs.size(0)
        pbar.set_postfix(
            {"loss": f"{loss.item():.4f}", "acc": f"{100.0 * correct / total:.1f}%"}
        )

    return running_loss / total, correct / total


@torch.no_grad()
def evaluate(
    model: nn.Module,
    loader: DataLoader,
    criterion: nn.Module,
    device: torch.device,
    num_classes: int = 7,
    desc: str = "Val",
) -> tuple:
    """
    Evaluate model. Return (loss, accuracy, macro_f1, predictions, true_labels).
    Macro F1 được dùng làm metric chính cho Early Stopping.
    """
    model.eval()
    running_loss = 0.0
    correct = 0
    total = 0
    all_preds = []
    all_labels = []

    for inputs, labels in tqdm(
        loader, desc=f"  [{desc}]", leave=False, ncols=110
    ):
        inputs = inputs.to(device, non_blocking=True)
        labels = labels.to(device, non_blocking=True)

        outputs = model(inputs)
        loss = criterion(outputs, labels)

        running_loss += loss.item() * inputs.size(0)
        _, predicted = outputs.max(1)
        total += labels.size(0)
        correct += predicted.eq(labels).sum().item()

        all_preds.extend(predicted.cpu().numpy())
        all_labels.extend(labels.cpu().numpy())

    preds = np.array(all_preds)
    labels_arr = np.array(all_labels)

    # Compute Macro F1 — metric chính
    macro_f1 = f1_score(labels_arr, preds, average="macro", zero_division=0)

    return (
        running_loss / total,
        correct / total,
        macro_f1,
        preds,
        labels_arr,
    )


def train_phase(
    model: nn.Module,
    train_loader: DataLoader,
    val_loader: DataLoader,
    criterion: nn.Module,
    optimizer: optim.Optimizer,
    scheduler,
    early_stopping: EarlyStopping,
    device: torch.device,
    num_epochs: int,
    phase_name: str = "Phase",
    mixup_alpha: float = 0.2,
    num_classes: int = 7,
) -> dict:
    """
    Train model cho 1 phase (frozen hoặc fine-tune).
    Early stopping monitors MACRO F1 (higher is better).
    Returns training history dict.
    """
    history = {
        "train_loss": [],
        "train_acc": [],
        "val_loss": [],
        "val_acc": [],
        "val_f1": [],
        "lr": [],
    }

    trainable, total = model.count_parameters()
    print(f"\n{'═' * 65}")
    print(f"  {phase_name}")
    print(f"  Trainable: {trainable:,} / {total:,} ({100 * trainable / total:.1f}%)")
    if mixup_alpha > 0:
        print(f"  MixUp: α={mixup_alpha}")
    print(f"{'═' * 65}")

    for epoch in range(num_epochs):
        current_lr = optimizer.param_groups[0]["lr"]

        # Train (with MixUp)
        train_loss, train_acc = train_one_epoch(
            model, train_loader, criterion, optimizer, device,
            epoch, num_epochs, mixup_alpha,
        )

        # Validate (NO MixUp, computes Macro F1)
        val_loss, val_acc, val_f1, _, _ = evaluate(
            model, val_loader, criterion, device, num_classes,
        )

        # Step scheduler
        scheduler.step()

        # Record
        history["train_loss"].append(train_loss)
        history["train_acc"].append(train_acc)
        history["val_loss"].append(val_loss)
        history["val_acc"].append(val_acc)
        history["val_f1"].append(val_f1)
        history["lr"].append(current_lr)

        # Overfitting indicator
        gap = train_acc - val_acc
        gap_icon = "🟢" if gap < 0.1 else ("🟡" if gap < 0.2 else "🔴")

        print(
            f"  Epoch {epoch + 1:3d}/{num_epochs} │ "
            f"LR: {current_lr:.2e} │ "
            f"Train: {train_loss:.4f}/{100 * train_acc:.1f}% │ "
            f"Val: {val_loss:.4f}/{100 * val_acc:.1f}% │ "
            f"F1: {val_f1:.4f} │ "
            f"Gap: {100 * gap:.1f}% {gap_icon}"
        )

        # Early stopping on MACRO F1 (mode='max')
        early_stopping(val_f1, model, epoch)
        if early_stopping.early_stop:
            print(f"\n  🛑 Early stopping @ epoch {epoch + 1}")
            print(
                f"     Best Macro F1: {early_stopping.best_metric:.4f} "
                f"@ epoch {early_stopping.best_epoch + 1}"
            )
            break

    # Load best model
    model.load_state_dict(
        torch.load(early_stopping.path, map_location=device, weights_only=True)
    )
    print(f"  ✅ Loaded best model (F1={early_stopping.best_metric:.4f}) "
          f"from epoch {early_stopping.best_epoch + 1}")

    return history


# ╔══════════════════════════════════════════════════════════════╗
# ║  10. VISUALIZATION                                          ║
# ╚══════════════════════════════════════════════════════════════╝


def plot_training_history(history_p1: dict, history_p2: dict, save_path: str):
    """Vẽ training curves cho cả 2 phase, bao gồm Macro F1."""
    fig, axes = plt.subplots(2, 2, figsize=(16, 12))

    n_p1 = len(history_p1["train_loss"])
    total = n_p1 + len(history_p2["train_loss"])
    epochs = range(1, total + 1)

    all_train_loss = history_p1["train_loss"] + history_p2["train_loss"]
    all_val_loss = history_p1["val_loss"] + history_p2["val_loss"]
    all_train_acc = [a * 100 for a in history_p1["train_acc"] + history_p2["train_acc"]]
    all_val_acc = [a * 100 for a in history_p1["val_acc"] + history_p2["val_acc"]]
    all_val_f1 = history_p1["val_f1"] + history_p2["val_f1"]
    all_lr = history_p1["lr"] + history_p2["lr"]

    # Loss
    axes[0, 0].plot(epochs, all_train_loss, label="Train", linewidth=2, color="#2196F3")
    axes[0, 0].plot(epochs, all_val_loss, label="Val", linewidth=2, color="#FF5722")
    axes[0, 0].axvline(x=n_p1, color="gray", linestyle="--", alpha=0.6, label="Fine-tune ↓")
    axes[0, 0].set_title("Loss")
    axes[0, 0].legend()
    axes[0, 0].grid(True, alpha=0.3)

    # Accuracy
    axes[0, 1].plot(epochs, all_train_acc, label="Train", linewidth=2, color="#2196F3")
    axes[0, 1].plot(epochs, all_val_acc, label="Val", linewidth=2, color="#FF5722")
    axes[0, 1].axvline(x=n_p1, color="gray", linestyle="--", alpha=0.6, label="Fine-tune ↓")
    axes[0, 1].set_title("Accuracy (%)")
    axes[0, 1].legend()
    axes[0, 1].grid(True, alpha=0.3)

    # Macro F1 — PRIMARY METRIC
    axes[1, 0].plot(epochs, all_val_f1, label="Val Macro F1", linewidth=2.5, color="#4CAF50")
    axes[1, 0].axvline(x=n_p1, color="gray", linestyle="--", alpha=0.6, label="Fine-tune ↓")
    best_f1_idx = int(np.argmax(all_val_f1))
    axes[1, 0].scatter([best_f1_idx + 1], [all_val_f1[best_f1_idx]], color="red", s=100,
                        zorder=5, label=f"Best: {all_val_f1[best_f1_idx]:.4f}")
    axes[1, 0].set_title("Macro F1 (Primary Metric) ⭐")
    axes[1, 0].legend()
    axes[1, 0].grid(True, alpha=0.3)

    # Learning Rate
    axes[1, 1].plot(epochs, all_lr, linewidth=2, color="#9C27B0")
    axes[1, 1].axvline(x=n_p1, color="gray", linestyle="--", alpha=0.6, label="Fine-tune ↓")
    axes[1, 1].set_title("Learning Rate (Cosine Annealing)")
    axes[1, 1].legend()
    axes[1, 1].grid(True, alpha=0.3)
    axes[1, 1].set_yscale("log")

    for ax in axes.flat:
        ax.set_xlabel("Epoch")

    plt.suptitle("SmartCry Training Curves", fontsize=16, fontweight="bold")
    plt.tight_layout()
    plt.savefig(save_path, dpi=150, bbox_inches="tight")
    plt.close()
    print(f"  📈 Training curves → {save_path}")


def plot_confusion_matrix(y_true, y_pred, classes: list, save_path: str):
    """Vẽ confusion matrix (counts + normalized)."""
    cm = confusion_matrix(y_true, y_pred)
    cm_norm = cm.astype("float") / cm.sum(axis=1)[:, np.newaxis]
    cm_norm = np.nan_to_num(cm_norm)

    fig, axes = plt.subplots(1, 2, figsize=(16, 6))

    sns.heatmap(
        cm, annot=True, fmt="d", cmap="Blues",
        xticklabels=classes, yticklabels=classes, ax=axes[0],
    )
    axes[0].set_xlabel("Predicted")
    axes[0].set_ylabel("Actual")
    axes[0].set_title("Confusion Matrix (Counts)")

    sns.heatmap(
        cm_norm, annot=True, fmt=".2f", cmap="Blues",
        xticklabels=classes, yticklabels=classes, ax=axes[1],
    )
    axes[1].set_xlabel("Predicted")
    axes[1].set_ylabel("Actual")
    axes[1].set_title("Confusion Matrix (Normalized)")

    plt.suptitle("SmartCry — Test Set Confusion Matrix", fontsize=14, fontweight="bold")
    plt.tight_layout()
    plt.savefig(save_path, dpi=150, bbox_inches="tight")
    plt.close()
    print(f"  📊 Confusion matrix → {save_path}")


# ╔══════════════════════════════════════════════════════════════╗
# ║  11. PREDICTION                                             ║
# ╚══════════════════════════════════════════════════════════════╝


def load_model(checkpoint_path: str, device: str = "cpu"):
    """Load model từ checkpoint (.pth)."""
    checkpoint = torch.load(checkpoint_path, map_location=device, weights_only=False)
    model_cfg = checkpoint["config"]

    model = BabyCryClassifier(
        num_classes=model_cfg["num_classes"],
        dropout=model_cfg["dropout"],
    )
    model.load_state_dict(checkpoint["model_state_dict"])
    model.to(device)
    model.eval()

    return model, model_cfg


def predict_single(
    model: nn.Module,
    audio_path: str,
    config: Config,
    device: torch.device,
) -> tuple:
    """
    Predict class cho 1 file audio.

    Returns:
        predicted_class (str), probabilities (dict)
    """
    model.eval()

    mel_transform = AT.MelSpectrogram(
        sample_rate=config.SAMPLE_RATE,
        n_fft=config.N_FFT,
        hop_length=config.HOP_LENGTH,
        n_mels=config.N_MELS,
        f_min=config.F_MIN,
        f_max=config.F_MAX,
        power=2.0,
    )
    amp_to_db = AT.AmplitudeToDB(stype="power", top_db=80)

    # Load audio
    try:
        waveform, sr = torchaudio.load(audio_path)
        if waveform.shape[0] > 1:
            waveform = waveform.mean(dim=0, keepdim=True)
        if sr != config.SAMPLE_RATE:
            waveform = AT.Resample(sr, config.SAMPLE_RATE)(waveform)
    except Exception:
        y, _ = librosa.load(audio_path, sr=config.SAMPLE_RATE, mono=True)
        waveform = torch.FloatTensor(y).unsqueeze(0)

    # Pad/trim (center crop for inference — no augment)
    n = config.N_SAMPLES
    if waveform.shape[1] > n:
        start = (waveform.shape[1] - n) // 2
        waveform = waveform[:, start : start + n]
    elif waveform.shape[1] < n:
        waveform = F.pad(waveform, (0, n - waveform.shape[1]))

    # Mel → dB → normalize
    mel_spec = amp_to_db(mel_transform(waveform))
    mel_spec = (mel_spec - mel_spec.mean()) / (mel_spec.std() + 1e-8)

    # 3-channel (respect config mode)
    if config.CHANNEL_MODE == "delta":
        delta = AF.compute_deltas(mel_spec)
        delta2 = AF.compute_deltas(delta)
        mel_3ch = torch.cat([mel_spec, delta, delta2], dim=0)
    else:
        mel_3ch = mel_spec.repeat(3, 1, 1)

    # Resize
    mel_3ch = F.interpolate(
        mel_3ch.unsqueeze(0),
        size=(config.IMG_SIZE, config.IMG_SIZE),
        mode="bilinear",
        align_corners=False,
    ).squeeze(0)

    # Predict
    with torch.no_grad():
        output = model(mel_3ch.unsqueeze(0).to(device))
        probs = F.softmax(output, dim=1).squeeze(0).cpu().numpy()

    pred_idx = int(probs.argmax())
    pred_class = config.CLASSES[pred_idx]
    prob_dict = {config.CLASSES[i]: float(probs[i]) for i in range(len(config.CLASSES))}

    return pred_class, prob_dict


# ╔══════════════════════════════════════════════════════════════╗
# ║  12. MAIN TRAINING PIPELINE                                 ║
# ╚══════════════════════════════════════════════════════════════╝


def main(channel_mode: str = None):
    # ── Setup ──
    config = Config()
    if channel_mode:
        config.CHANNEL_MODE = channel_mode
    set_seed(config.SEED)
    logger = setup_logging(config)
    device = get_device()
    config.SAVE_DIR.mkdir(parents=True, exist_ok=True)

    print("\n" + "═" * 65)
    print("  🍼 SmartCry — Baby Cry Classification Training (v2)")
    print(f"  Channel mode: {config.CHANNEL_MODE}")
    print(f"  MixUp alpha:  {config.MIXUP_ALPHA}")
    print("═" * 65)

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 1: Load data (NO undersample — giữ nguyên toàn bộ)
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n📂 Step 1: Loading dataset (giữ nguyên, không undersample)...")
    file_paths, labels = load_file_paths(config)
    print_distribution(labels, config.CLASSES, "Full Dataset (after class merge)")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 2: Split train/val/test
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("✂️  Step 2: Splitting data (70/15/15)...")
    (train_paths, train_labels), \
    (val_paths, val_labels), \
    (test_paths, test_labels) = prepare_splits(file_paths, labels, config)

    print_distribution(train_labels, config.CLASSES, "Train")
    print_distribution(val_labels, config.CLASSES, "Validation")
    print_distribution(test_labels, config.CLASSES, "Test")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 3: Create datasets & dataloaders
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("🔧 Step 3: Creating datasets & dataloaders...")

    train_dataset = BabyCryDataset(train_paths, train_labels, config, augment=True)
    val_dataset = BabyCryDataset(val_paths, val_labels, config, augment=False)
    test_dataset = BabyCryDataset(test_paths, test_labels, config, augment=False)

    # WeightedRandomSampler — cân bằng class thay vì undersample
    train_sampler = create_weighted_sampler(train_labels)

    train_loader = DataLoader(
        train_dataset,
        batch_size=config.BATCH_SIZE,
        sampler=train_sampler,
        num_workers=config.NUM_WORKERS,
        pin_memory=True,
        drop_last=True,
    )
    val_loader = DataLoader(
        val_dataset,
        batch_size=config.BATCH_SIZE,
        shuffle=False,
        num_workers=config.NUM_WORKERS,
        pin_memory=True,
    )
    test_loader = DataLoader(
        test_dataset,
        batch_size=config.BATCH_SIZE,
        shuffle=False,
        num_workers=config.NUM_WORKERS,
        pin_memory=True,
    )

    print(f"\n  Train: {len(train_dataset)} samples → {len(train_loader)} batches")
    print(f"  Val:   {len(val_dataset)} samples → {len(val_loader)} batches")
    print(f"  Test:  {len(test_dataset)} samples → {len(test_loader)} batches")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 4: Build model
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n🏗️  Step 4: Building MobileNetV2...")

    model = BabyCryClassifier(
        num_classes=config.NUM_CLASSES,
        dropout=config.DROPOUT,
    ).to(device)

    trainable, total = model.count_parameters()
    print(f"  Total params:     {total:>10,}")
    print(f"  Trainable params: {trainable:>10,}")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 5: Setup Focal Loss
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n⚖️  Step 5: Setting up Focal Loss...")

    class_counts = Counter(train_labels)
    total_train = len(train_labels)
    alpha = []
    for i in range(config.NUM_CLASSES):
        count = class_counts.get(i, 1)
        alpha.append(total_train / (config.NUM_CLASSES * count))

    alpha_sum = sum(alpha)
    alpha = [a / alpha_sum * config.NUM_CLASSES for a in alpha]

    criterion = FocalLoss(
        alpha=alpha,
        gamma=config.FOCAL_GAMMA,
        label_smoothing=config.LABEL_SMOOTHING,
    ).to(device)

    print("  Focal Loss α (normalized):")
    for i, cls in enumerate(config.CLASSES):
        print(f"    {cls:>12s}: α={alpha[i]:.3f} (n={class_counts.get(i, 0)})")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 6: Phase 1 — Train classifier head (backbone frozen)
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    best_model_path = str(config.SAVE_DIR / "best_model.pth")

    optimizer_p1 = optim.AdamW(
        filter(lambda p: p.requires_grad, model.parameters()),
        lr=config.LR_FROZEN,
        weight_decay=config.WEIGHT_DECAY,
    )
    scheduler_p1 = optim.lr_scheduler.CosineAnnealingLR(
        optimizer_p1, T_max=config.EPOCHS_FROZEN, eta_min=1e-6
    )
    early_stopping = EarlyStopping(
        patience=config.PATIENCE,
        path=best_model_path,
        mode="max",  # monitor Macro F1 (higher = better)
    )

    history_p1 = train_phase(
        model=model,
        train_loader=train_loader,
        val_loader=val_loader,
        criterion=criterion,
        optimizer=optimizer_p1,
        scheduler=scheduler_p1,
        early_stopping=early_stopping,
        device=device,
        num_epochs=config.EPOCHS_FROZEN,
        phase_name="🔒 Phase 1: Train Classifier Head (Backbone Frozen)",
        mixup_alpha=config.MIXUP_ALPHA,
        num_classes=config.NUM_CLASSES,
    )

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 7: Phase 2 — Fine-tune last 3 blocks
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    model.unfreeze_last_n(config.UNFREEZE_LAYERS)

    optimizer_p2 = optim.AdamW(
        filter(lambda p: p.requires_grad, model.parameters()),
        lr=config.LR_FINETUNE,
        weight_decay=config.WEIGHT_DECAY,
    )
    scheduler_p2 = optim.lr_scheduler.CosineAnnealingLR(
        optimizer_p2, T_max=config.EPOCHS_FINETUNE, eta_min=1e-7
    )
    early_stopping.reset()

    history_p2 = train_phase(
        model=model,
        train_loader=train_loader,
        val_loader=val_loader,
        criterion=criterion,
        optimizer=optimizer_p2,
        scheduler=scheduler_p2,
        early_stopping=early_stopping,
        device=device,
        num_epochs=config.EPOCHS_FINETUNE,
        phase_name="🔓 Phase 2: Fine-tune Last 3 Blocks",
        mixup_alpha=config.MIXUP_ALPHA,
        num_classes=config.NUM_CLASSES,
    )

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 8: Evaluate on test set
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n" + "═" * 65)
    print("  📋 Step 8: Evaluation on Test Set")
    print("═" * 65)

    test_loss, test_acc, test_f1, test_preds, test_true = evaluate(
        model, test_loader, criterion, device, config.NUM_CLASSES, desc="Test"
    )

    print(f"\n  Test Loss:     {test_loss:.4f}")
    print(f"  Test Accuracy: {100 * test_acc:.2f}%")
    print(f"  Test Macro F1: {test_f1:.4f} ⭐")

    # Classification report
    report = classification_report(
        test_true,
        test_preds,
        target_names=config.CLASSES,
        digits=4,
        zero_division=0,
    )
    print(f"\n{report}")

    # Per-class recall — quan trọng!
    f1_macro = f1_score(test_true, test_preds, average="macro", zero_division=0)
    f1_weighted = f1_score(test_true, test_preds, average="weighted", zero_division=0)
    prec_macro = precision_score(test_true, test_preds, average="macro", zero_division=0)
    rec_macro = recall_score(test_true, test_preds, average="macro", zero_division=0)

    print(f"  ⭐ Macro F1:      {f1_macro:.4f} (primary metric)")
    print(f"  Weighted F1:      {f1_weighted:.4f}")
    print(f"  Macro Precision:  {prec_macro:.4f}")
    print(f"  Macro Recall:     {rec_macro:.4f}")
    print(f"  Channel mode:     {config.CHANNEL_MODE}")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 9: Save everything
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n" + "═" * 65)
    print("  💾 Step 9: Saving results")
    print("═" * 65)

    # Training curves (now includes F1 plot)
    plot_training_history(
        history_p1, history_p2, str(config.SAVE_DIR / "training_curves.png")
    )

    # Confusion matrix
    plot_confusion_matrix(
        test_true, test_preds, config.CLASSES,
        str(config.SAVE_DIR / "confusion_matrix.png"),
    )

    # Class mapping JSON
    class_mapping = {name: idx for idx, name in enumerate(config.CLASSES)}
    mapping_path = config.SAVE_DIR / "class_mapping.json"
    with open(mapping_path, "w", encoding="utf-8") as f:
        json.dump(class_mapping, f, indent=2, ensure_ascii=False)
    print(f"  📝 Class mapping → {mapping_path}")

    # Full checkpoint
    checkpoint = {
        "model_state_dict": model.state_dict(),
        "config": {
            "num_classes": config.NUM_CLASSES,
            "classes": config.CLASSES,
            "sample_rate": config.SAMPLE_RATE,
            "duration": config.DURATION,
            "n_mels": config.N_MELS,
            "n_fft": config.N_FFT,
            "hop_length": config.HOP_LENGTH,
            "f_min": config.F_MIN,
            "f_max": config.F_MAX,
            "img_size": config.IMG_SIZE,
            "dropout": config.DROPOUT,
            "channel_mode": config.CHANNEL_MODE,
        },
        "metrics": {
            "test_accuracy": test_acc,
            "test_f1_macro": f1_macro,
            "test_f1_weighted": f1_weighted,
            "test_precision_macro": prec_macro,
            "test_recall_macro": rec_macro,
        },
        "training_history": {
            "phase1": history_p1,
            "phase2": history_p2,
        },
    }
    ckpt_path = config.SAVE_DIR / "smartcry_checkpoint.pth"
    torch.save(checkpoint, ckpt_path)
    print(f"  📦 Full checkpoint → {ckpt_path}")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # STEP 10: Sample prediction
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n" + "═" * 65)
    print("  🔮 Step 10: Sample Predictions")
    print("═" * 65)

    # Predict 3 random test samples
    n_samples = min(3, len(test_paths))
    sample_indices = random.sample(range(len(test_paths)), n_samples)

    for i, idx in enumerate(sample_indices):
        sample_path = test_paths[idx]
        true_class = config.CLASSES[test_labels[idx]]
        pred_class, probs = predict_single(model, sample_path, config, device)

        status = "✅" if pred_class == true_class else "❌"
        print(f"\n  Sample {i + 1}: {Path(sample_path).name}")
        print(f"    True: {true_class} → Predicted: {pred_class} {status}")
        top3 = sorted(probs.items(), key=lambda x: -x[1])[:3]
        for cls, prob in top3:
            bar = "█" * int(prob * 20)
            print(f"    {cls:>12s}: {prob:.4f} {bar}")

    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    print("\n" + "═" * 65)
    print("  ✅ Training complete!")
    print(f"  📁 Results: {config.SAVE_DIR}")
    print(f"  🎯 Macro F1: {f1_macro:.4f}")
    print(f"  📊 Accuracy: {100 * test_acc:.2f}%")
    print(f"  🔧 Channel:  {config.CHANNEL_MODE}")
    print("═" * 65)
    print("\n  💡 Tip: chạy A/B test channel mode:")
    print("     python train.py --channel delta")
    print("     python train.py --channel repeat")
    print("     So sánh Macro F1 của 2 lần chạy!\n")


def predict_cli(audio_path: str, channel_mode: str = None):
    """CLI predict cho 1 file audio."""
    config = Config()
    if channel_mode:
        config.CHANNEL_MODE = channel_mode
    device = get_device()

    ckpt_path = config.SAVE_DIR / "smartcry_checkpoint.pth"
    if not ckpt_path.exists():
        print(f"❌ Checkpoint not found: {ckpt_path}")
        print("   Run training first: python train.py")
        sys.exit(1)

    print(f"📦 Loading model from {ckpt_path}...")
    model, model_cfg = load_model(str(ckpt_path), device)

    # Use channel mode from checkpoint if available
    saved_mode = model_cfg.get("channel_mode", "delta")
    if not channel_mode:
        config.CHANNEL_MODE = saved_mode

    print(f"🎵 Predicting: {audio_path}")
    print(f"   Channel mode: {config.CHANNEL_MODE}")
    pred_class, probs = predict_single(model, audio_path, config, device)

    print(f"\n🔮 Prediction: {pred_class}")
    print(f"\nProbabilities:")
    for cls, prob in sorted(probs.items(), key=lambda x: -x[1]):
        bar = "█" * int(prob * 30)
        print(f"  {cls:>12s}: {prob:.4f} {bar}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="SmartCry — Baby Cry Classifier (v2)")
    parser.add_argument(
        "--predict",
        type=str,
        default=None,
        help="Path to audio file for prediction (skip training)",
    )
    parser.add_argument(
        "--channel",
        type=str,
        default=None,
        choices=["delta", "repeat"],
        help="Channel mode: 'delta' (mel+delta+delta²) or 'repeat' (mel×3)",
    )
    args = parser.parse_args()

    if args.predict:
        predict_cli(args.predict, args.channel)
    else:
        main(args.channel)
