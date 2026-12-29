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

## Giới hạn an toàn

App này không thay đổi `UIDevice`, không can thiệp vào app khác và không giả mạo định danh hệ thống. Nó chỉ đọc thông tin máy qua API công khai và tạo dữ liệu mô phỏng để kiểm thử giao diện, logic và luồng xử lý trong chính app của bạn.
