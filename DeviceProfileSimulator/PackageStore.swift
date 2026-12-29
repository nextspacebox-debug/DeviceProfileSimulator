import SwiftUI
import UIKit

struct AptPackage: Identifiable, Equatable, Sendable {
    let id: String
    var name = ""
    var version = ""
    var summary = ""
    var details = ""
    var section = ""
    var author = ""
    var depends = ""
    var repo = ""
    var searchText = ""

    var icon: String {
        let key = section.lowercased()
        if key.contains("tweak") { return "wand.and.stars" }
        if key.contains("theme") || key.contains("icon") { return "paintpalette" }
        if key.contains("librar") || key.contains("develop") { return "books.vertical" }
        if key.contains("terminal") || key.contains("shell") { return "terminal" }
        if key.contains("app") { return "app" }
        if key.contains("network") { return "network" }
        return "shippingbox"
    }

    static let demoCatalog = [
        demo("device", "Device Profile", "1.0.0", "Hồ sơ thiết bị mô phỏng cho app test", "Local Lab"),
        demo("remote", "Remote", "2.3.1", "Điều khiển luồng test từ xa trong môi trường lab", "Local Lab"),
        demo("touch", "Touch", "1.5.0", "Bộ dữ liệu thao tác chạm mô phỏng", "Local Lab"),
        demo("automation", "iOSAutomate Demo", "0.9.2", "Kịch bản tự động hóa UI cho app thử nghiệm", "Test Repository"),
        demo("logger", "Test Logger", "1.2.4", "Ghi log các bước trong phiên kiểm thử", "Test Repository")
    ]

    private static func demo(_ id: String, _ name: String, _ version: String, _ summary: String, _ repo: String) -> AptPackage {
        AptPackage(id: id, name: name, version: version, summary: summary, section: "Demo", repo: repo,
                   searchText: "\(name) \(id) \(summary)".lowercased())
    }
}

struct AptRepo: Identifiable, Equatable, Sendable {
    let id: String
    var url = ""
    var packageCount = 0
}

struct AptSnapshot: Sendable {
    var isDemo = false
    var installed: [String: AptPackage] = [:]
    var all: [AptPackage] = []
    var updates = Set<String>()
    var repos: [AptRepo] = []
}

/// Chỉ đọc cơ sở dữ liệu của dpkg/apt, không ghi gì vào đó.
enum AptDatabase {
    private static let statusPaths = ["/var/jb/var/lib/dpkg/status", "/var/jb/Library/dpkg/status"]
    private static let listFolders = ["/var/jb/var/lib/apt/sileolists", "/var/jb/var/lib/apt/lists"]
    private static let sourceFolder = "/var/jb/etc/apt/sources.list.d"
    private static let wantedKeys: Set<String> = [
        "Package", "Name", "Version", "Section", "Author", "Maintainer", "Depends", "Description", "Status", "Architecture"
    ]

    static var statusDate: Date? {
        statusPaths.lazy
            .compactMap { try? FileManager.default.attributesOfItem(atPath: $0)[.modificationDate] as? Date }
            .first
    }

    static func load(demoInstalled: Set<String>) -> AptSnapshot {
        let files = FileManager.default
        guard let status = statusPaths.lazy.compactMap({ files.contents(atPath: $0) }).first else {
            return demoSnapshot(installedIDs: demoInstalled)
        }

        var snapshot = AptSnapshot()
        for package in parse(status, repo: "", installedOnly: true) {
            snapshot.installed[package.id] = package
        }

        var available: [String: AptPackage] = [:]
        var repos: [String: AptRepo] = [:]
        for (host, url) in sources() {
            repos[host] = AptRepo(id: host, url: url)
        }
        var seenFiles = Set<String>()
        for folder in listFolders {
            for file in (try? files.contentsOfDirectory(atPath: folder)) ?? [] {
                guard file.hasSuffix("Packages"), seenFiles.insert(file).inserted,
                      let host = file.split(separator: "_").first.map(String.init),
                      let data = files.contents(atPath: folder + "/" + file) else { continue }
                for package in parse(data, repo: host, installedOnly: false) {
                    if let known = available[package.id], compareVersions(known.version, package.version) >= 0 { continue }
                    available[package.id] = package
                }
            }
        }
        for package in available.values {
            repos[package.repo, default: AptRepo(id: package.repo)].packageCount += 1
        }

        var merged = available
        for (id, package) in snapshot.installed {
            guard let latest = available[id] else {
                merged[id] = package
                continue
            }
            if compareVersions(latest.version, package.version) > 0 { snapshot.updates.insert(id) }
        }
        snapshot.all = merged.values.sorted { $0.searchText < $1.searchText }
        snapshot.repos = repos.values.sorted { $0.id < $1.id }
        return snapshot
    }

