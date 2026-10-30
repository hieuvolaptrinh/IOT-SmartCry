# Tích hợp detector tiếng khóc trên ESP32-S3

Firmware mặc định chạy detector cry/non-cry. Classifier cảm xúc 7 lớp cũ chỉ bật
khi chọn `CONFIG_SMARTCRY_ENABLE_EMOTION`; chưa tích hợp model cảm xúc 4 cụm mới.

## Model và DSP phải đi cùng nhau

Model: `baby-cry-dection/output_v4_transfer/20261030T051258_000545Z/model_int8.tflite`.
Đây là YAMNet prefix4 với head mới, 56.912 bytes. Threshold 0,6 được chọn trên
int8 validation. Giữ thông báo nguồn pretrained trong `main/CRY_MODEL_NOTICE.md`.

- Audio mono PCM16, 16 kHz, mỗi cửa sổ đúng 16.000 mẫu.
- Periodic Hann 400 mẫu, trailing-zero FFT512, hop160, không center/pad biên.
- 98 frame × 64 HTK mel bins, 125–7500 Hz, magnitude spectrum.
- Natural log(mel + 0,001), không normalization; layout frame-major NHWC.
- Tensor int8 và quantization lấy từ TFLite; operator resolver có Conv2D,
  DepthwiseConv2D, Mean, FullyConnected, Logistic.

`main/cry_model_config.h`, `main/cry_preprocessing_config.json` và
`main/smartcry_model.tflite` được xuất đồng bộ bằng `tools/integrate_detector.py`.
Không chỉ thay file TFLite mà giữ frontend/threshold cũ.
`main/cry_integration.json` lưu hash và kết quả kiểm tra DSP C++ so với Python.
Kiểm tra trên máy tính không thay thế chạy TensorFlow Lite Micro trên mạch.

## Xử lý sự kiện

Thu âm chạy trong task riêng, priority 5, qua hàng đợi 16 block × 512 mẫu
(khoảng 512 ms). Hàng đợi có giới hạn: khi đầy, bỏ block mới và ghi log; số thứ
tự block và bộ đếm DMA overflow khiến inference reset cửa sổ không liên tục.
Không ghép các mẫu bị mất thành một giây âm thanh giả. Nếu xử lý chậm kéo dài,
phải đo và giảm latency; queue không giải quyết được throughput thiếu.

RX/TX dùng chung clock 16 kHz, slot 32-bit; PCM16 ra loa được chuyển sang 32-bit.
TX tự xóa DMA về silence khi idle. Cấu hình slot/clock theo
[tài liệu I2S của Espressif](https://docs.espressif.com/projects/esp-idf/en/v5.5/esp32s3/api-reference/peripherals/i2s.html).
INMP441 mặc định lấy left slot (L/R nối GND); chọn `SMARTCRY_MIC_RIGHT_SLOT`
khi L/R nối mức cao. Không thay đổi chân BCLK13/WS12/MIC11/AMP14.

2 cửa sổ được phân loại cry trong 3 cửa sổ gần nhất tạo một sự kiện báo khóc.
Chỉ tái kích hoạt sau 3 cửa sổ non-cry liên tiếp. Bỏ phần audio đang thu khi loa
nội bộ phát và giữ latch sự kiện, tránh tự nhận lại âm thanh báo của mạch.
Đánh dấu âm thanh tại thời điểm thu; bỏ thêm 250 ms sau khi loa ngừng để chờ
TX DMA và âm vang. Thời gian này là giá trị ban đầu cần đo thực tế.
Lỗi thu âm reset trạng thái. Audio 1 giây không overlap: thời gian phản ứng cần
đo thực tế, có thể bỏ sót tiếng khóc ngắn. Log `Sound=... score=... threshold=...`
cho từng cửa sổ, kèm thời gian xử lý; model hash, arena và heap được log khi khởi tạo.

`SMARTCRY_ENABLE_BATTERY` mặc định tắt để GPIO1 chưa đấu mạch phân áp không tạo
báo pin yếu giả. Bật lại trong menuconfig khi phần cứng đo pin đã được đấu đúng.

## Build

Đã chuẩn bị ESP-IDF 5.5.4 và toolchain cục bộ trong `.venv`. Từ gốc repository:

```powershell
& .\tools\build_esp32_recall.ps1
```

Build chỉ các component cần thiết; ESP-IDF được giới hạn 5.5.x và Docker dùng
5.5.4. `sdkconfig.defaults` lưu mặc định ESP32-S3, flash 2 MB, main stack 6 KiB,
PSRAM/emotion/battery tắt. File sdkconfig đã có ưu tiên hơn defaults; khi giữ
cấu hình cũ, kiểm tra lại các lựa chọn trong menuconfig.

Kiểm tra I/O trên host (giả lập driver, không giả lập tín hiệu điện):

```powershell
python tools/validate_firmware_audio.py --compiler .venv/firmware-validation/ziglang/zig.exe
```

Đã bỏ dependency esp-dsp không dùng, placeholder component TFLM rỗng và các
log/temp build cũ. Giữ managed components, SDK, binary, ELF/map, model và dữ
liệu huấn luyện vì còn cần cho build/debug/tái lập. Frontend YAMNet ghi thẳng
ra output thay cho buffer trung gian, giảm 25.088 bytes RAM tĩnh.

Artifact: `SmartCry-ESP32/build-recall/SmartCry-ESP32.bin`, bootloader,
partition table và `flasher_args.json` trong cùng cây build. Cần flash đủ thành
phần với offset đúng; không ghi app binary vào offset 0.

Với ESP-IDF đã cài riêng, mở IDF terminal trong thư mục `SmartCry-ESP32`:

```powershell
idf.py -B build-recall -D IDF_TARGET=esp32s3 build
# Chỉ chạy sau khi xác định đúng cổng ESP32:
idf.py -B build-recall -p COM_ESP32 flash monitor
```

`COM_ESP32` là placeholder, thay bằng cổng thật. Cổng COM7 quan sát được trong
phiên làm việc là modem Samsung, không phải ESP32; không flash cổng này.

## Trạng thái phần cứng và chất lượng

Người dùng xác nhận ESP32-S3 WROOM, chưa có suffix dung lượng flash/PSRAM.
Cấu hình hiện không bật PSRAM theo phỏng đoán. Allocator ưu tiên PSRAM nếu SDK
đã bật đúng loại, sau đó thử RAM nội. Arena đặt 192 KiB; phải kiểm tra allocation,
`arena_used_bytes`, bộ nhớ còn lại và thời gian inference trên board thật.
Nếu cần PSRAM, xác định mã module đầy đủ rồi chọn mode/dung lượng tương ứng.

Đây là tích hợp **thử nghiệm**: chưa đạt mục tiêu recall validation 95%, thiếu
độ phủ nguồn silence/laugh, chưa flash hay đo trên ESP32. Build thành công chỉ
chứng minh firmware biên dịch được. Số test 22/29 là từng cửa sổ trên tập nhỏ;
chưa có đánh giá quy tắc 2/3 trên luồng micro thực tế.
