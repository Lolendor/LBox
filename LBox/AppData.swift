//
//  AppData.swift
//  LBox
//
//  Created by Alexey Olendor on 12/3/25.
//

import Foundation
import Combine
import SwiftUI

// MARK: - Models

enum RepoFetchStatus: Equatable, Sendable, Hashable {
    case idle
    case waiting
    case loading
    case success
    case error(String)
}

// MARK: - Sorting Enums
enum AppSortOption: String, CaseIterable, Identifiable {
    case name = "Name"
    case date = "Date"
    case size = "Size"
    
    var id: String { rawValue }
}

enum RepoSortOption: String, CaseIterable, Identifiable {
    case standard = "Default"
    case name = "Name"
    
    var id: String { rawValue }
}

struct AppItem: Codable, Identifiable, Hashable, Sendable {
    var id: String {
        if let repo = sourceRepoName {
            return "\(repo)|\(downloadURL)"
        }
        return downloadURL
    }
    let name: String
    let bundleIdentifier: String
    let version: String
    let versionDate: String?
    let size: Int64?
    let downloadURL: String
    let iconURL: String?
    let localizedDescription: String?
    let screenshotURLs: [String]
    
    var sourceRepoName: String? = nil
    
    enum CodingKeys: String, CodingKey {
        case name, bundleIdentifier, bundleID
        case version, versionDate, size, downloadURL
        case iconURL, icon
        case localizedDescription
        case screenshotURLs, screenshots
        case sourceRepoName
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        
        if let bid = try? container.decode(String.self, forKey: .bundleIdentifier) {
            bundleIdentifier = bid
        } else if let bid = try? container.decode(String.self, forKey: .bundleID) {
            bundleIdentifier = bid
        } else {
            bundleIdentifier = "unknown.bundle.id"
        }
        
        version = try container.decode(String.self, forKey: .version)
        versionDate = try container.decodeIfPresent(String.self, forKey: .versionDate)
        size = try container.decodeIfPresent(Int64.self, forKey: .size)
        downloadURL = try container.decode(String.self, forKey: .downloadURL)
        
        if let iUrl = try? container.decode(String.self, forKey: .iconURL) {
            iconURL = iUrl
        } else {
            iconURL = try container.decodeIfPresent(String.self, forKey: .icon)
        }
        
        localizedDescription = try container.decodeIfPresent(String.self, forKey: .localizedDescription)
        
        if let screens = try? container.decode([String].self, forKey: .screenshotURLs) {
            screenshotURLs = screens
        } else if let screens = try? container.decode([String].self, forKey: .screenshots) {
            screenshotURLs = screens
        } else {
            screenshotURLs = []
        }
        
        sourceRepoName = try container.decodeIfPresent(String.self, forKey: .sourceRepoName)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(bundleIdentifier, forKey: .bundleIdentifier)
        try container.encode(version, forKey: .version)
        try container.encode(versionDate, forKey: .versionDate)
        try container.encode(size, forKey: .size)
        try container.encode(downloadURL, forKey: .downloadURL)
        try container.encode(iconURL, forKey: .iconURL)
        try container.encode(localizedDescription, forKey: .localizedDescription)
        try container.encode(screenshotURLs, forKey: .screenshotURLs)
        try container.encode(sourceRepoName, forKey: .sourceRepoName)
    }
}

struct LocalApp: Identifiable, Hashable {
    var id: String { url.path }
    let name: String
    let bundleID: String
    let version: String?
    let url: URL
    let iconURL: URL?
}

struct MetaData: Codable, Sendable {
    let repoName: String?
    let repoIcon: String?
}

struct RepoResponse: Codable, Sendable {
    let name: String
    let identifier: String?
    let iconURL: String?
    let META: MetaData?
    let apps: [AppItem]
    
    var bestIconURL: String? {
        return iconURL ?? META?.repoIcon
    }
}

struct ExportableRepo: Codable {
    let name: String
    let url: URL?
    let isEnabled: Bool?
    let children: [ExportableRepo]?
    let repoListURL: URL?
    
    init(_ repo: SavedRepo, onlyEnabled: Bool = false) {
        self.name = repo.name
        self.url = repo.url
        if onlyEnabled { self.isEnabled = nil } else { self.isEnabled = repo.isEnabled }
        self.repoListURL = repo.repoListURL
        
        if repo.repoListURL != nil {
            self.children = nil
        } else if let kids = repo.children {
            let filtered = onlyEnabled ? kids.filter { $0.hasEnabledContent } : kids
            self.children = filtered.map { ExportableRepo($0, onlyEnabled: onlyEnabled) }
        } else {
            self.children = nil
        }
    }
    
