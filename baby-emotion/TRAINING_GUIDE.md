# Huấn luyện SmartCry với 4 cụm nhãn

Script chạy trực tiếp: [train.py](train.py). Script độc lập, không cần Jupyter
hoặc đọc notebook khi chạy. [train.ipynb](train.ipynb) vẫn có thể dùng để tham khảo.

## Chạy bằng Python

Từ thư mục gốc repository, cài dependency rồi chạy:

```powershell
python -m pip install -r baby-emotion/requirements.txt
python -u baby-emotion/train.py
```

Chạy tối đa 80 epoch cho mỗi student MFCC/log-mel. Đường dẫn dataset mặc định
được tính theo vị trí `train.py`, nên có thể gọi script từ thư mục khác. Không
cần sửa code để chọn dữ liệu, số epoch hoặc đặc trưng:

```powershell
# Kiểm tra dữ liệu/chia tập và xuất hình phân bố, không train
python -u baby-emotion/train.py --audit-only

# Thử nhanh luồng train/export, không được coi là model đạt chất lượng
python -u baby-emotion/train.py --quick

# Chạy thực, hoặc chỉ thử log-mel
python -u baby-emotion/train.py --epochs 80 --batch-size 32 --features mfcc logmel
python -u baby-emotion/train.py --features logmel --epochs 80

# Dữ liệu/output tùy chọn
python -u baby-emotion/train.py --data-dir "D:\data\baby-cry" --output-dir "D:\runs\smartcry"

# Ghi thêm TensorBoard event; chạy lệnh tensorboard trong terminal khác
python -u baby-emotion/train.py --tensorboard
tensorboard --logdir baby-emotion/output_v3_4class

python baby-emotion/train.py --help
```

Mỗi run có thư mục timestamp riêng dưới `baby-emotion/output_v3_4class/`.
Console và `train.log` ghi các giai đoạn, thiết bị, model, epoch, train/validation
F1, loss, số dự đoán từng lớp và lần cập nhật checkpoint. `*_history.csv` ghi
thêm recall từng lớp, learning rate và thời gian mỗi epoch. Lỗi/interruption có
trạng thái trong `summary.json`; checkpoint/CSV đã ghi được giữ lại.

Sau train, đọc `REPORT.md` và các hình trong `plots/`:

| File/nhóm file | Nội dung |
| --- | --- |
| `data_distribution.png`, `split_distribution.png` | Dữ liệu trước/sau lọc, nhóm nguồn và phân bố train/val/test |
| `training_student_*.png` | Train/val macro-F1, hard-label CE, training loss, learning rate |
| `recall_student_*.png` | Train/val recall riêng từng lớp qua epoch |
| `confusion_*.png` | Confusion matrix dạng số lượng và chuẩn hóa |
| `per_class_*.png` | Precision, recall, F1 từng lớp |
| `curves_*.png` | Precision–recall/AP và ROC/AUC one-vs-rest trên test |
| `model_comparison.png` | So sánh các định dạng model đã được chọn trên test |

`test_predictions_*.csv` chứa file, nhãn thật/dự đoán, xác suất và đúng/sai;
`misclassified_*.csv` lọc riêng mẫu sai để nghe/kiểm tra nhãn.
`classification_report_*.csv`, `validation_candidates.csv` và `metrics.json`
lưu kết quả số. Đầu ra test không dùng để chọn ứng viên.

ZIP được lưu dưới `output_v3_4class/exports/`; dùng `--no-zip` nếu chỉ cần thư
mục artifact. `--cpu` ép CPU. Để so sánh seed trên cùng split, dùng
`--seed 123 --split-manifest ".../clean_split_manifest.csv"`. Tùy chọn
`--teacher` và `--distill` cần dependency teacher; `--distill` tự bật teacher.

Các ngưỡng chất lượng và DSP giữ nguyên như pipeline bốn lớp bên dưới. Script
không tự cài thư viện, sửa dataset hoặc flash ESP32. Đầu ra `--quick` luôn có
cờ không đủ điều kiện phát hành; kết quả train thật phải được đánh giá riêng.

Thứ tự cố định khi export:

| Index | Nhãn | Các mã nguồn được coi là cùng cụm |
| --- | --- | --- |
| 0 | `belly_pain` | `bp`, `bu` |
| 1 | `hungry` | `hu` |
| 2 | `lonely_scared` | `lo`, `sc` |
| 3 | `tired_discomfort` | `ti`, `dc`, `ch` |

