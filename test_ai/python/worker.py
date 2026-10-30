"""Resident local TFLite inference worker. JSON lines in, JSON lines out.

DSP follows each run's exported preprocessing contract. No training imports.
Uploaded audio never leaves this machine and is removed by the Next route.
"""
import contextlib
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
ROOT = Path(__file__).resolve().parents[2]
RUNS = {
    "transfer": ROOT / "baby-cry-dection/output_v4_transfer_extra/20261030T053545_884140Z",
    "recall": ROOT / "baby-cry-dection/output_v4_recall/20261030T050110_610697Z",
}
EMOTION = ROOT / "baby-emotion/output_v3_4class/20261029T173658_011411Z"

with contextlib.redirect_stdout(sys.stderr):
    import numpy as np
    import librosa
    import soundfile as sf
    import tensorflow as tf
    import imageio_ffmpeg

CACHE = {}


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def model(run, fmt, emotion=False):
    key = (str(run), fmt)
    if key not in CACHE:
        file = run / (f"emotion_student_{fmt}.tflite" if emotion else f"model_{fmt}.tflite")
        interpreter = tf.lite.Interpreter(model_path=str(file), num_threads=2)
        interpreter.allocate_tensors()
        config = load_json(run / ("student_preprocessing_config.json" if emotion else "preprocessing_config.json"))
        CACHE[key] = (interpreter, config, file)
    return CACHE[key]


