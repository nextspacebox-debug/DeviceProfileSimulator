import SwiftUI
import UIKit

struct DeviceProfile: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var systemVersion: String
    var model: String
    var machine: String
    var vendorUUID: String

    static let defaults = DeviceProfile(
        id: "default",
        name: "iPhone",
        systemVersion: "16.6",
        model: "iPhone",
        machine: "iPhone14,2",
        vendorUUID: "12345678-1234-5678-1234-567890ABCDEF"
    )

    static let testProfiles = [
        defaults,
        DeviceProfile(id: "lab-a", name: "Lab iPhone A", systemVersion: "17.5", model: "iPhone", machine: "iPhone15,2", vendorUUID: "A0000000-0000-0000-0000-000000000001"),
        DeviceProfile(id: "lab-b", name: "Lab iPhone B", systemVersion: "18.1", model: "iPhone", machine: "iPhone16,1", vendorUUID: "B0000000-0000-0000-0000-000000000002")
    ]

    static func profile(withID id: String) -> DeviceProfile {
        testProfiles.first(where: { $0.id == id }) ?? defaults
    }

    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}

@main
struct DeviceProfileSimulatorApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

/// Ô nhập có nhãn luôn hiển thị, kể cả khi đã có nội dung.
private struct ProfileField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(title, text: $text)
        }
    }
}

struct ContentView: View {
    @AppStorage("selectedProfileID") private var selectedProfileID = DeviceProfile.defaults.id
    @State private var profile = DeviceProfile.defaults
    @State private var showSavedMessage = false

    private var selectedProfile: DeviceProfile {
        DeviceProfile.profile(withID: selectedProfileID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Hồ sơ thử nghiệm", selection: $selectedProfileID) {
                        ForEach(DeviceProfile.testProfiles) { item in
                            Text(item.name).tag(item.id)
                        }
                    }
                    .onChange(of: selectedProfileID) { newID in
                        profile = DeviceProfile.profile(withID: newID)
                    }
                } header: {
                    Text("Chọn profile")
                } footer: {
                    Text("Profile chỉ được dùng để mô phỏng dữ liệu bên trong ứng dụng này.")
                }

                Section("Thông tin mô phỏng") {
                    ProfileField(title: "Tên thiết bị", text: $profile.name)
                    ProfileField(title: "System version", text: $profile.systemVersion)
                        .autocorrectionDisabled()
                    ProfileField(title: "Model", text: $profile.model)
                        .autocorrectionDisabled()
                    ProfileField(title: "Machine", text: $profile.machine)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    ProfileField(title: "Vendor UUID", text: $profile.vendorUUID)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Preview profile", systemImage: "iphone.gen3")
                            .font(.headline)
                        Text(profile.json)
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 4)

                    Button {
                        UIPasteboard.general.string = profile.json
                        showSavedMessage = true
                    } label: {
                        Label("Sao chép JSON", systemImage: "doc.on.doc")
                    }
                } header: {
                    Text("Kết quả mô phỏng")
                }

                Section {
                    Button("Khôi phục profile đang chọn") {
                        profile = selectedProfile
                    }
                    .foregroundStyle(.red)
                } footer: {
                    Text("Ứng dụng không thay đổi định danh iPhone, không hook tiến trình khác và không vượt cơ chế bảo mật.")
                }
            }
            .navigationTitle("Device Profile")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "checkmark.shield")
                        .foregroundStyle(.green)
                        .accessibilityLabel("Chế độ mô phỏng an toàn")
                }
            }
            .onAppear {
                profile = selectedProfile
            }
            .alert("Đã sao chép", isPresented: $showSavedMessage) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("JSON profile đã được sao chép vào clipboard.")
            }
        }
    }
}
