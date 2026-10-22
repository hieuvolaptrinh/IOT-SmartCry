# CrySense – sơ đồ và lộ trình, bản điều chỉnh 2

## Các tài sản đưa vào Canva

- `process-care-v2.png`: vòng xử lý từ thiết bị, phân tích ngữ cảnh, cảnh báo, kiểm tra, nhật ký đến hồ sơ từng bé.
- `architecture-principle-v2.png`: sơ đồ nguyên lý khối, I2S thu/phát, cảm biến I2C, nguồn pin và kết nối ứng dụng.
- `ai-two-stage-v2.png`: sơ đồ thuật toán AI hai tầng và nhánh bỏ qua khi chưa đủ cửa sổ Cry.
- `commercial-roadmap-v2.png`: kế hoạch thử nghiệm, lô sản xuất đầu và thương mại hóa trong 6 tháng.

Sơ đồ được vẽ xác định bằng Python/Pillow, không dùng mô hình tạo ảnh. Tệp gốc để dựng lại: `D:/IT/IOT-SmartCry/.canva_crysense/build/draw_revision.py`. Ảnh 3840 × 1720 px, đặt vào vùng nội dung của slide Canva; tiêu đề vẫn là chữ có thể chỉnh sửa trong Canva.

## Cơ sở nội dung

Các tính năng nhiệt độ/độ ẩm, phát hiện có khóc hay không, gợi ý lý do khóc, trạng thái cảm xúc, lịch bú và chăm sóc, thói quen, hồ sơ tính cách là tính năng hiện có theo xác nhận trực tiếp của chủ dự án trong phiên làm việc này. Hồ sơ tính cách được mô tả dựa trên lịch sử và quan sát của người chăm sóc; không khẳng định suy ra tính cách từ một đoạn âm thanh.

Các thông số kỹ thuật đọc từ mã trong dự án:

- `SmartCry-ESP32/main/audio.cpp`: I2S RX 16 kHz, SD GPIO11, BCLK GPIO13, WS GPIO12; I2S TX DIN GPIO14.
- `SmartCry-ESP32/main/inference.cpp`: cửa sổ tích lũy 80.000 mẫu, detector chạy trên cửa sổ 16.000 mẫu, ngưỡng Cry 0,70, tối thiểu 2 cửa sổ dương tính trong 5 cửa sổ (không cần liên tiếp), đầu vào detector 49 × 20 × 1, phân loại trạng thái 20 × 309 × 1, 7 nhãn và tensor INT8.
- `baby-emotion/output/student_preprocessing_config.json`: kiến trúc DS-CNN, 7 nhãn. Tác vụ phân loại cho ra nhãn bộ dữ liệu, không phải chẩn đoán y khoa.

Sơ đồ phần cứng là sơ đồ nguyên lý **khối**, không phải netlist PCB, không chỉ định chân I2C hay mạch sạc chưa được cung cấp. Chỉ số khoảng 90% Accuracy và F1 0,98 là số liệu nội bộ do nhóm cung cấp, không tự tạo thêm tập đo, ma trận nhầm lẫn hoặc thời gian đáp ứng.

## Lộ trình đề xuất

Tuần 1–2: 10 thiết bị nội bộ. Tuần 3–6: 20–30 gia đình, thời gian dùng thử 4 tuần. Tháng 2–3: lô thử mục tiêu 100 bộ. Tháng 4–6: đưa ra kinh doanh và kiểm tra đơn hàng trả phí. Đây là mục tiêu kế hoạch, không phải kết quả đã hoàn thành hoặc dự báo doanh thu được kiểm chứng.

## Thứ tự cuối sau khi bỏ trang

Xóa slide 7 (ngữ cảnh riêng) và slide 9 (demo riêng) theo xác nhận của người dùng. Giữ các nội dung ngữ cảnh trong sơ đồ 3/4/6 và app. Bộ cuối có 10 slide: bìa, thực trạng, quy trình chăm sóc, nguyên lý hệ thống, phần cứng, AI hai tầng, app, kết quả, giá trị/an toàn, lộ trình thương mại hóa.
