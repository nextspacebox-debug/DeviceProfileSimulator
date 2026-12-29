import SwiftUI
import UIKit

struct RootView: View {
    var body: some View {
        TabView {
            PackagesView()
                .tabItem { Label("Packages", systemImage: "shippingbox") }
            ContentView()
                .tabItem { Label("Profile", systemImage: "iphone.gen3") }
        }
    }
}

private enum PackageFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case installed = "Đã cài"
    case updates = "Cập nhật"
    case repositories = "Repo"
    var id: String { rawValue }
}

struct PackagesView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = PackageStore()
    @State private var query = ""
    @State private var filter: PackageFilter = .all
    @State private var showQueue = false
    @State private var showAddRepo = false
    @State private var repoAddress = ""

    private var visiblePackages: [AptPackage] {
        let words = query.lowercased().split(separator: " ")
        return store.snapshot.all.filter { package in
            switch filter {
            case .installed: guard store.isInstalled(package) else { return false }
            case .updates: guard store.hasUpdate(package) else { return false }
            case .all, .repositories: break
            }
            return words.allSatisfy { package.searchText.contains($0) }
        }
    }

    private var visibleRepos: [AptRepo] {
        let text = query.lowercased()
        return store.snapshot.repos.filter { text.isEmpty || $0.id.lowercased().contains(text) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Bộ lọc", selection: $filter) {
                        ForEach(PackageFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(store.snapshot.isDemo
                         ? "Chế độ mô phỏng: máy này chưa có dữ liệu jailbreak nên đây là danh sách mẫu."
                         : "Dữ liệu đọc trực tiếp từ máy. Việc cài và gỡ do Sileo thực hiện.")
                }
                if filter == .repositories {
                    repoSection
                } else {
                    packageSection
                }
            }
            .navigationTitle("Packages")
            .searchable(text: $query, prompt: "Tìm package")
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .refreshable { await store.reload() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showQueue = true } label: {
                        Label("Queue (\(store.queue.count))", systemImage: store.queue.isEmpty ? "tray" : "tray.full.fill")
                    }
                    .disabled(store.queue.isEmpty)
                }
            }
            .overlay {
                if store.isLoading && store.snapshot.all.isEmpty { ProgressView("Đang đọc package…") }
            }
            .safeAreaInset(edge: .bottom) {
                if !store.queue.isEmpty {
                    Button { showQueue = true } label: {
                        Text("\(store.queue.count) package trong queue")
                            .font(.footnote)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .background(.thinMaterial)
                }
            }
            .sheet(isPresented: $showQueue) { QueueView(store: store) }
            .alert("Thêm repo", isPresented: $showAddRepo) {
                TextField("https://", text: $repoAddress)
                Button("Mở trong Sileo") { store.addRepo(repoAddress) }
                Button("Hủy", role: .cancel) { }
            }
            .alert("Packages", isPresented: Binding(
                get: { store.message != nil },
                set: { if !$0 { store.message = nil } }
            )) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(store.message ?? "")
            }
            .task { await store.reloadIfNeeded() }
            .onChange(of: scenePhase) { phase in
                if phase == .active { Task { await store.reloadIfNeeded() } }
            }
        }
    }

    private var packageSection: some View {
        let packages = visiblePackages
        return Section("\(packages.count) package") {
            if packages.isEmpty && !store.isLoading {
                Text(filter == .updates ? "Mọi package đều đã mới nhất." : "Không có package phù hợp.")
                    .foregroundStyle(.secondary)
            }
            ForEach(packages) { PackageRow(store: store, package: $0) }
        }
    }

    private var repoSection: some View {
        Section {
            ForEach(visibleRepos) { repo in
                NavigationLink {
                    RepoView(store: store, repo: repo)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(repo.id).font(.headline)
                        Text("\(repo.packageCount) package")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if !store.snapshot.isDemo {
                Button {
                    repoAddress = "https://"
                    showAddRepo = true
                } label: {
                    Label("Thêm repo", systemImage: "plus")
                }
            }
        } header: {
            Text("\(visibleRepos.count) repo")
        } footer: {
            if !store.snapshot.isDemo {
                Text("Nếu repo hiện 0 package, hãy mở Sileo và làm mới nguồn một lần.")
            }
        }
    }
}

struct RepoView: View {
    @ObservedObject var store: PackageStore
    let repo: AptRepo
    @State private var query = ""

    private var packages: [AptPackage] {
        let text = query.lowercased()
        return store.snapshot.all.filter { $0.repo == repo.id && (text.isEmpty || $0.searchText.contains(text)) }
    }

    var body: some View {
        List {
            if !repo.url.isEmpty {
                Section("Địa chỉ") { Text(repo.url).textSelection(.enabled) }
            }
            Section("\(packages.count) package") {
                ForEach(packages) { PackageRow(store: store, package: $0) }
            }
        }
        .navigationTitle(repo.id)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Tìm trong repo")
    }
}

struct PackageRow: View {
    @ObservedObject var store: PackageStore
    let package: AptPackage

    var body: some View {
        NavigationLink {
            PackageDetailView(store: store, package: package)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: package.icon)
                    .font(.title2)
                    .foregroundStyle(store.isInstalled(package) ? Color.blue : Color.orange)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(package.name).font(.headline)
                    if !package.summary.isEmpty {
                        Text(package.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Text(package.repo.isEmpty ? package.version : "\(package.version) · \(package.repo)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                statusView
            }
        }
    }

    @ViewBuilder private var statusView: some View {
        if store.canQueue(package) {
            Button { store.toggleQueue(package) } label: {
                Image(systemName: queueIcon)
                    .font(.title3)
                    .foregroundStyle(store.isQueued(package) ? Color.green : Color.accentColor)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(store.isQueued(package) ? "Bỏ khỏi queue" : "Thêm vào queue")
        } else {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(.blue)
                .accessibilityLabel("Đã cài")
        }
    }

    private var queueIcon: String {
        if store.isQueued(package) { return "checkmark.circle.fill" }
        return store.hasUpdate(package) ? "arrow.up.circle" : "plus.circle"
    }
}

struct PackageDetailView: View {
    @ObservedObject var store: PackageStore
    let package: AptPackage

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Label(package.name, systemImage: package.icon).font(.title3.bold())
                    Text(package.summary).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Section("Thông tin") {
                row("Mã package", package.id)
                row("Phiên bản mới nhất", package.version)
                row("Đang cài", store.snapshot.installed[package.id]?.version ?? "Chưa cài")
                row("Nhóm", package.section)
                row("Tác giả", package.author)
                row("Repo", package.repo)
                row("Phụ thuộc", package.depends)
            }
            if !package.details.isEmpty {
                Section("Mô tả") { Text(package.details).font(.callout) }
            }
            Section {
                if store.canQueue(package) {
                    Button(store.isQueued(package) ? "Bỏ khỏi queue" : "Thêm vào queue") { store.toggleQueue(package) }
                }
                if !store.snapshot.isDemo {
                    Button(store.isInstalled(package) ? "Quản lý trong Sileo" : "Cài bằng Sileo") { store.openInSileo(package) }
                } else if store.isInstalled(package) {
                    Button("Gỡ (mô phỏng)", role: .destructive) {
                        Task { await store.setDemoInstalled([package.id], false) }
                    }
                }
                Button("Sao chép mã package") { UIPasteboard.general.string = package.id }
            }
        }
        .navigationTitle(package.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func row(_ title: String, _ value: String) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value).textSelection(.enabled)
            }
        }
    }
}

struct QueueView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: PackageStore

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.queuedPackages) { package in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(package.name).font(.headline)
                                Text(package.version).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if !store.snapshot.isDemo {
                                Button(store.hasUpdate(package) ? "Cập nhật" : "Cài") {
                                    dismiss()
                                    store.openInSileo(package)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                    .onDelete { offsets in
                        let packages = store.queuedPackages
                        store.removeFromQueue(offsets.map { packages[$0].id })
                    }
                } footer: {
                    Text(store.snapshot.isDemo
                         ? "Xác nhận chỉ mô phỏng việc cài trong app này."
                         : "Mỗi package mở trong Sileo để bạn xác nhận. Cài xong quay lại đây, package sẽ tự rời queue.")
                }
                Section {
                    if store.snapshot.isDemo {
                        Button("Xác nhận") {
                            let ids = store.queue
                            dismiss()
                            Task { await store.setDemoInstalled(ids, true) }
                        }
                    }
                    Button("Xóa hết queue", role: .destructive) {
                        store.removeFromQueue(store.queue)
                        dismiss()
                    }
                }
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
    }
}
