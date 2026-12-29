# Device Profile Simulator — iPhone

Ứng dụng SwiftUI mô phỏng hồ sơ thiết bị bên trong chính app. App đọc thông tin của chính iPhone đang cài và dùng làm profile mặc định. Người dùng có thể chọn profile mẫu, chỉnh các trường và sao chép JSON để dùng trong test.

## Mở bằng Xcode

1. Giải nén ZIP trên Mac.
2. Mở `DeviceProfileSimulator.xcodeproj` bằng Xcode 15 trở lên.
3. Chọn target `DeviceProfileSimulator` → **Signing & Capabilities** → chọn Apple Developer Team của bạn.
4. Đổi Bundle Identifier nếu cần, ví dụ `com.tenban.DeviceProfileSimulator`.
5. Chọn iPhone Simulator hoặc iPhone đã kết nối, rồi bấm **Run**.

## Lấy file IPA từ GitHub (không cần Mac)

1. Mở tab **Actions** → **Build IPA** → **Run workflow** (workflow cũng tự chạy khi mã nguồn thay đổi).
2. Khi chạy xong, mở mục **Releases** và tải `DeviceProfileSimulator.ipa`.
3. IPA chỉ được ký ad-hoc: cần ký lại bằng Apple ID/chứng chỉ của bạn, hoặc cài qua AppSync trên máy đã jailbreak. Yêu cầu iOS 16 trở lên.

## Bản .deb cho máy jailbreak (Dopamine, rootless)

Tải file .deb trong **Releases**, mở bằng Sileo để cài. Trong app, điền mục **Sửa thông tin hiển thị** rồi bấm **Áp dụng**. Gỡ gói hoặc bấm **Trả về thông tin thật** là trở lại như cũ.

## Tab Packages

- Trên máy jailbreak (bản .deb): đọc package đã cài, bản cập nhật và repo thật từ dpkg/apt; tìm, lọc, xem chi tiết và gom vào queue.
- Cài, cập nhật và gỡ mở qua Sileo; app chỉ đọc, không ghi vào cơ sở dữ liệu package.
- Bản IPA: dùng danh sách mẫu và mô phỏng việc cài.

## Giới hạn

- Bản IPA chỉ đọc thông tin máy và mô phỏng dữ liệu trong chính app.
- Bản .deb chỉ đổi chữ hiển thị (tên thiết bị, tên dòng máy, tên và phiên bản iOS) trong Cài đặt → Giới thiệu. Không đổi số kiểu máy, số sê-ri, IMEI hay dữ liệu hệ thống.
- Vendor UUID tùy chỉnh (khóa VendorUUID trong com.example.devicetool.plist) chỉ có tác dụng trong chính app này, không ảnh hưởng app khác.
- Có thể chọn từng app để app đó đọc thấy tên thiết bị, tên iOS và phiên bản đã sửa (qua UIDevice). Dòng máy, mã máy và Vendor UUID không đổi trong app khác.
