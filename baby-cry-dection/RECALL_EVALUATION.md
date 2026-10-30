# Kết quả tối ưu nhận diện tiếng khóc — 30/10/2026

Model được tích hợp thử nghiệm: `output_v4_transfer/20261030T051258_000545Z`,
`yamnet_prefix4_yamnet_logmel`, checkpoint epoch 1, 34.817 parameters,
int8 56.912 bytes, threshold 0,6. Chọn theo F2 validation; không chọn bằng test.

## So sánh trên cùng split đã đóng băng

| Model | Bắt đúng / tổng cry test | Precision test | Recall test | F1 test | Báo nhầm / non-cry test |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline v3 log-mel | 16/29 | 72,73% | 55,17% | 62,75% | 6/38 |
| YAMNet prefix4 được chọn | 22/29 | 75,86% | 75,86% | 75,86% | 7/38 |

Recall tăng 20,69 điểm phần trăm, số bỏ sót giảm từ 13 xuống 7. Đây là kết quả
trên tập nhỏ đã được xem qua nhiều thí nghiệm phát triển, không phải benchmark
độc lập mới. Không suy ra độ chính xác thực tế là 95%.

## Đã thử những gì

- DS-CNN/Tiny CNN với MFCC và log-mel, hai seed, dropout/weight decay và cry
  loss cost lớn hơn: chưa vượt transfer model theo validation.
- Transfer từ YAMNet: prefix4 cho validation F2 0,85366, recall 28/30 = 93,33%,
  precision 63,64%, FPR 32,65%; prefix6 không tốt hơn.
- Bổ sung 479 bản ghi cry gốc từ các nhóm cảm xúc, giữ nguyên holdout. Test bắt
  24/29 nhưng báo nhầm 13/38, precision 64,86%; F2 validation thấp hơn. Không
  chọn chỉ vì thấy recall test cao hơn.
- Thử kết hợp hai classifier bằng OR trên validation: không tăng F2 tốt nhất;
  giữ một model để giảm RAM và chi phí tính toán.
- Float/int8 của model được chọn cho cùng quyết định trên tập test tại threshold
  0,6. Xem CSV và hình trong thư mục run để kiểm tra từng mẫu sai.

## Những giới hạn còn lại

Mục tiêu validation recall >= 95%, precision >= 50%, FPR <= 45% **chưa đạt**.
Validation không có silence; test không có silence/tiếng cười. Dữ liệu gốc chỉ
có một nguồn silence và hai nguồn tiếng cười nên không thể chia đủ ba tập nguồn
độc lập. Không bỏ `903 - Baby laugh`: đây là negative khó cần giữ và bổ sung.

Ưu tiên tiếp theo là ghi thêm tiếng khóc của nhiều trẻ và các negative tại vị trí
đặt micro: tiếng cười, nói chuyện, TV/nhạc, quạt, vật va đập, loa báo/lullaby.
Chia theo trẻ/phiên ghi trước khi cắt đoạn. Giữ một tập kiểm tra mới chưa dùng
để chọn cấu hình. Hard-negative mining chỉ lấy từ train hoặc tập thu thập riêng.

Firmware dùng xác nhận 2/3 cửa sổ và chờ 3 cửa sổ non-cry để tái kích hoạt.
Các số trong bảng là **phân loại từng cửa sổ**, chưa phải kết quả của quy tắc
theo thời gian. Cần thu âm liên tục để đo bỏ sót sự kiện, độ trễ và báo nhầm/giờ;
không chuyển FPR cửa sổ thành báo nhầm/giờ bằng phép nhân.

## Các file để xem

- `output_v4_transfer/20261030T051258_000545Z/REPORT.md`: kết quả được chọn.
- `plots/evaluation_int8.png`: confusion matrix và PR curve của run đó.
- `int8_validation_thresholds.csv`: trade-off recall/precision/FPR.
- `misclassified_int8.csv`: các file cần nghe lại và kiểm tra nhãn.
- `deployment_status.json`: lý do chưa đạt điều kiện triển khai.
- `../SmartCry-ESP32/main/cry_integration.json`: model hash, hợp đồng DSP,
  kết quả đối chiếu native và trạng thái hardware.
