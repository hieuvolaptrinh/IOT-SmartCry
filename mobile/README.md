# ESP32 Setup

Ứng dụng Flutter prototype để thiết lập Wi‑Fi cho mạch ESP32. Phiên bản hiện
tại tập trung vào UI và dùng dữ liệu mô phỏng, chưa truy cập BLE thật.

## Kiến trúc MVVM

- `lib/config/app_config.dart`: cấu hình tập trung và UUID dự kiến.
- `lib/models`: model trạng thái thiết bị và Wi‑Fi.
- `lib/viewmodels`: trạng thái và logic mô phỏng.
- `lib/views`: pages và widgets giao diện Material 3.
- `lib/theme`: bảng màu và style giao diện.

Khi có firmware ESP32, thay phần mô phỏng trong ViewModel bằng BLE service; các
giá trị nhận diện BLE đã được gom tại `AppConfig`.
