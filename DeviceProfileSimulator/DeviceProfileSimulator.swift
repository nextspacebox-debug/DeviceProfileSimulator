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

    static let currentDeviceID = "current-device"

    /// Hồ sơ lấy từ chính thiết bị đang chạy app.
    @MainActor
    static func current() -> DeviceProfile {
        DeviceProfile(
            id: currentDeviceID,
            name: UIDevice.current.name,
            systemVersion: UIDevice.current.systemVersion,
            model: UIDevice.current.model,
            machine: DeviceInfo.machine,
            vendorUUID: UIDevice.current.identifierForVendor?.uuidString ?? ""
        )
    }

    @MainActor
    static func profile(withID id: String) -> DeviceProfile {
        testProfiles.first(where: { $0.id == id }) ?? current()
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

/// Đọc thông tin thật của thiết bị bằng API công khai của iOS.
enum DeviceInfo {
    struct Item: Identifiable {
        let title: String
        let value: String
        var id: String { title }
    }

    static var machine: String {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? "Simulator"
        #else
        return sysctlString("hw.machine") ?? "Không rõ"
        #endif
    }

    @MainActor
    static var marketingName: String {
        marketingNames[machine] ?? UIDevice.current.model
    }

    @MainActor
    static func items() -> [Item] {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let screen = UIScreen.main.nativeBounds
        let memory = ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory)

        return [
            Item(title: "Tên thiết bị", value: device.name),
            Item(title: "Dòng máy", value: marketingName),
            Item(title: "Mã máy", value: machine),
            Item(title: "Phiên bản", value: "\(device.systemName) \(device.systemVersion)"),
            Item(title: "Số build", value: sysctlString("kern.osversion") ?? "Không rõ"),
            Item(title: "Vendor UUID", value: device.identifierForVendor?.uuidString ?? "Không rõ"),
            Item(title: "Pin", value: batteryText(device)),
            Item(title: "Bộ nhớ", value: storageText()),
            Item(title: "RAM", value: memory),
            Item(title: "Màn hình", value: "\(Int(screen.width)) × \(Int(screen.height))"),
            Item(title: "Ngôn ngữ", value: Locale.preferredLanguages.first ?? "Không rõ"),
            Item(title: "Múi giờ", value: TimeZone.current.identifier)
        ]
    }

    private static func sysctlString(_ key: String) -> String? {
        var size = 0
        guard sysctlbyname(key, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(key, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    @MainActor
    private static func batteryText(_ device: UIDevice) -> String {
        guard device.batteryLevel >= 0 else { return "Không rõ" }
        let percent = "\(Int((device.batteryLevel * 100).rounded()))%"
        switch device.batteryState {
        case .charging: return percent + " (đang sạc)"
        case .full: return percent + " (đầy)"
        default: return percent
        }
    }

    private static func storageText() -> String {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity,
              let free = values.volumeAvailableCapacityForImportantUsage else { return "Không rõ" }
        let freeText = ByteCountFormatter.string(fromByteCount: free, countStyle: .file)
        let totalText = ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file)
        return "Trống \(freeText) / \(totalText)"
    }

    private static let marketingNames: [String: String] = [
        "iPhone10,1": "iPhone 8", "iPhone10,4": "iPhone 8",
        "iPhone10,2": "iPhone 8 Plus", "iPhone10,5": "iPhone 8 Plus",
        "iPhone10,3": "iPhone X", "iPhone10,6": "iPhone X",
        "iPhone11,2": "iPhone XS", "iPhone11,4": "iPhone XS Max",
        "iPhone11,6": "iPhone XS Max", "iPhone11,8": "iPhone XR",
        "iPhone12,1": "iPhone 11", "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max", "iPhone12,8": "iPhone SE (thế hệ 2)",
        "iPhone13,1": "iPhone 12 mini", "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro", "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,2": "iPhone 13 Pro", "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,4": "iPhone 13 mini", "iPhone14,5": "iPhone 13",
        "iPhone14,6": "iPhone SE (thế hệ 3)", "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus", "iPhone15,2": "iPhone 14 Pro",
        "iPhone15,3": "iPhone 14 Pro Max", "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus", "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max", "iPhone17,1": "iPhone 16 Pro",
        "iPhone17,2": "iPhone 16 Pro Max", "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus", "iPhone17,5": "iPhone 16e",
        "iPhone18,1": "iPhone 17 Pro", "iPhone18,2": "iPhone 17 Pro Max",
        "iPhone18,3": "iPhone 17", "iPhone18,4": "iPhone Air"
    ]
}

/// Nội dung hiển thị thay thế trong Cài đặt → Giới thiệu. Ô trống nghĩa là giữ nguyên.
/// Chỉ có tác dụng với bản .deb, nơi tweak đi kèm đọc file này.
struct SettingsDisplay: Codable, Equatable {
    var deviceName = ""
    var modelName = ""
    var systemName = ""
    var systemVersion = ""
    /// Bundle ID các app được áp dụng. Để optional nhằm đọc được file cấu hình bản cũ.
    var apps: [String]?

    private static let folder = URL(fileURLWithPath: "/var/jb/var/mobile/Library/Preferences", isDirectory: true)
    /// Ghi ở cả hai nơi, phòng khi Cài đặt không đọc được thư mục jailbreak.
    private static let files = [
        folder.appendingPathComponent("com.binhgold.deviceprofile.display.plist"),
        URL(fileURLWithPath: "/var/mobile/Library/Preferences/com.binhgold.deviceprofile.display.plist")
    ]

    static var isSupported: Bool {
        FileManager.default.isWritableFile(atPath: folder.path)
    }

    static func load() -> SettingsDisplay {
        for file in files {
            if let data = try? Data(contentsOf: file),
               let saved = try? PropertyListDecoder().decode(SettingsDisplay.self, from: data) {
                return saved
            }
        }
        return SettingsDisplay()
    }

    func save() throws {
        let data = try PropertyListEncoder().encode(self)
        try data.write(to: Self.files[0], options: .atomic)
        try? data.write(to: Self.files[1], options: .atomic)
    }

    static func reset() throws {
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }

    /// Đóng app Cài đặt để lần mở sau nạp lại thông tin.
    static func closeSettingsApp() {
        let arguments: [UnsafeMutablePointer<CChar>?] = [strdup("killall"), strdup("Preferences"), nil]
        defer { arguments.forEach { free($0) } }
        var pid: pid_t = 0
        if posix_spawn(&pid, "/var/jb/usr/bin/killall", nil, nil, arguments, nil) == 0 {
            var status: Int32 = 0
            waitpid(pid, &status, 0)
        }
    }

    /// Trạng thái do tweak ghi lại khi chạy trong Cài đặt.
    static func tweakStatus() -> String {
        func plist(_ path: String) -> [String: Any]? {
            guard let data = FileManager.default.contents(atPath: path) else { return nil }
            return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        }
        let name = "com.binhgold.deviceprofile.status.plist"
        let candidates = [
            plist("/var/jb/var/mobile/Library/Preferences/" + name),
            plist("/var/mobile/Library/Preferences/" + name),
            plist("/var/mobile/Library/Preferences/com.apple.Preferences.plist")?["DeviceProfileStatus"] as? [String: Any]
        ]
        let latest = candidates
            .compactMap { $0 }
            .max { ($0["updatedAt"] as? Date ?? .distantPast) < ($1["updatedAt"] as? Date ?? .distantPast) }
        guard let latest, let date = latest["updatedAt"] as? Date else {
            return "Tweak chưa chạy trong Cài đặt"
        }
        let config = latest["configFound"] as? Bool == true ? "có" : "không"
        let about = latest["aboutOpened"] as? Bool == true ? "đã mở" : "chưa mở"
        let changes = latest["changes"] as? Int ?? 0
        return """
        Tweak đã chạy lúc \(date.formatted(date: .omitted, time: .standard))
        Đọc được cấu hình: \(config)
        Trang Giới thiệu: \(about)
        Số lần đổi chữ: \(changes)
        """
    }
}

/// Tạo thông tin hiển thị ngẫu nhiên nhưng hợp lý với nhau.
enum RandomDisplay {
    private static let owners = [
        "An", "Bảo", "Chi", "Dũng", "Giang", "Hà", "Khánh", "Lan", "Linh", "Long",
        "Mai", "Minh", "Nam", "Ngọc", "Phúc", "Quân", "Sơn", "Thảo", "Trang", "Tú"
    ]

    private static let versions = [
        "16.0", "16.1", "16.2", "16.3", "16.3.1", "16.4", "16.4.1", "16.5", "16.5.1", "16.6", "16.6.1",
        "17.0", "17.0.3", "17.1", "17.1.1", "17.1.2", "17.2", "17.2.1", "17.3", "17.3.1", "17.4", "17.4.1",
        "17.5", "17.5.1", "17.6", "17.6.1", "18.0", "18.0.1", "18.1", "18.1.1", "18.2", "18.2.1",
        "18.3", "18.3.1", "18.3.2", "18.4", "18.4.1", "18.5"
    ]

    /// Các dòng máy và iOS thấp nhất của chúng.
    private static let models: [(name: String, minimum: String)] = [
        ("iPhone XR", "16.0"), ("iPhone XS", "16.0"), ("iPhone XS Max", "16.0"),
        ("iPhone 11", "16.0"), ("iPhone 11 Pro", "16.0"), ("iPhone 11 Pro Max", "16.0"),
        ("iPhone 12 mini", "16.0"), ("iPhone 12", "16.0"), ("iPhone 12 Pro", "16.0"), ("iPhone 12 Pro Max", "16.0"),
        ("iPhone 13 mini", "16.0"), ("iPhone 13", "16.0"), ("iPhone 13 Pro", "16.0"), ("iPhone 13 Pro Max", "16.0"),
        ("iPhone 14", "16.0"), ("iPhone 14 Plus", "16.0"), ("iPhone 14 Pro", "16.0"), ("iPhone 14 Pro Max", "16.0"),
        ("iPhone 15", "17.0"), ("iPhone 15 Plus", "17.0"), ("iPhone 15 Pro", "17.0"), ("iPhone 15 Pro Max", "17.0"),
        ("iPhone 16", "18.0"), ("iPhone 16 Plus", "18.0"), ("iPhone 16 Pro", "18.0"), ("iPhone 16 Pro Max", "18.0")
    ]

    private static func isAtMost(_ version: String, _ limit: String) -> Bool {
        version.compare(limit, options: .numeric) != .orderedDescending
    }

    /// Phiên bản không vượt quá iOS thật để app khác không gọi tính năng máy chưa có.
    static func fill(_ display: SettingsDisplay, realVersion: String) -> SettingsDisplay {
        var result = display
        let version = versions
            .filter { isAtMost($0, realVersion) && $0 != realVersion && $0 != display.systemVersion }
            .randomElement() ?? realVersion
        result.systemVersion = version
        result.modelName = models
            .filter { isAtMost($0.minimum, version) && $0.name != display.modelName }
            .randomElement()?.name ?? display.modelName
        result.deviceName = owners
            .map { "iPhone của \($0)" }
            .filter { $0 != display.deviceName }
            .randomElement() ?? display.deviceName
        return result
    }
}

struct InstalledApp: Identifiable {
    let id: String
    let name: String

    /// Danh sách app người dùng đã cài (chỉ đọc được ở bản .deb).
    static func all() -> [InstalledApp] {
        func call(_ object: NSObject, _ name: String) -> Any? {
            let selector = NSSelectorFromString(name)
            guard object.responds(to: selector) else { return nil }
            return object.perform(selector)?.takeUnretainedValue()
        }
        let defaultWorkspace = NSSelectorFromString("defaultWorkspace")
        guard let type = NSClassFromString("LSApplicationWorkspace") as? NSObject.Type,
              type.responds(to: defaultWorkspace),
              let workspace = type.perform(defaultWorkspace)?.takeUnretainedValue() as? NSObject,
              let proxies = call(workspace, "allInstalledApplications") as? [NSObject] else { return [] }
        return proxies.compactMap { proxy in
            guard let id = call(proxy, "applicationIdentifier") as? String,
                  !id.hasPrefix("com.apple."),
                  id != Bundle.main.bundleIdentifier else { return nil }
            return InstalledApp(id: id, name: call(proxy, "localizedName") as? String ?? id)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

struct AppPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: [String]?
    @State private var installed: [InstalledApp] = []
    @State private var newID = ""

    private var rows: [InstalledApp] {
        let known = Set(installed.map(\.id))
        let extra = (selection ?? []).filter { !known.contains($0) }
        return extra.map { InstalledApp(id: $0, name: $0) } + installed
    }

    private func isSelected(_ id: String) -> Binding<Bool> {
        Binding(
            get: { (selection ?? []).contains(id) },
            set: { isOn in
                var ids = (selection ?? []).filter { $0 != id }
                if isOn { ids.append(id) }
                selection = ids
            }
        )
    }

    private func addID() {
        let id = newID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return }
        isSelected(id).wrappedValue = true
        newID = ""
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Thêm bằng bundle ID") {
                    TextField("com.example.app", text: $newID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Thêm", action: addID)
                }
                Section {
                    ForEach(rows) { app in
                        Toggle(isOn: isSelected(app.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name)
                                Text(app.id)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("App đã cài")
                } footer: {
                    Text("App được chọn sẽ đọc thấy tên thiết bị, tên iOS và phiên bản bạn đã sửa. Đóng hẳn app đó rồi mở lại sau khi áp dụng.")
                }
            }
            .navigationTitle("Chọn app")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
            .onAppear { installed = InstalledApp.all() }
        }
    }
}

/// Vendor UUID tùy chỉnh mà tweak trả về trong chính app này.
enum VendorOverride {
    private static let file = URL(fileURLWithPath: "/var/jb/var/mobile/Library/Preferences/com.example.devicetool.plist")

    struct InvalidUUID: LocalizedError {
        var errorDescription: String? { "Vendor UUID không đúng định dạng." }
    }

    private static func config() -> [String: Any] {
        guard let data = try? Data(contentsOf: file),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return [:] }
        return plist as? [String: Any] ?? [:]
    }

    static func load() -> String {
        config()["VendorUUID"] as? String ?? ""
    }

    static func validate(_ text: String) throws {
        if !text.isEmpty && UUID(uuidString: text) == nil { throw InvalidUUID() }
    }

    static func save(_ text: String) throws {
        try validate(text)
        var values = config()
        if text.isEmpty && values["VendorUUID"] == nil { return }
        values["VendorUUID"] = text.isEmpty ? nil : text
        values["Machine"] = DeviceInfo.machine
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        try data.write(to: file, options: .atomic)
    }
}

@main
struct DeviceProfileSimulatorApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// Ô nhập có nhãn luôn hiển thị, kể cả khi đã có nội dung.
private struct ProfileField: View {
    let title: String
    var placeholder: String?
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(placeholder ?? title, text: $text)
                .accessibilityLabel(title)
        }
    }
}