    enum CodingKeys: String, CodingKey {
        case name, url, isEnabled, children
        case repoListURL = "childrenUrl"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decode(String.self, forKey: .name)
        self.url = try container.decodeIfPresent(URL.self, forKey: .url)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.children = try container.decodeIfPresent([ExportableRepo].self, forKey: .children)
        self.repoListURL = try container.decodeIfPresent(URL.self, forKey: .repoListURL)
    }
    
    func toSavedRepo() -> SavedRepo {
        let enabled = isEnabled ?? true
        if repoListURL != nil || children != nil {
            let mappedChildren = children?.map { $0.toSavedRepo() } ?? []
            var folder = SavedRepo(folderName: name, children: mappedChildren, repoListURL: repoListURL)
            folder.isEnabled = enabled
            return folder
        } else {
            return SavedRepo(url: url ?? URL(string: "about:blank")!, name: name, isEnabled: enabled)
        }
    }
}

struct SavedRepo: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var url: URL?
    var iconURL: String?
    var isEnabled: Bool
    var children: [SavedRepo]?
    var appCount: Int = 0
    var repoListURL: URL?
    var cachedApps: [AppItem]? = nil
    var fetchStatus: RepoFetchStatus = .idle
    
    var isFolder: Bool { children != nil }
    var isRemoteFolder: Bool { repoListURL != nil }
    
    var totalAppCount: Int {
        if let children = children {
            return children.reduce(0) { $0 + $1.totalAppCount }
        } else {
            return isEnabled ? appCount : 0
        }
    }
    
    var totalRepoCount: Int {
        if let children = children {
            return children.reduce(0) { $0 + $1.totalRepoCount }
        } else {
            return 1
        }
    }
    
    var hasEnabledContent: Bool {
        if !isEnabled { return false }
        if let children = children { return children.contains { $0.hasEnabledContent } }
        return true
    }
    
    var hasDisabledContentRecursive: Bool {
        if !isEnabled { return true }
        if let children = children { return children.contains { $0.hasDisabledContentRecursive } }
        return false
    }
    
    func allURLs(onlyEnabled: Bool = false) -> String {
        if onlyEnabled && !isEnabled { return "" }
        if let children = children {
            return children.map { $0.allURLs(onlyEnabled: onlyEnabled) }.filter { !$0.isEmpty }.joined(separator: "\n")
        } else if let url = url {
            return url.absoluteString
        }
        return ""
    }

    enum CodingKeys: String, CodingKey {
        case id, name, url, iconURL, isEnabled, children, appCount, cachedApps
        case repoListURL = "childrenUrl"
    }
    
    init(url: URL, name: String? = nil, iconURL: String? = nil, isEnabled: Bool = true, appCount: Int = 0) {
        self.id = url.absoluteString
        self.url = url
        self.name = name ?? "Unknown"
        self.iconURL = iconURL
        self.isEnabled = isEnabled
        self.children = nil
        self.appCount = appCount
        self.repoListURL = nil
        self.cachedApps = nil
    }
    
    init(folderName: String, children: [SavedRepo] = [], repoListURL: URL? = nil) {
        self.id = UUID().uuidString
        self.name = folderName
        self.url = nil
        self.iconURL = nil
        self.isEnabled = true
        self.children = children
        self.appCount = 0
        self.repoListURL = repoListURL
        self.cachedApps = nil
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let idVal = try? container.decode(String.self, forKey: .id) { self.id = idVal }
        else if let urlVal = try? container.decode(URL.self, forKey: .url) { self.id = urlVal.absoluteString }
        else { self.id = UUID().uuidString }
        
        self.url = try container.decodeIfPresent(URL.self, forKey: .url)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Unknown"
        self.iconURL = try container.decodeIfPresent(String.self, forKey: .iconURL)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.children = try container.decodeIfPresent([SavedRepo].self, forKey: .children)
        self.appCount = try container.decodeIfPresent(Int.self, forKey: .appCount) ?? 0
        self.cachedApps = try container.decodeIfPresent([AppItem].self, forKey: .cachedApps)
        self.repoListURL = try container.decodeIfPresent(URL.self, forKey: .repoListURL)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(url, forKey: .url)
        try container.encode(iconURL, forKey: .iconURL)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(children, forKey: .children)
        try container.encode(appCount, forKey: .appCount)
        try container.encode(cachedApps, forKey: .cachedApps)
        try container.encode(repoListURL, forKey: .repoListURL)
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(name)
        hasher.combine(url)
        hasher.combine(iconURL)
        hasher.combine(isEnabled)
        hasher.combine(children)
        hasher.combine(appCount)
        hasher.combine(fetchStatus)
        hasher.combine(repoListURL)
    }
    
    static func == (lhs: SavedRepo, rhs: SavedRepo) -> Bool {
        return lhs.id == rhs.id && lhs.name == rhs.name && lhs.url == rhs.url &&
               lhs.iconURL == rhs.iconURL && lhs.isEnabled == rhs.isEnabled &&
               lhs.children == rhs.children && lhs.appCount == rhs.appCount &&
               lhs.fetchStatus == rhs.fetchStatus && lhs.repoListURL == rhs.repoListURL
    }
}