    private static func demoSnapshot(installedIDs: Set<String>) -> AptSnapshot {
        var snapshot = AptSnapshot(isDemo: true, all: AptPackage.demoCatalog)
        var counts: [String: Int] = [:]
        for package in AptPackage.demoCatalog {
            counts[package.repo, default: 0] += 1
            if installedIDs.contains(package.id) { snapshot.installed[package.id] = package }
        }
        snapshot.repos = counts.map { AptRepo(id: $0.key, packageCount: $0.value) }.sorted { $0.id < $1.id }
        return snapshot
    }

    private static func sources() -> [(host: String, url: String)] {
        let files = FileManager.default
        var result: [(host: String, url: String)] = []
        for file in (try? files.contentsOfDirectory(atPath: sourceFolder)) ?? [] {
            guard file.hasSuffix(".sources") || file.hasSuffix(".list"),
                  let data = files.contents(atPath: sourceFolder + "/" + file) else { continue }
            for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
                guard line.hasPrefix("URIs:") || line.hasPrefix("deb ") else { continue }
                for word in line.split(separator: " ") where word.hasPrefix("http") {
                    if let host = URL(string: String(word))?.host { result.append((host, String(word))) }
                }
            }
        }
        return result
    }

    private static func parse(_ data: Data, repo: String, installedOnly: Bool) -> [AptPackage] {
        let text = String(decoding: data, as: UTF8.self)
        var result: [AptPackage] = []
        var fields: [String: String] = [:]
        var details = ""
        var inDescription = false

        func finish() {
            defer {
                fields.removeAll(keepingCapacity: true)
                details = ""
                inDescription = false
            }
            guard let id = fields["Package"], !id.isEmpty, !id.hasPrefix("gsc."), !id.hasPrefix("cy+") else { return }
            if installedOnly {
                guard fields["Status"]?.hasSuffix(" installed") == true else { return }
            } else {
                guard ["iphoneos-arm64", "all"].contains(fields["Architecture"] ?? "") else { return }
            }
            let name = fields["Name"] ?? id
            let summary = fields["Description"] ?? ""
            result.append(AptPackage(
                id: id, name: name, version: fields["Version"] ?? "", summary: summary, details: details,
                section: fields["Section"] ?? "", author: fields["Author"] ?? fields["Maintainer"] ?? "",
                depends: fields["Depends"] ?? "", repo: repo,
                searchText: "\(name) \(id) \(summary)".lowercased()
            ))
        }

        for line in text.utf8.split(separator: 10, omittingEmptySubsequences: false) {
            guard let first = line.first, first != 13 else {
                finish()
                continue
            }
            if first == 32 || first == 9 {
                if inDescription, details.utf8.count < 2000 {
                    let extra = String(Substring(line)).trimmingCharacters(in: .whitespacesAndNewlines)
                    details += (extra == "." ? "" : extra) + "\n"
                }
                continue
            }
            inDescription = false
            guard let colon = line.firstIndex(of: 58) else { continue }
            let key = String(Substring(line[..<colon]))
            guard wantedKeys.contains(key) else { continue }
            let value = String(Substring(line[line.index(after: colon)...]))
            fields[key] = value.trimmingCharacters(in: .whitespacesAndNewlines)
            inDescription = key == "Description"
        }
        finish()
        return result
    }

    /// So sánh phiên bản theo đúng quy tắc của dpkg.
    static func compareVersions(_ left: String, _ right: String) -> Int {
        func parts(_ version: String) -> (epoch: Int, upstream: [UInt8], revision: [UInt8]) {
            var rest = Substring(version)
            var epoch = 0
            var revision: [UInt8] = []
            if let colon = rest.firstIndex(of: ":") {
                epoch = Int(rest[..<colon]) ?? 0
                rest = rest[rest.index(after: colon)...]
            }
            if let dash = rest.lastIndex(of: "-") {
                revision = Array(rest[rest.index(after: dash)...].utf8)
                rest = rest[..<dash]
            }
            return (epoch, Array(rest.utf8), revision)
        }
        let a = parts(left)
        let b = parts(right)
        if a.epoch != b.epoch { return a.epoch < b.epoch ? -1 : 1 }
        let upstream = comparePart(a.upstream, b.upstream)
        return upstream != 0 ? upstream : comparePart(a.revision, b.revision)
    }

    private static func comparePart(_ a: [UInt8], _ b: [UInt8]) -> Int {
        func isDigit(_ text: [UInt8], _ index: Int) -> Bool {
            index < text.count && text[index] >= 48 && text[index] <= 57
        }
        func order(_ text: [UInt8], _ index: Int) -> Int {
            guard index < text.count, !isDigit(text, index) else { return 0 }
            let byte = text[index]
            if byte == 126 { return -1 }
            let isLetter = (byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122)
            return isLetter ? Int(byte) : Int(byte) + 256
        }
        var i = 0
        var j = 0
        while i < a.count || j < b.count {
            while (i < a.count && !isDigit(a, i)) || (j < b.count && !isDigit(b, j)) {
                let difference = order(a, i) - order(b, j)
                if difference != 0 { return difference }
                i += 1
                j += 1
            }
            while i < a.count && a[i] == 48 { i += 1 }
            while j < b.count && b[j] == 48 { j += 1 }
            var difference = 0
            while isDigit(a, i) && isDigit(b, j) {
                if difference == 0 { difference = Int(a[i]) - Int(b[j]) }
                i += 1
                j += 1
            }
            if isDigit(a, i) { return 1 }
            if isDigit(b, j) { return -1 }
            if difference != 0 { return difference }
        }
        return 0
    }
}

