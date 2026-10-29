# Train lại model khóc / không khóc

`train.py` chạy độc lập, không cần notebook. Dùng Python 3.10–3.12.

Từ thư mục gốc repository:

```powershell
python -m pip install -r baby-cry-dection/requirements.txt
python -u baby-cry-dection/train.py --audit-only
python -u baby-cry-dection/train.py
```

Mặc định train hai DS-CNN: MFCC và log-mel 40 bins, tối đa 80 epoch mỗi model,
âm thanh 1 giây/16 kHz. Chọn checkpoint theo validation average precision,
dùng BCE khi điểm bằng nhau; có warm-up trước early stopping. So sánh ứng viên
theo F1 và điều kiện precision/recall trên validation, không dùng test để chọn.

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
  bằng nguồn trong mỗi loại; không chồng thêm class weight.
- Augmentation online: random crop cho file dài, gain, trộn noise chỉ từ train
  theo SNR, Gaussian noise nhẹ và feature masking. Không lấy noise từ val/test.
- MFCC là baseline; log-mel dùng scalar mean/std chỉ fit trên train. BatchNorm
  momentum 0,9 để thống kê cập nhật nhanh hơn với tập nhỏ; đây là giả thuyết cần đo.
- Calibration int8 có đủ cry/silence/noise/laugh, thay vì chỉ lấy 200 mẫu đầu.
- Threshold cuối được chọn trên **int8 validation** để tìm precision >= 0,80 và
  recall >= 0,90. Không đạt thì báo rõ; vẫn lưu model chẩn đoán, không phát header C.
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

Output nằm trong `output_v3/<timestamp>/`, giữ nguyên kết quả v2 cũ:

- `train.log`, `summary.json`, `command.json`, `run_config.json`.
- `*_history.csv`, `*_validation_thresholds.csv`, `int8_validation_thresholds.csv`.
- `plots/`: phân bố dữ liệu, AP/loss qua epoch, precision/recall/F1 theo threshold,
  confusion matrix dạng số lượng/chuẩn hóa, PR curve và so sánh định dạng model.
- `test_predictions_*.csv`, `misclassified_*.csv`, `subgroup_test_*.csv`.
- `REPORT.md`, `metrics.json`, `deployment_status.json`, manifest SHA-256.
- `best_model.keras`, `model_float32.tflite`, `model_int8.tflite`.
- `preprocessing_config.json`, fixture PCM/features; header chỉ khi đủ điều kiện.

ZIP nằm trong `output_v3/exports/`; thêm `--no-zip` nếu không cần.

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
