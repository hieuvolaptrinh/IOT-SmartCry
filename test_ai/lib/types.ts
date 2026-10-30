export type AudioWindow = {
  start: number; end: number; score: number; cry: boolean; padded_samples: number;
  frontend_ms: number; inference_ms: number; feature_min: number; feature_max: number;
  feature_mean: number; feature_std: number; input_saturation: number;
};
export type Analysis = {
  filename: string; detector_id: string; format: string; threshold: number; default_threshold: number;
  audio: { duration: number; source_sample_rate: number; source_channels: number; sample_rate: number;
    samples: number; peak: number; rms: number; rms_dbfs: number; clipping_ratio: number;
    zero_crossing_rate: number; spectral_centroid_hz: number };
  summary: { cry: boolean; cry_seconds: number; cry_windows: number; total_windows: number;
    max_score: number; mean_score: number; emotion_scores: Record<string, number> | null; emotion_class: string | null };
  timing: { decode_ms: number; total_ms: number; mean_inference_ms: number };
  windows: AudioWindow[];
  emotions: { start: number; end: number; class: string; scores: Record<string, number>; padded_samples: number; inference_ms: number }[];
  waveform: number[][]; spectrogram: number[][];
  models: { detector: ModelInfo; emotion: ModelInfo }; notes: string[];
};
export type ModelInfo = {
  filename: string; bytes: number; sha256: string;
  input: { shape: number[]; dtype: string; scale: number; zero_point: number };
  output: { shape: number[]; dtype: string; scale: number; zero_point: number };
};
export type Sample = { id: string; title: string; label: string; split: string; filename: string };