def crop(y, size):
    start = max(0, (len(y) - size) // 2)
    return np.pad(y[start:start+size], (0, max(0, size-len(y)))).astype(np.float32)


def features(y, config):
    """Exact evaluation frontend from detector/train.py and emotion/train.py."""
    kind = config["feature"].lower()
    if kind == "yamnet_logmel":
        win = config["win_length"]
        window = (.5 - .5 * np.cos(2*np.pi*np.arange(win)/win)).astype(np.float32)
        frames = np.lib.stride_tricks.sliding_window_view(y, win)[::config["hop_length"]]
        magnitude = np.abs(np.fft.rfft(frames * window, n=config["n_fft"])).astype(np.float32)
        mel = tf.signal.linear_to_mel_weight_matrix(config["n_mels"], 1+config["n_fft"]//2,
                config["sample_rate"], config["fmin"], config["fmax"]).numpy()
        x = np.log(magnitude @ mel + config["log_offset"])[..., None]
    else:
        mel = librosa.feature.melspectrogram(y=y, sr=config["sample_rate"],
            n_fft=config["n_fft"], win_length=config["win_length"], hop_length=config["hop_length"],
            center=False, window="hann", n_mels=config["n_mels"], fmin=config["fmin"],
            fmax=config["fmax"], htk=False, norm="slaney", power=2.0)
        db = librosa.power_to_db(mel, ref=1.0, amin=1e-10, top_db=80.0)
        if kind == "mfcc":
            x = librosa.feature.mfcc(S=db, n_mfcc=config["n_mfcc"], dct_type=2, norm="ortho")
            x = (x-x.mean(axis=1, keepdims=True))/(x.std(axis=1, keepdims=True)+1e-6)
        else:
            stats = config["train_statistics"]
            x = (db-stats["mean"])/stats["std"]
        if config["input_layout"].startswith("batch,frame"):
            x = x.T
        x = x[..., None]
    x = x.astype(np.float32)
    if list(x.shape) != config["input_shape"] or not np.isfinite(x).all():
        raise ValueError("Đặc trưng không khớp cấu hình model.")
    return x


def predict(bundle, y, emotion=False):
    interpreter, config, _ = bundle
    started = time.perf_counter()
    x = features(crop(y, config["n_samples"]), config)[None]
    frontend_ms = (time.perf_counter()-started)*1000
    inp, out = interpreter.get_input_details()[0], interpreter.get_output_details()[0]
    saturation = 0.0
    tensor = x
    if np.issubdtype(inp["dtype"], np.integer):
        scale, zero = inp["quantization"]
        q = np.rint(x/scale)+zero
        bounds = np.iinfo(inp["dtype"])
        saturation = float(np.mean((q < bounds.min) | (q > bounds.max)))
        tensor = np.clip(q, bounds.min, bounds.max).astype(inp["dtype"])
    interpreter.set_tensor(inp["index"], tensor)
    started = time.perf_counter()
    interpreter.invoke()
    inference_ms = (time.perf_counter()-started)*1000
    values = interpreter.get_tensor(out["index"])[0].astype(np.float32)
    if np.issubdtype(out["dtype"], np.integer):
        scale, zero = out["quantization"]
        values = (values-zero)*scale
    if emotion:
        values = np.exp(values-values.max())
        values /= values.sum()
    return values, {
        "frontend_ms": round(frontend_ms, 3), "inference_ms": round(inference_ms, 3),
        "feature_min": float(x.min()), "feature_max": float(x.max()),
        "feature_mean": float(x.mean()), "feature_std": float(x.std()),
        "input_saturation": saturation,
    }


def tensor_info(bundle):
    interpreter, config, file = bundle
    def desc(t):
        return {"shape": t["shape"].tolist(), "dtype": np.dtype(t["dtype"]).name,
                "scale": t["quantization"][0], "zero_point": t["quantization"][1]}
    return {"filename": file.name, "bytes": file.stat().st_size,
            "sha256": hashlib.sha256(file.read_bytes()).hexdigest(),
            "input": desc(interpreter.get_input_details()[0]),
            "output": desc(interpreter.get_output_details()[0]), "config": config}


def decode(file):
    # Decoded output is capped at 61 seconds before allocating waveform memory.
    proc = subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-i", str(file),
        "-t", "61", "-f", "wav", "-acodec", "pcm_s16le", "pipe:1"],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=20,
        creationflags=subprocess.CREATE_NO_WINDOW if sys.platform == "win32" else 0)
    if proc.returncode:
        raise ValueError("Không đọc được âm thanh. Chọn WAV, MP3, FLAC, OGG, M4A hoặc bản thu mic hợp lệ.")
    import io
    y, sr = sf.read(io.BytesIO(proc.stdout), dtype="float32", always_2d=True)
    if not len(y) or not np.isfinite(y).all():
        raise ValueError("Âm thanh rỗng hoặc chứa giá trị không hợp lệ.")
    if len(y)/sr > 60.0001:
        raise ValueError("Demo nhận tối đa 60 giây. Hãy cắt file ngắn hơn.")
    # Mirrors librosa.load(sr=16000, mono=True) used in training.
    mono = y.mean(axis=1)
    resampled = librosa.resample(mono, orig_sr=sr, target_sr=16000) if sr != 16000 else mono
    return resampled.astype(np.float32), sr, y.shape[1], len(y)/sr


