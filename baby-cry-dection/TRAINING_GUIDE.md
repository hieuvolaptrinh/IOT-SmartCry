# Train lại model khóc / không khóc

`train.py` chạy độc lập, không cần notebook. Dùng Python 3.10–3.12.

Từ thư mục gốc repository:

```powershell
python -m pip install -r baby-cry-dection/requirements.txt
python -u baby-cry-dection/train.py --audit-only
python -u baby-cry-dection/train.py
```

Mặc định train hai DS-CNN: MFCC và log-mel 40 bins, tối đa 80 epoch mỗi model,
âm thanh 1 giây/16 kHz. Chọn checkpoint theo điều kiện hoạt động, F2, average
precision rồi BCE trên validation. F2 ưu tiên recall hơn F1. So sánh ứng viên
bằng **int8 validation**, không dùng test để chọn model hoặc threshold.

## Những thay đổi so với notebook v2

- Audit cả byte hash và PCM đã decode; loại bản trùng/augmentation có sẵn,
  ghi lỗi đọc file; giữ silence âm tính hợp lệ.
- Group nguồn ghi âm theo tên, union các nguồn có nội dung trùng. Có thể dùng
  `--source-groups ids.csv` với `relative_path,source_group` đã xác minh. Heuristic
  tên file không chứng minh các tập độc lập theo từng trẻ.
- Validation/test cần ít nhất 15% dữ liệu, 10 file mỗi binary label và hai nguồn
  mỗi label; quick test hạ giới hạn file xuống hai. Train phải đủ bốn loại âm thanh.
  Train giữ tối thiểu 40% số file của mỗi binary label để không dành quá nhiều
  mẫu khóc cho holdout chỉ nhằm cân bằng kích thước tập.
  Nếu các fold không khả thi vì group lớn, tìm phân bổ nguyên nhóm ghi âm bằng
  seed cố định. Điểm chia tập ưu tiên độ phủ loại âm thanh trên validation để
  hiệu chỉnh threshold có tiếng cười/noise; không dùng dự đoán model để chọn split.
- Batch cân bằng cry/non-cry, trong negative cân bằng loại âm thanh, sau đó cân
  bằng nguồn trong mỗi loại. `--cry-cost 1.5` tăng có chủ đích chi phí bỏ sót
  tiếng khóc; đây là loss cost, không phải inverse-frequency class weight.
- Augmentation online: random crop cho file dài, gain, trộn noise chỉ từ train
  theo SNR, Gaussian noise nhẹ và feature masking. Không lấy noise từ val/test.
- MFCC là baseline; log-mel dùng scalar mean/std chỉ fit trên train. BatchNorm
  momentum 0,9 để thống kê cập nhật nhanh hơn với tập nhỏ; đây là giả thuyết cần đo.
- Calibration int8 có đủ cry/silence/noise/laugh, thay vì chỉ lấy 200 mẫu đầu.
- Threshold cuối được chọn trên **int8 validation** với mục tiêu recall >= 0,95,
  precision >= 0,50 và FPR <= 0,45. Nếu không đạt, tìm F2 tốt nhất dưới giới hạn
  FPR và ghi rõ chưa đạt; vẫn lưu model chẩn đoán, không phát header C tự động.
- Ghi log/CSV theo epoch, score range, mẫu dự đoán sai và kết quả riêng từng loại
  noise/laugh/cry. Báo cáo test có bootstrap theo nguồn và hình confusion/PR.

## Dữ liệu hiện tại vẫn cần bổ sung nguồn

Tập cũ chỉ có một nguồn silence và hai nguồn tiếng cười. Không có thuật toán
split nào đưa chúng vào đủ ba tập độc lập mà vẫn giữ train đủ loại. Script sẽ
ghi rõ loại nào thiếu trong validation/test. **Thiếu độ phủ này sẽ chặn header C**,
nhưng không chặn việc train, xuất TFLite và phân tích kết quả.

Cần thêm nhiều bản ghi độc lập cho tiếng cười, silence/âm nền, giọng người,
TV/nhạc và các âm thanh thực tế mà thiết bị hay báo nhầm. Cắt/copy thêm từ một
file không tạo nguồn độc lập. Không sửa nhãn hoặc xóa dữ liệu gốc tự động.

## Các lệnh thường dùng