actor Semaphore {
    private var count: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []
    init(_ count: Int) { self.count = count }
    func wait() async { if count > 0 { count -= 1 } else { await withCheckedContinuation { waiters.append($0) } } }
    func signal() { if !waiters.isEmpty { waiters.removeFirst().resume() } else { count += 1 } }
}

@MainActor
class AppStoreViewModel: ObservableObject {
    @Published var savedRepos: [SavedRepo] = []
    @Published var displayApps: [AppItem] = []
    @Published var allAppsByVariant: [String: [AppItem]] = [:]
    
    @Published var searchText: String = ""
    @Published var isLoading = false
    @Published var selectedRepoID: String? = nil
    
    @Published var availableUpdates: [String: String] = [:]
    
    @Published var appSortOrder: AppSortOption = .date {
        didSet { Task { await refreshDisplayApps() } }
    }
    @Published var repoSortOrder: RepoSortOption = .standard {
        didSet {
            UserDefaults.standard.set(repoSortOrder.rawValue, forKey: "kRepoSortOrder")
            sortRepos()
        }
    }
    @Published var strictGrouping: Bool = true {
        didSet {
            UserDefaults.standard.set(strictGrouping, forKey: "kStrictGrouping")
            Task { await refreshDisplayApps() }
        }
    }
    
    @Published var fetchProgress: Int = 0
    @Published var fetchTotal: Int = 0
    @Published var filteredApps: [AppItem] = []
    
    private var cancellables = Set<AnyCancellable>()
    
    @Published var isAutoUnzipEnabled: Bool = false {
        didSet { UserDefaults.standard.set(isAutoUnzipEnabled, forKey: "kAutoUnzipEnabled") }
    }
    private let kSavedReposKey = "kSavedReposKey"
    
    // MARK: - Pagination
    private let pageSize = 30
    @Published var visibleAppCount: Int = 30

    // MARK: - Batched merge state
    private var pendingMergeApps: [AppItem] = []
    private var mergeTask: Task<Void, Never>? = nil