Đây là quy ước gộp nhãn của dự án, căn cứ vào thư mục hiện tại. Cần giữ quy ước
này nhất quán khi đánh giá, hiển thị trên app và phát cảnh báo. Các file có mã
nguồn đã biết nhưng trái với thư mục sẽ được đưa vào báo cáo xung đột. File trùng
khác nhãn chỉ được giải quyết khi mã nguồn xác định được một cụm duy nhất.

## Chạy lần đầu

1. Dùng Python 3.10–3.12 hoặc Colab; cài các dependency ở cell đầu hoặc
   `pip install -r baby-emotion/requirements.txt` từ repo root.
   Nếu kernel đã import TensorFlow/Keras trước khi cài các phiên bản này, restart
   kernel/runtime rồi chạy lại từ cell cấu hình.
2. Sửa `DATASET_DIR_OVERRIDE` nếu notebook không tìm được dữ liệu. Thư mục phải
   có đúng bốn thư mục con như bảng trên.
3. Giữ `QUICK_MODE=False`, `RUN_TEACHER=False`, `RUN_DISTILLATION=False` cho
   lần huấn luyện thực đầu tiên. Chạy toàn bộ cell từ trên xuống.
4. Đọc `class_audit.csv`, `data_manifest.csv`, `clean_split_manifest.csv` trước
   khi diễn giải kết quả. File lỗi decode/âm thanh quá ngắn/gần im lặng được ghi
   lý do loại bỏ. Gói `imageio-ffmpeg` cung cấp bộ giải mã `.3gp/.m4a` và đường
   dự phòng cho các file librosa không đọc được, không phụ thuộc FFmpeg hệ thống.
5. Đọc `candidate_results.json`, các file `*_history.csv`, `metrics.json` và
   `deployment_status.json` trong thư mục run mới dưới `output_v3_4class/`.

Mặc định notebook so sánh hai DS-CNN nhỏ: MFCC và log-mel 40 bins. Mỗi batch có
số mẫu bằng nhau cho bốn lớp; trong mỗi lớp lấy nguồn ghi âm với xác suất bằng
nhau. Student được augmentation trong khi train, không cộng thêm class weight.
Checkpoint ưu tiên validation macro-F1, dùng hard-label CE khi F1 bằng nhau,
và có thời gian khởi động trước early stopping. Train/validation recall và số
dự đoán từng lớp được ghi mỗi epoch để phân biệt overfit với sụp về một nhãn.

Test chỉ được chạy sau khi đã chọn model bằng validation. F1 của bài toán bốn
lớp không so sánh trực tiếp với F1 bảy lớp trước đây. Không có cam kết F1 tăng
cho đến khi đã huấn luyện và đánh giá bằng dữ liệu thật.

## Thứ tự tối ưu nên thực hiện

1. **Baseline bốn lớp:** chạy MFCC và log-mel mặc định; so sánh macro-F1 và recall
   từng lớp, không chọn theo accuracy khi Hungry chiếm đa số.
2. **Xác nhận độ ổn định:** kiểm tra ít nhất ba seed hoặc các fold phát triển,
   giữ nguyên final test bên ngoài quá trình chọn cấu hình. Notebook hiện tại
   chỉ chạy một group split; chưa tự thực hiện cross-validation. Đặt
   `SPLIT_MANIFEST_OVERRIDE` trỏ tới `clean_split_manifest.csv` đã lưu khi so sánh
   seed train. `CFG.SPLIT_SEED` được tách riêng khỏi `SEED` huấn luyện.
3. **Dữ liệu:** nghe và kiểm tra nguồn của file xung đột; bổ sung bản ghi độc lập
   cho lớp ít. Copy/augmentation không tăng số nguồn độc lập. `source_group`
   từ UUID/tên file là heuristic; cung cấp CSV `relative_path,source_group` qua
   `SOURCE_GROUPS_OVERRIDE` khi có ID recording/trẻ đã xác minh.
4. **Teacher/KD:** chỉ sau khi student học được nhiều lớp, bật hai cờ tùy chọn
   để so sánh. Cài thêm `torch>=2.6`, `torchvision>=0.21`, `torchaudio>=2.6`,
   `onnx>=1.15`, `onnxscript>=0.1` với các phiên bản torch cùng bộ tương thích.
   Baseline không KD luôn được giữ trong danh sách ứng viên. Có thể thử teacher
   pretrained âm thanh như YAMNet trong một thí nghiệm tiếp theo trên cùng split.