def analyze(req):
    started = time.perf_counter()
    if req["detector"] not in RUNS or req["format"] not in ("int8", "float32"):
        raise ValueError("Model không hợp lệ.")
    threshold = float(req["threshold"])
    if not 0 <= threshold <= 1:
        raise ValueError("Ngưỡng phải nằm trong khoảng 0–1.")
    y, sr, channels, duration = decode(req["path"])
    decode_ms = (time.perf_counter()-started)*1000
    detector = model(RUNS[req["detector"]], req["format"])
    reason_model = model(EMOTION, req["format"], True)
    windows = []
    for offset in range(0, len(y), 16000):
        segment = y[offset:offset+16000]
        values, diagnostic = predict(detector, segment)
        score = float(values[0])
        windows.append({"start": offset/16000, "end": min(len(y),offset+16000)/16000,
            "score": score, "cry": score >= threshold, "padded_samples": max(0,16000-len(segment)),
            **diagnostic})
    emotions = []
    for offset in range(0, len(y), 80000):
        start, end = offset/16000, min(len(y),offset+80000)/16000
        active = [w for w in windows if w["start"] < end and w["end"] > start and w["cry"]]
        if not active:
            continue
        values, diagnostic = predict(reason_model, y[offset:offset+80000], True)
        index = int(np.argmax(values))
        emotions.append({"start": start, "end": end, "class": reason_model[1]["classes"][index],
            "scores": dict(zip(reason_model[1]["classes"],map(float,values))),
            "padded_samples": max(0, 80000-len(y[offset:offset+80000])), **diagnostic})
    # Preview only: this log-mel view is not either model's input tensor.
    display_y = np.pad(y,(0,max(0,512-len(y))))
    mel = librosa.feature.melspectrogram(y=display_y, sr=16000, n_fft=512,
        hop_length=160, n_mels=48, center=False)
    db = librosa.power_to_db(mel, ref=np.max, top_db=80)
    col_ids = np.linspace(0,db.shape[1]-1,min(120,db.shape[1])).astype(int)
    heatmap = np.round(db[:,col_ids],1).tolist()
    bins = np.array_split(y, min(240,len(y)))
    waveform = [[float(b.min()),float(b.max())] for b in bins]
    rms = float(np.sqrt(np.mean(y.astype(np.float64)**2)))
    cry_seconds = sum(w["end"]-w["start"] for w in windows if w["cry"])
    mean_scores = {c: float(np.mean([e["scores"][c] for e in emotions])) for c in reason_model[1]["classes"]} if emotions else None
    return {"filename": req.get("filename","audio"), "detector_id": req["detector"], "format": req["format"],
        "threshold": threshold, "default_threshold": detector[1]["threshold"],
        "audio": {"duration": duration,"source_sample_rate":sr,"source_channels":channels,
            "sample_rate":16000,"samples":len(y), "peak":float(np.max(np.abs(y))),"rms":rms,
            "rms_dbfs":float(20*np.log10(max(rms,1e-12))),
            "clipping_ratio":float(np.mean(np.abs(y)>=.999)),
            "zero_crossing_rate":float(np.mean(np.signbit(y[1:]) != np.signbit(y[:-1]))) if len(y)>1 else 0,
            "spectral_centroid_hz":float(librosa.feature.spectral_centroid(y=display_y,sr=16000).mean())},
        "summary": {"cry":cry_seconds>0,"cry_seconds":cry_seconds,"cry_windows":sum(w["cry"] for w in windows),
            "total_windows":len(windows), "max_score":max(w["score"] for w in windows),
            "mean_score":float(np.mean([w["score"] for w in windows])),"emotion_scores":mean_scores,
            "emotion_class":max(mean_scores,key=mean_scores.get) if mean_scores else None},
        "timing": {"decode_ms":round(decode_ms,2),"total_ms":round((time.perf_counter()-started)*1000,2),
            "mean_inference_ms":round(float(np.mean([w["inference_ms"] for w in windows])),3)},
        "windows":windows,"emotions":emotions,"waveform":waveform,"spectrogram":heatmap,
        "models":{"detector":tensor_info(detector),"emotion":tensor_info(reason_model)},
        "notes":["Detector dùng cửa sổ 1 giây không chồng lấn; đoạn cuối được đệm zero.",
            "Kết luận toàn file: có ít nhất một cửa sổ vượt ngưỡng; không mô phỏng cơ chế xác nhận của firmware.",
            "Phân loại 4 nhóm dùng cửa sổ 5 giây có phát hiện khóc; đoạn ngắn đệm zero bên phải.",
            "Điểm 4 nhóm là trung bình softmax của các cửa sổ hợp lệ, không phải chẩn đoán nguyên nhân.",
            "Thông số tốc độ đo trên CPU máy demo, không phải ESP32."]}


if __name__ == "__main__":
    for line in sys.stdin:
        request = {}
        try:
            request = json.loads(line)
            with contextlib.redirect_stdout(sys.stderr):
                result = analyze(request)
            response = {"id":request["id"],"result":result}
        except Exception as exc:
            import traceback
            traceback.print_exc(file=sys.stderr)
            response = {"id":request.get("id"),"error":str(exc)}
        print(json.dumps(response, ensure_ascii=True, allow_nan=False), flush=True)