    // MARK: - Persistence Path
    private var reposFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("repos.json")
    }
    
    init() {
        self.isAutoUnzipEnabled = UserDefaults.standard.bool(forKey: "kAutoUnzipEnabled")
        if let storedSort = UserDefaults.standard.string(forKey: "kRepoSortOrder"),
           let option = RepoSortOption(rawValue: storedSort) {
            self.repoSortOrder = option
        }
        if UserDefaults.standard.object(forKey: "kStrictGrouping") != nil {
            self.strictGrouping = UserDefaults.standard.bool(forKey: "kStrictGrouping")
        } else {
            self.strictGrouping = true
        }
        loadRepos()
        setupSearchSubscription()
    }
    
    // MARK: - Pagination helpers

    var pagedApps: [AppItem] { Array(displayApps.prefix(visibleAppCount)) }

    func loadNextPage() {
        guard visibleAppCount < displayApps.count else { return }
        visibleAppCount = min(visibleAppCount + pageSize, displayApps.count)
    }

    func resetPagination() {
        visibleAppCount = pageSize
    }

    private func setupSearchSubscription() {
        Publishers.CombineLatest3(
            $searchText.debounce(for: .milliseconds(300), scheduler: DispatchQueue.main),
            $displayApps.debounce(for: .milliseconds(200), scheduler: DispatchQueue.main),
            $selectedRepoID
        )
        .receive(on: DispatchQueue.global(qos: .userInitiated))
        .map { [weak self] (text, apps, repoID) -> [AppItem] in
            guard let self = self else { return [] }
            let appsFromRepo = (repoID == nil) ? apps : apps.filter { $0.sourceRepoName == repoID }
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return appsFromRepo
            } else {
                return appsFromRepo.filter {
                    $0.name.localizedCaseInsensitiveContains(text) ||
                    $0.bundleIdentifier.localizedCaseInsensitiveContains(text)
                }
            }
        }
        .receive(on: DispatchQueue.main)
        .sink { [weak self] apps in
            self?.filteredApps = apps
            self?.resetPagination()
        }
        .store(in: &cancellables)
    }
    
    // MARK: - Update Logic
    
    func checkForUpdates(installedApps: [LocalApp]) {
        Task {
            let allStoreApps = getEnabledLeafRepos().flatMap { $0.cachedApps ?? [] }
            var latestStoreVersions: [String: String] = [:]
            for app in allStoreApps {
                let bid = app.bundleIdentifier
                if bid.isEmpty || bid == "unknown" { continue }
                if let currentBest = latestStoreVersions[bid] {
                    if compareVersions(app.version, currentBest) == .orderedDescending {
                        latestStoreVersions[bid] = app.version
                    }
                } else {
                    latestStoreVersions[bid] = app.version
                }
            }
            var newUpdates: [String: String] = [:]
            for installed in installedApps {
                guard let currentVer = installed.version else { continue }
                if let latestVer = latestStoreVersions[installed.bundleID] {
                    if compareVersions(latestVer, currentVer) == .orderedDescending {
                        newUpdates[installed.bundleID] = latestVer
                    }
                }
            }
            let finalUpdates = newUpdates
            await MainActor.run { self.availableUpdates = finalUpdates }
        }
    }
    
    func compareVersions(_ v1: String, _ v2: String) -> ComparisonResult {
        return v1.compare(v2, options: .numeric)
    }
    
    // MARK: - Repo Management
    
    func loadRepos() {
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("repos.json")
        if fileManager.fileExists(atPath: documentsURL.path) {
            do {
                print("Migrating repos.json to Application Support...")
                let destFolder = reposFileURL.deletingLastPathComponent()
                try fileManager.createDirectory(at: destFolder, withIntermediateDirectories: true)
                if fileManager.fileExists(atPath: reposFileURL.path) {
                    try fileManager.removeItem(at: reposFileURL)
                }
                try fileManager.moveItem(at: documentsURL, to: reposFileURL)
            } catch {
                print("Migration failed: \(error)")
            }
        }
        if let data = try? Data(contentsOf: reposFileURL),
           let decoded = try? JSONDecoder().decode([SavedRepo].self, from: data) {
            savedRepos = decoded
            sortRepos()
            return
        }
        if let data = UserDefaults.standard.data(forKey: kSavedReposKey),
           let decoded = try? JSONDecoder().decode([SavedRepo].self, from: data) {
            print("Migrating repos from UserDefaults to File...")
            savedRepos = decoded
            sortRepos()
            saveRepos()
            UserDefaults.standard.removeObject(forKey: kSavedReposKey)
            return
        }
        resetReposToDefault()
    }
    
    func getEnabledLeafRepos() -> [SavedRepo] {
        func flatten(_ nodes: [SavedRepo]) -> [SavedRepo] {
            var result: [SavedRepo] = []
            for node in nodes {
                if !node.isEnabled { continue }
                if let children = node.children { result.append(contentsOf: flatten(children)) }
                else { result.append(node) }
            }
            return result
        }
        let leaves = flatten(savedRepos)
        if repoSortOrder == .name {
            return leaves.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return leaves
    }
    
    func repoExists(_ id: String) -> Bool {
        func check(_ nodes: [SavedRepo]) -> Bool {
            for node in nodes {
                if node.id == id { return true }
                if let children = node.children { if check(children) { return true } }
            }
            return false
        }
        return check(savedRepos)
    }
    
    func getRepo(_ id: String) -> SavedRepo? {
        func find(_ nodes: [SavedRepo]) -> SavedRepo? {
            for node in nodes {
                if node.id == id { return node }
                if let children = node.children { if let found = find(children) { return found } }
            }
            return nil
        }
        return find(savedRepos)
    }
    
    func getRepos(in parentID: String?) -> [SavedRepo] {
        if let parentID = parentID {
            let kids = getRepo(parentID)?.children ?? []
            return sortNodes(kids)
        } else {
            return sortNodes(savedRepos)
        }
    }
    
    private func sortNodes(_ nodes: [SavedRepo]) -> [SavedRepo] {
        var sorted = nodes
        if repoSortOrder == .name {
            sorted.sort { (lhs, rhs) -> Bool in
                if lhs.isFolder && !rhs.isFolder { return true }
                if !lhs.isFolder && rhs.isFolder { return false }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
        return sorted
    }
    
    func updateNode(_ node: SavedRepo) {
        func update(_ nodes: inout [SavedRepo]) {
            for i in 0..<nodes.count {
                if nodes[i].id == node.id { nodes[i] = node; return }
                if nodes[i].isFolder { update(&nodes[i].children!) }
            }
        }
        update(&savedRepos)
    }
    
    func updateRepoStatus(id: String, status: RepoFetchStatus) {
        func update(_ nodes: inout [SavedRepo]) -> Bool {
            for i in 0..<nodes.count {
                if nodes[i].id == id { nodes[i].fetchStatus = status; return true }
                if nodes[i].isFolder { if update(&nodes[i].children!) { return true } }
            }
            return false
        }
        _ = update(&savedRepos)
    }
    
    func setRepoEnabled(id: String, enabled: Bool) {
        func update(_ nodes: inout [SavedRepo]) {
            for i in 0..<nodes.count {
                if nodes[i].id == id { nodes[i].isEnabled = enabled; return }
                if nodes[i].isFolder { update(&nodes[i].children!) }
            }
        }
        update(&savedRepos); saveRepos()
        if enabled { Task { await fetchRepo(id: id); await refreshDisplayApps() } }
        else { Task { await refreshDisplayApps() } }
    }
    
    func addRepo(url: URL, parentID: String? = nil) {
        let id = url.absoluteString
        if repoExists(id) { return }
        let newRepo = SavedRepo(url: url)
        if let pid = parentID {
            func insert(_ nodes: inout [SavedRepo]) -> Bool {
                for i in 0..<nodes.count {
                    if nodes[i].id == pid {
                        if nodes[i].repoListURL != nil { return false }
                        if nodes[i].children == nil { nodes[i].children = [] }
                        nodes[i].children?.append(newRepo)
                        return true
                    }
                    if nodes[i].isFolder { if insert(&nodes[i].children!) { return true } }
                }
                return false
            }
            _ = insert(&savedRepos)
        } else { savedRepos.append(newRepo) }
        saveRepos()
        Task { await fetchRepo(id: id); await refreshDisplayApps() }
    }
    
    func addFolder(name: String, parentID: String?, repoListURL: URL? = nil) {
        let folder = SavedRepo(folderName: name, repoListURL: repoListURL)
        if let pid = parentID {
            func insert(_ nodes: inout [SavedRepo]) -> Bool {
                for i in 0..<nodes.count {
                    if nodes[i].id == pid {
                        if nodes[i].repoListURL != nil { return false }
                        if nodes[i].children == nil { nodes[i].children = [] }
                        nodes[i].children?.append(folder)
                        return true
                    }
                    if nodes[i].isFolder { if insert(&nodes[i].children!) { return true } }
                }
                return false
            }
            _ = insert(&savedRepos)
        } else { savedRepos.append(folder) }
        saveRepos()
        if let _ = repoListURL {
            Task { await fetchRemoteFolderList(folderID: folder.id, fetchApps: true) }
        }
    }
    
    func renameRepo(id: String, newName: String) {
        func update(_ nodes: inout [SavedRepo]) {
            for i in 0..<nodes.count {
                if nodes[i].id == id { nodes[i].name = newName; return }
                if nodes[i].isFolder { update(&nodes[i].children!) }
            }
        }
        update(&savedRepos); saveRepos()
    }
    
    func deleteRepo(id: String) {
        func remove(_ nodes: inout [SavedRepo]) {
            nodes.removeAll(where: { $0.id == id })
            for i in 0..<nodes.count {
                if nodes[i].isFolder { remove(&nodes[i].children!) }
            }
        }
        remove(&savedRepos); saveRepos()
        Task { await refreshDisplayApps() }
    }
    
    func moveRepo(id: String, toParentId: String?) {
        if let target = toParentId, isDescendant(childId: target, parentId: id) { return }
        var itemToMove: SavedRepo?
        func remove(_ nodes: inout [SavedRepo]) -> Bool {
            for i in 0..<nodes.count {
                if nodes[i].id == id { itemToMove = nodes.remove(at: i); return true }
                if nodes[i].isFolder { if remove(&nodes[i].children!) { return true } }
            }
            return false
        }
        guard remove(&savedRepos), let item = itemToMove else { return }
        if let targetId = toParentId {
            func insert(_ nodes: inout [SavedRepo]) -> Bool {
                for i in 0..<nodes.count {
                    if nodes[i].id == targetId {
                        if nodes[i].repoListURL != nil { return false }
                        if nodes[i].children == nil { nodes[i].children = [] }
                        nodes[i].children?.append(item)
                        return true
                    }
                    if nodes[i].isFolder { if insert(&nodes[i].children!) { return true } }
                }
                return false
            }
            if !insert(&savedRepos) { savedRepos.append(item) }
        } else { savedRepos.append(item) }
        saveRepos()
    }
    
    private func isDescendant(childId: String, parentId: String) -> Bool {
        if childId == parentId { return true }
        var parentNode: SavedRepo?
        func find(_ nodes: [SavedRepo]) {
            for node in nodes {
                if node.id == parentId { parentNode = node; return }
                if let children = node.children { find(children) }
            }
        }
        find(savedRepos)
        if let p = parentNode {
            func has(_ nodes: [SavedRepo]) -> Bool {
                for node in nodes {
                    if node.id == childId { return true }
                    if let children = node.children { if has(children) { return true } }
                }
                return false
            }
            return p.children?.contains(where: { has([$0]) }) ?? false
        }
        return false
    }
    
    func getFolderTargets(excludingId: String) -> [SavedRepo] {
        func collect(_ nodes: [SavedRepo]) -> [SavedRepo] {
            var res: [SavedRepo] = []
            for node in nodes {
                if node.id == excludingId { continue }
                if node.isFolder {
                    if node.repoListURL == nil {
                        res.append(node)
                        if let children = node.children { res.append(contentsOf: collect(children)) }
                    }
                }
            }
            return res
        }
        return collect(savedRepos)
    }

    func sortRepos() {
        func sort(_ nodes: inout [SavedRepo]) {
            nodes.sort { (lhs, rhs) -> Bool in
                if lhs.isFolder && !rhs.isFolder { return true }
                if !lhs.isFolder && rhs.isFolder { return false }
                if repoSortOrder == .name {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return false
            }
            for i in 0..<nodes.count { if nodes[i].isFolder { sort(&nodes[i].children!) } }
        }
        sort(&savedRepos)
    }
    
    func saveRepos() {
        sortRepos()
        let snapshot = savedRepos
        let fileURL = reposFileURL
        Task.detached(priority: .utility) {
            do {
                let data = try JSONEncoder().encode(snapshot)
                let folder = fileURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: fileURL, options: .atomic)
            } catch {
                print("Failed to save repos to file: \(error)")
            }
        }
    }
    
    func exportReposJSON(onlyEnabled: Bool = false) -> String? {
        let exportable = savedRepos.map { ExportableRepo($0, onlyEnabled: onlyEnabled) }
        guard let data = try? JSONEncoder().encode(exportable) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    func exportSingleRepoJSON(_ repo: SavedRepo, onlyEnabled: Bool = false) -> String? {
        let exportable = ExportableRepo(repo, onlyEnabled: onlyEnabled)
        guard let data = try? JSONEncoder().encode(exportable) else { return nil }
        return String(data: data, encoding: .utf8)
    }
    
    func exportReposURLList(onlyEnabled: Bool = false) -> String {
        return savedRepos.map { $0.allURLs(onlyEnabled: onlyEnabled) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
    
    func importReposJSON(_ json: String) {
        guard let data = json.data(using: .utf8) else { return }
        if let exported = try? JSONDecoder().decode([ExportableRepo].self, from: data) {
            let imported = exported.map { $0.toSavedRepo() }
            if savedRepos.isEmpty { savedRepos = imported } else { savedRepos.append(contentsOf: imported) }
        } else if let single = try? JSONDecoder().decode(ExportableRepo.self, from: data) {
            savedRepos.append(single.toSavedRepo())
        } else if let full = try? JSONDecoder().decode([SavedRepo].self, from: data) {
            if savedRepos.isEmpty { savedRepos = full } else { savedRepos.append(contentsOf: full) }
        }
        saveRepos()
        Task { await fetchAllRepos() }
    }
    
    func resetReposToDefault() {
        if let url = URL(string: "https://lolendor.github.io/LBox/default_repos.csv") {
            let folder = SavedRepo(folderName: "Recommended", repoListURL: url)
            savedRepos = [folder]
            saveRepos()
            Task { await fetchAllRepos() }
        }
    }
    
    func fetchRemoteFolderList(folderID: String, fetchApps: Bool = false) async {
        guard let folder = getRepo(folderID), let listURL = folder.repoListURL else { return }
        updateRepoStatus(id: folderID, status: .loading)
        do {
            let (data, _) = try await URLSession.shared.data(from: listURL)
            guard let string = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
            let lines = string.components(separatedBy: .newlines)
            var newChildren: [SavedRepo] = []
            let existingKids = folder.children ?? []
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let fixed = (!trimmed.lowercased().hasPrefix("http") ? "https://" + trimmed : trimmed)
                    if let u = URL(string: fixed) {
                        if let existing = existingKids.first(where: { $0.url?.absoluteString == u.absoluteString }) {
                            newChildren.append(existing)
                        } else {
                            newChildren.append(SavedRepo(url: u))
                        }
                    }
                }
            }
            func updateChildren(id: String, children: [SavedRepo]) {
                func scan(_ nodes: inout [SavedRepo]) {
                    for i in 0..<nodes.count {
                        if nodes[i].id == id {
                            nodes[i].children = children
                            nodes[i].fetchStatus = .success
                            return
                        }
                        if nodes[i].isFolder { scan(&nodes[i].children!) }
                    }
                }
                scan(&savedRepos)
            }
            if !newChildren.isEmpty {
                await MainActor.run { updateChildren(id: folderID, children: newChildren) }
            }
            if fetchApps {
                let childrenToFetch = newChildren.filter { $0.url != nil && $0.isEnabled }
                await withTaskGroup(of: Void.self) { group in
                    for child in childrenToFetch {
                        group.addTask { await self.fetchRepo(id: child.id, saveAfter: false) }
                    }
                }
                saveRepos()
                await refreshDisplayApps()
            }
        } catch {
            print("Remote folder fetch error: \(error)")
            await MainActor.run { updateRepoStatus(id: folderID, status: .error(error.localizedDescription)) }
        }
    }
    
    func fetchRepo(id: String, saveAfter: Bool = true) async {
        guard let repo = getRepo(id), let url = repo.url else { return }
        updateRepoStatus(id: id, status: .loading)
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: request)
            let (decoded, apps) = try await Task.detached {
                let decoded = try JSONDecoder().decode(RepoResponse.self, from: data)
                let apps = decoded.apps.map { var app = $0; app.sourceRepoName = decoded.name; return app }
                return (decoded, apps)
            }.value
            var updatedRepo = repo
            updatedRepo.name = decoded.name
            if let bestIcon = decoded.bestIconURL { updatedRepo.iconURL = bestIcon }
            updatedRepo.appCount = decoded.apps.count
            updatedRepo.fetchStatus = .success
            updatedRepo.cachedApps = apps
            updateNode(updatedRepo)
            // Queue for batched merge instead of merging immediately
            await mergeAppsIntoDisplay(apps)
        } catch {
            print("Failed to fetch \(url): \(error)")
            var failed = repo
            failed.isEnabled = false
            failed.fetchStatus = .error(error.localizedDescription)
            updateNode(failed)
        }
        if saveAfter { saveRepos() }
    }

    // MARK: - Batched incremental merge

    private func mergeAppsIntoDisplay(_ newApps: [AppItem]) async {
        guard !newApps.isEmpty else { return }

        pendingMergeApps.append(contentsOf: newApps)

        mergeTask?.cancel()
        mergeTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: 150_000_000) // 150 ms
            guard !Task.isCancelled else { return }

            let batch = self.pendingMergeApps
            self.pendingMergeApps = []
            guard !batch.isEmpty else { return }
            await self._flushMerge(batch)
        }
    }

    private func _flushMerge(_ newApps: [AppItem]) async {
        let sortOrder = self.appSortOrder
        let isStrict = self.strictGrouping

        let (updatedVariants, updatedDisplay) = await Task.detached(priority: .userInitiated) {
            [existingVariants = self.allAppsByVariant,
             existingDisplay  = self.displayApps] in

            var variants = existingVariants

            for app in newApps {
                let key = AppStoreViewModel.generateGroupingKey(for: app, strict: isStrict)
                var bucket = variants[key] ?? []
                if let idx = bucket.firstIndex(where: { $0.id == app.id }) {
                    bucket[idx] = app
                } else {
                    bucket.append(app)
                }
                variants[key] = bucket
            }

            var display = existingDisplay
            let keysToRebuild = Set(newApps.map {
                AppStoreViewModel.generateGroupingKey(for: $0, strict: isStrict)
            })

            for key in keysToRebuild {
                guard let bucket = variants[key] else { continue }
                let representative = bucket.sorted {
                    let c = $0.version.compare($1.version, options: .numeric)
                    if c != .orderedSame { return c == .orderedDescending }
                    return ($0.versionDate ?? "") > ($1.versionDate ?? "")
                }.first!

                if let idx = display.firstIndex(where: {
                    AppStoreViewModel.generateGroupingKey(for: $0, strict: isStrict) == key
                }) {
                    display[idx] = representative
                } else {
                    display.append(representative)
                }
            }

            display.sort { lhs, rhs in
                switch sortOrder {
                case .name: return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                case .date: return (lhs.versionDate ?? "") > (rhs.versionDate ?? "")
                case .size: return (lhs.size ?? 0) > (rhs.size ?? 0)
                }
            }

            return (variants, display)
        }.value

        self.allAppsByVariant = updatedVariants
        self.displayApps = updatedDisplay
    }

    func fetchAllRepos() async {
        isLoading = true

        func findRemoteFolders(_ nodes: [SavedRepo]) -> [SavedRepo] {
            var res: [SavedRepo] = []
            for node in nodes {
                if node.repoListURL != nil { res.append(node) }
                if let children = node.children { res.append(contentsOf: findRemoteFolders(children)) }
            }
            return res
        }
        let remoteFolders = findRemoteFolders(savedRepos)
        if !remoteFolders.isEmpty {
            await withTaskGroup(of: Void.self) { group in
                for folder in remoteFolders {
                    group.addTask { await self.fetchRemoteFolderList(folderID: folder.id, fetchApps: false) }
                }
            }
        }

        displayApps = []
        allAppsByVariant = [:]
        resetPagination()

        let leafRepos = getEnabledLeafRepos()
        var cachedApps: [AppItem] = []
        for repo in leafRepos { if let cache = repo.cachedApps { cachedApps.append(contentsOf: cache) } }
        if !cachedApps.isEmpty {
            await processApps(cachedApps)
        }

        fetchTotal = leafRepos.count
        fetchProgress = 0
        for repo in leafRepos { updateRepoStatus(id: repo.id, status: .waiting) }

        let semaphore = Semaphore(6)
        await withTaskGroup(of: Void.self) { group in
            for repo in leafRepos {
                group.addTask {
                    await semaphore.wait()
                    defer { Task { await semaphore.signal() } }
                    await self.fetchRepo(id: repo.id, saveAfter: false)
                    await MainActor.run { self.fetchProgress += 1 }
                }
            }
        }

        mergeTask?.cancel()
        mergeTask = nil
        if !pendingMergeApps.isEmpty {
            let remaining = pendingMergeApps
            pendingMergeApps = []
            await _flushMerge(remaining)
        }

        saveRepos()
        isLoading = false
    }
    
    nonisolated static func generateGroupingKey(for app: AppItem, strict: Bool) -> String {
        if strict {
            let bid = (app.bundleIdentifier != "unknown" && !app.bundleIdentifier.isEmpty) ? app.bundleIdentifier : app.downloadURL
            return "\(bid)|#|\(app.name)|#|\(app.sourceRepoName ?? "")|#|\(app.localizedDescription ?? "")"
        } else {
            if app.bundleIdentifier != "unknown" && !app.bundleIdentifier.isEmpty {
                return app.bundleIdentifier
            }
            return app.downloadURL
        }
    }
    
    func refreshDisplayApps() async {
        let enabled = getEnabledLeafRepos()
        var allApps: [AppItem] = []
        for repo in enabled { if let cache = repo.cachedApps { allApps.append(contentsOf: cache) } }
        await processApps(allApps)
        resetPagination()
    }
    
    private func processApps(_ apps: [AppItem]) async {
        let sortOrder = self.appSortOrder
        let isStrict = self.strictGrouping
        let (grouped, displayList) = await Task.detached(priority: .userInitiated) {
            let grouped = Dictionary(grouping: apps) { app in
                AppStoreViewModel.generateGroupingKey(for: app, strict: isStrict)
            }
            var representatives: [AppItem] = []
            for (_, versions) in grouped {
                if let latest = versions.sorted(by: {
                    let v1 = $0.version; let v2 = $1.version
                    if v1 != v2 { return v1.compare(v2, options: .numeric) == .orderedDescending }
                    return ($0.versionDate ?? "") > ($1.versionDate ?? "")
                }).first {
                    representatives.append(latest)
                }
            }
            let sorted = representatives.sorted { lhs, rhs in
                switch sortOrder {
                case .name: return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                case .date: return (lhs.versionDate ?? "") > (rhs.versionDate ?? "")
                case .size: return (lhs.size ?? 0) > (rhs.size ?? 0)
                }
            }
            return (grouped, sorted)
        }.value
        self.allAppsByVariant = grouped
        self.displayApps = displayList
    }
    
    func getVersions(for app: AppItem) -> [AppItem] {
        let key = AppStoreViewModel.generateGroupingKey(for: app, strict: self.strictGrouping)
        guard let list = allAppsByVariant[key] else { return [] }
        return list.sorted { $0.version.compare($1.version, options: .numeric) == .orderedDescending }
    }
}