5. **Loss/sampling:** nếu batch cân bằng học không ổn, thực hiện thí nghiệm riêng
   với lấy mẫu tự nhiên + weighted CE. Không chồng nhiều cơ chế bù lệch lớp khi
   chưa biết tác dụng của từng cơ chế. Focal loss chưa phải lựa chọn đầu tiên
   khi nhãn còn nhiễu.

## Audit đã kiểm tra tại workspace

Audit ngày 30/10/2026 giữ 619 file sau lọc bản trùng/augmentation và xử lý xung
đột theo quy ước nhãn. Bộ giải mã dự phòng đã đọc được 12 file `.3gp/.m4a` mà
môi trường ban đầu không đọc được. Không sửa hoặc xóa file dataset.

| Nhãn | File giữ lại | Train | Validation | Test |
| --- | ---: | ---: | ---: | ---: |
| `belly_pain` | 99 | 58 | 22 | 19 |
| `hungry` | 382 | 225 | 78 | 79 |
| `lonely_scared` | 43 | 26 | 11 | 6 |
| `tired_discomfort` | 95 | 61 | 13 | 21 |

Số liệu này thuộc snapshot dataset hiện tại và cấu hình split mặc định. Có 417
file giữ lại dựa trên mã tên file để giải quyết xung đột: vẫn cần kiểm tra nguồn
nhãn/nghe mẫu, không coi bước lọc tự động là xác minh đúng nhãn. Lonely/scared
chỉ có 14 nhóm nguồn theo heuristic, nên độ ổn định trên nguồn mới vẫn là ưu tiên.

Đã qua kiểm tra cấu trúc notebook, tên biến, audit/chia tập thật và smoke test
hai student từ fit đến reload/export float32/int8, báo cáo, batch cân bằng,
điều kiện export và fixture PCM/features. Smoke test dùng dữ liệu giả, không
phải F1 của dataset thật. Chưa chạy full training, teacher/KD hoặc kiểm thử ESP32.

## Điều kiện export và ESP32

Các ngưỡng validation ban đầu: macro-F1 ít nhất 0,45 và vượt majority baseline
0,02; recall mỗi lớp ít nhất 0,10; dự đoán được cả bốn lớp. Int8 không được giảm
macro-F1 quá 0,03 so với float TFLite và phải nằm trong ngân sách flash. Đây là
ngưỡng sàng lọc thí nghiệm có thể cấu hình, không phải chuẩn chất lượng sản phẩm.

Run không đạt vẫn lưu TFLite để phân tích, nhưng không sinh header C. Smoke run
luôn không đủ điều kiện phát hành. Các artifact bảy lớp hiện tại không bị ghi đè.

Trước khi tích hợp, cập nhật đồng bộ model, enum bốn lớp, alarm mapping và frontend
trong firmware. `student_preprocessing_config.json` mô tả toàn bộ thông số DSP và
thống kê chuẩn hóa của model được chọn. Dùng `frontend_reference.pcm` cùng
`frontend_reference_features.npy` để so khớp Python/C++; sau đó đo RAM/arena và
độ trễ TFLite Micro trên phần cứng. Notebook không tự sửa hoặc flash ESP32.

## Kiểm tra notebook

Từ repo root, dùng cùng môi trường dependency của notebook:

```powershell
python baby-emotion/tools/validate_notebook.py --mode static
python baby-emotion/tools/validate_notebook.py --mode audit
python baby-emotion/tools/validate_notebook.py --mode smoke
```

`audit` chạy lọc dữ liệu thật và chia tập, không train. `smoke` sinh âm thanh giả
để chạy fit hai ứng viên, reload checkpoint, export float/int8, tạo báo cáo và
kiểm tra batch cân bằng, điều kiện export cùng fixture frontend. Kết quả smoke
không đo chất lượng nhận diện tiếng khóc của trẻ. Artifact kiểm thử nằm riêng dưới
`.venv/emotion-validation-work/`.

Kiểm tra riêng script CLI và các artifact bổ sung:

```powershell
python baby-emotion/tools/validate_train.py --mode audit
python baby-emotion/tools/validate_train.py --mode smoke
```

Smoke script dùng waveform tổng hợp và kiểm tra CLI, log, hai student,
TensorBoard, export/reload, các PNG/CSV/report, ZIP và reuse split. Artifact
kiểm thử nằm dưới `.venv/emotion-script-validation/`; F1 của âm thanh tổng hợp
không đại diện chất lượng trên dữ liệu trẻ em thật.