@MainActor
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("selectedProfileID") private var selectedProfileID = DeviceProfile.currentDeviceID
    @State private var deviceItems: [DeviceInfo.Item] = []
    @State private var display = SettingsDisplay.load()
    @State private var vendorUUID = VendorOverride.load()
    @State private var tweakStatus = ""
    @State private var showAppPicker = false
    @State private var didLoadProfile = false
    @State private var displayMessage = ""
    @State private var showDisplayMessage = false
    @State private var profile = DeviceProfile.defaults
    @State private var showSavedMessage = false

    private var selectedProfile: DeviceProfile {
        DeviceProfile.profile(withID: selectedProfileID)
    }

    private func applyDisplay() {
        do {
            let uuid = vendorUUID.trimmingCharacters(in: .whitespacesAndNewlines)
            try VendorOverride.validate(uuid)
            try display.save()
            try VendorOverride.save(uuid)
            deviceItems = DeviceInfo.items()
            SettingsDisplay.closeSettingsApp()
            displayMessage = "Mở Cài đặt → Cài đặt chung → Giới thiệu để xem. App đã chọn: đóng hẳn rồi mở lại."
        } catch {
            displayMessage = "Không lưu được: \(error.localizedDescription)"
        }
        showDisplayMessage = true
    }

    private func resetDisplay() {
        do {
            try SettingsDisplay.reset()
            display = SettingsDisplay()
            try VendorOverride.save("")
            vendorUUID = ""
            deviceItems = DeviceInfo.items()
            SettingsDisplay.closeSettingsApp()
            displayMessage = "Cài đặt sẽ hiện lại thông tin thật."
        } catch {
            displayMessage = "Không khôi phục được: \(error.localizedDescription)"
        }
        showDisplayMessage = true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(deviceItems) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(item.value)
                                .textSelection(.enabled)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Thông tin máy này")
                } footer: {
                    Text("Đọc trực tiếp từ iPhone đang cài app. Từ iOS 16, hệ thống chỉ trả về tên chung như “iPhone” thay cho tên bạn đặt.")
                }

                Section {
                    Button {
                        display = RandomDisplay.fill(display, realVersion: UIDevice.current.systemVersion)
                    } label: {
                        Label("Điền ngẫu nhiên", systemImage: "dice")
                    }
                    ProfileField(title: "Tên thiết bị", placeholder: UIDevice.current.name, text: $display.deviceName)
                    ProfileField(title: "Tên dòng máy", placeholder: DeviceInfo.marketingName, text: $display.modelName)
                    ProfileField(title: "Tên iOS", placeholder: "iOS", text: $display.systemName)
                    ProfileField(title: "Phiên bản", placeholder: UIDevice.current.systemVersion, text: $display.systemVersion)
                    ProfileField(title: "Vendor UUID (chỉ trong app này)", placeholder: "Dùng UUID thật", text: $vendorUUID)
                        .textInputAutocapitalization(.characters)
                    Button("Chọn app khác được áp dụng (\(display.apps?.count ?? 0))") {
                        showAppPicker = true
                    }
                    Button("Áp dụng", action: applyDisplay)
                    Button("Trả về thông tin thật", role: .destructive, action: resetDisplay)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Trạng thái tweak")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(tweakStatus)
                            .font(.footnote)
                    }
                } header: {
                    Text("Sửa thông tin hiển thị")
                } footer: {
                    Text(SettingsDisplay.isSupported
                         ? "Để trống ô nào thì ô đó giữ nguyên. Tên dòng máy chỉ đổi trong Cài đặt; tên thiết bị, tên iOS và phiên bản đổi cả trong app bạn chọn. Dữ liệu gốc của máy giữ nguyên."
                         : "Cần cài bản .deb trên máy đã jailbreak để dùng phần này.")
                }
                .autocorrectionDisabled()
                .disabled(!SettingsDisplay.isSupported)

                Section {
                    Picker("Hồ sơ thử nghiệm", selection: $selectedProfileID) {
                        Text("Máy này").tag(DeviceProfile.currentDeviceID)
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
                    Text("Ứng dụng không thay đổi định danh thật của iPhone.")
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
                // Giữ nội dung đang sửa khi chuyển qua lại giữa các tab.
                if !didLoadProfile {
                    profile = selectedProfile
                    didLoadProfile = true
                }
                deviceItems = DeviceInfo.items()
                tweakStatus = SettingsDisplay.tweakStatus()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    deviceItems = DeviceInfo.items()
                    tweakStatus = SettingsDisplay.tweakStatus()
                }
            }
            .sheet(isPresented: $showAppPicker) {
                AppPickerView(selection: $display.apps)
            }
            .alert("Thông tin hiển thị", isPresented: $showDisplayMessage) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(displayMessage)
            }
            .alert("Đã sao chép", isPresented: $showSavedMessage) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("JSON profile đã được sao chép vào clipboard.")
            }
        }
    }
}