```powershell
# Thử nhanh 2 epoch, không phải kết quả chất lượng
python -u baby-cry-dection/train.py --quick

# So sánh thêm Tiny CNN; tổng cộng bốn ứng viên
python -u baby-cry-dection/train.py --architectures tiny_cnn ds_cnn --features mfcc logmel

# Chỉ log-mel hoặc ép CPU
python -u baby-cry-dection/train.py --features logmel --epochs 80 --cpu

# Thử cửa sổ 2 giây: cần cập nhật DSP/window trong firmware tương ứng
python -u baby-cry-dection/train.py --duration 2

# So sánh seed trên đúng cùng split v3
python -u baby-cry-dection/train.py --seed 123 --split-manifest "path/to/clean_split_manifest.csv"

python baby-cry-dection/train.py --help
```

Output mặc định nằm trong `output_v4_recall/<timestamp>/`, giữ nguyên kết quả cũ:

- `train.log`, `summary.json`, `command.json`, `run_config.json`.
- `*_history.csv`, `*_validation_thresholds.csv`, `int8_validation_thresholds.csv`.
- `plots/`: phân bố dữ liệu, AP/loss qua epoch, precision/recall/F1 theo threshold,
  confusion matrix dạng số lượng/chuẩn hóa, PR curve và so sánh định dạng model.
- `test_predictions_*.csv`, `misclassified_*.csv`, `subgroup_test_*.csv`.
- `REPORT.md`, `metrics.json`, `deployment_status.json`, manifest SHA-256.
- `best_model.keras`, `model_float32.tflite`, `model_int8.tflite`.
- `preprocessing_config.json`, fixture PCM/features; header chỉ khi đủ điều kiện.

ZIP nằm trong `<output-dir>/exports/`; thêm `--no-zip` nếu không cần.

## Train lại cấu hình transfer learning đã đánh giá

YAMNet prefix4 dùng bốn block convolution đã pretrained, đóng băng backbone và
train classifier mới. Model int8 khoảng 57 KB; không nhúng toàn bộ YAMNet.
Frontend riêng: magnitude STFT, cửa sổ Hann 400 mẫu, FFT512, hop160,
98 frame × 64 mel, 125–7500 Hz, natural log(mel + 0,001), không chuẩn hóa.

```powershell
New-Item -ItemType Directory -Force .venv | Out-Null
Invoke-WebRequest https://storage.googleapis.com/audioset/yamnet.h5 -OutFile .venv/yamnet.h5
python -u baby-cry-dection/train.py --features yamnet_logmel --architectures yamnet_prefix4 yamnet_prefix6 --yamnet-weights .venv/yamnet.h5 --epochs 60 --learning-rate 0.0005 --split-manifest baby-cry-dection/output_v3/20261030T032635_821074Z/clean_split_manifest.csv --output-dir baby-cry-dection/output_v4_transfer --cpu
```

Weights chính thức: [TensorFlow YAMNet](https://github.com/tensorflow/models/tree/master/research/audioset/yamnet),
SHA-256 `13c3308955bbfaef262f175ac9c40e47b134573a93984f009220dd7cc12a1744`.
Giữ `PRETRAINED_NOTICE.md` khi phân phối model dẫn xuất.

`--training-seeds 42 2026` so sánh các seed huấn luyện trên cùng split.
`--dropout 0.4 --weight-decay 0.0005` điều chỉnh regularization. Không tăng epoch
chỉ vì train accuracy chưa cao: backbone pretrained có thể đạt checkpoint tốt rất sớm.

`--extra-cry-manifest <emotion-run>/data_manifest.csv` bổ sung bản ghi UUID gốc
đã audit từ bốn cụm cảm xúc làm cry train-only. Có lọc byte/PCM trùng và so khớp
waveform với holdout. Việc này không chứng minh độc lập theo trẻ; cần metadata
nguồn thực tế. Thử nghiệm 479 bản bổ sung chưa cải thiện F2 validation nên chưa
được chọn vào firmware. Xem [RECALL_EVALUATION.md](RECALL_EVALUATION.md).

## Đánh giá và tích hợp

Không cam kết model mới tốt hơn trước khi train và đánh giá. Split mới khác
split v2; không so F1 trực tiếp để tuyên bố cải thiện. Dùng cùng split v3 khi
so sánh các thí nghiệm và giữ final test ngoài quá trình chọn cấu hình.

Header được sàng lọc bằng precision/recall, độ phủ loại âm thanh, parity float,
quantization drift, kích thước flash và operator. Đây chưa phải chứng nhận chất
lượng sản phẩm. Cần đo RAM/arena/latency và báo nhầm mỗi giờ trên audio liên tục.

Khi dùng model mới, cập nhật DSP, window, normalization, threshold và TFLite
Micro resolver đồng bộ với config. DS-CNN cần `DepthwiseConv2D`; log-mel cần
frontend 40 bins. Không lấy threshold của model khác. Script không tự flash ESP32.