@MainActor
final class PackageStore: ObservableObject {
    @Published private(set) var snapshot = AptSnapshot()
    @Published private(set) var isLoading = false
    @Published var message: String?
    @Published private(set) var queue: [String] = UserDefaults.standard.stringArray(forKey: "packageQueue") ?? [] {
        didSet { UserDefaults.standard.set(queue, forKey: "packageQueue") }
    }
    private var loadedStatusDate: Date?
    private var hasLoaded = false

    var queuedPackages: [AptPackage] {
        let ids = Set(queue)
        return snapshot.all.filter { ids.contains($0.id) }
    }

    func isInstalled(_ package: AptPackage) -> Bool { snapshot.installed[package.id] != nil }
    func hasUpdate(_ package: AptPackage) -> Bool { snapshot.updates.contains(package.id) }
    func isQueued(_ package: AptPackage) -> Bool { queue.contains(package.id) }
    func canQueue(_ package: AptPackage) -> Bool { !isInstalled(package) || hasUpdate(package) }

    /// Tải lại khi dpkg vừa thay đổi, ví dụ sau khi quay về từ Sileo.
    func reloadIfNeeded() async {
        if !hasLoaded || AptDatabase.statusDate != loadedStatusDate { await reload() }
    }

    func reload() async {
        guard !isLoading else { return }
        isLoading = true
        loadedStatusDate = AptDatabase.statusDate
        let demoInstalled = Set(UserDefaults.standard.stringArray(forKey: "demoInstalled") ?? ["device", "remote"])
        snapshot = await Task.detached(priority: .userInitiated) {
            AptDatabase.load(demoInstalled: demoInstalled)
        }.value
        let known = Dictionary(uniqueKeysWithValues: snapshot.all.map { ($0.id, $0) })
        queue.removeAll { id in
            guard let package = known[id] else { return true }
            return !canQueue(package)
        }
        hasLoaded = true
        isLoading = false
    }

    func toggleQueue(_ package: AptPackage) {
        if isQueued(package) {
            queue.removeAll { $0 == package.id }
        } else if canQueue(package) {
            queue.append(package.id)
        }
    }

    func removeFromQueue(_ ids: [String]) {
        queue.removeAll { ids.contains($0) }
    }

    func setDemoInstalled(_ ids: [String], _ installed: Bool) async {
        guard snapshot.isDemo else { return }
        var current = Set(snapshot.installed.keys)
        if installed { current.formUnion(ids) } else { current.subtract(ids) }
        UserDefaults.standard.set(Array(current), forKey: "demoInstalled")
        await reload()
    }

    func openInSileo(_ package: AptPackage) { openSileo("package/" + package.id) }

    func addRepo(_ text: String) {
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: address), url.scheme == "https" || url.scheme == "http", url.host != nil else {
            message = "Địa chỉ repo phải bắt đầu bằng https://"
            return
        }
        openSileo("source/" + address)
    }

    private func openSileo(_ path: String) {
        guard let url = URL(string: "sileo://" + path) else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            guard !opened else { return }
            Task { @MainActor in self.message = "Không mở được Sileo trên máy này." }
        }
    }
}
