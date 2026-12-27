import SwiftUI

private struct FolderContent {
    var subFolders: [CloudFolder]
    var files: [CloudFile]
}

struct CloudBrowserView: View {

    @ObservedObject var service: CloudService
    var localTracks: [Track]
    var onDownloaded: (URL) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var rootFolders: [CloudFolder] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var expandedKeys: Set<String> = []
    @State private var contents: [String: FolderContent] = [:]
    @State private var loadingKeys: Set<String> = []
    @State private var showSync = false
    @State private var currentLocalTracks: [Track] = []
    @State private var searchText = ""
    @State private var allCloudMp3s: [CloudFile] = []
    @State private var isLoadingCatalog = false
    @State private var catalogError: String? = nil
    @State private var downloadingKeys: Set<String> = []
    @State private var downloadError: String? = nil

    private var missingCount: Int { service.syncResult?.missingCount ?? 0 }

    private var isSearching: Bool {
        !LibrarySearch.normalizedQuery(searchText).isEmpty
    }

    private var searchResults: [CloudFile] {
        LibrarySearch.cloudFiles(allCloudMp3s, query: searchText)
    }

    private var localPaths: Set<String> {
        Set(currentLocalTracks.map { $0.relativePath.lowercased() })
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Loading…")
                } else if let error = errorMessage {
                    ContentUnavailableView(error, systemImage: "exclamationmark.triangle")
                } else if isSearching {
                    cloudSearchResults
                } else {
                    List {
                        ForEach(rootFolders) { folder in
                            rootFolderSection(folder)
                        }
                        if rootFolders.isEmpty {
                            Text("No folders found.").foregroundColor(.secondary)
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Color.appBackground)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .tint(Color.navyBlue)
            .background(Color.appBackground)
            .searchable(text: $searchText, prompt: "Search cloud")
            .toolbarBackground(Color.appBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .principal) {
                    Button { showSync = true } label: {
                        HStack(spacing: 6) {
                            Text("Music")
                                .font(.headline)
                                .foregroundColor(.primary)
                            ZStack(alignment: .topTrailing) {
                                if service.isSyncing {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                        .frame(width: 16, height: 16)
                                } else {
                                    Image(systemName: "arrow.2.circlepath")
                                        .font(.footnote)
                                        .foregroundColor(.accentColor)
                                }
                                if missingCount > 0 {
                                    Text("\(missingCount)")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(3)
                                        .background(Color.orange)
                                        .clipShape(Circle())
                                        .offset(x: 8, y: -8)
                                }
                            }
                        }
                    }
                    .disabled(service.isSyncing)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { Task { await service.signOut() } } label: {
                        Text("Sign Out").font(.caption)
                    }
                }
            }
            .task {
                currentLocalTracks = localTracks
                await loadRoot()
            }
            .onChange(of: searchText) { _, newValue in
                guard !LibrarySearch.normalizedQuery(newValue).isEmpty else { return }
                Task { await loadCatalogIfNeeded() }
            }
            .alert(
                "Download Failed",
                isPresented: Binding(
                    get: { downloadError != nil },
                    set: { if !$0 { downloadError = nil } }
                )
            ) {
                Button("OK", role: .cancel) { downloadError = nil }
            } message: {
                Text(downloadError ?? "")
            }
            .sheet(isPresented: $showSync) {
                SyncView(
                    service: service,
                    localTracks: currentLocalTracks,
                    onDownloaded: { url in
                        onDownloaded(url)
                        currentLocalTracks.append(Track(url: url))
                    }
                )
                .onDisappear {
                    Task { await service.sync(localTracks: currentLocalTracks) }
                }
            }
        }
    }

    // MARK: - Root Section

    private func rootFolderSection(_ folder: CloudFolder) -> some View {
        Section {
            if expandedKeys.contains(folder.key) {
                folderExpandedContent(folder, indent: 16)
            }
        } header: {
            // Root folders use indent=0 — folderRow renders without the folder
            // icon and at full opacity, acting as a section header.
            folderRow(folder, indent: 0)
        }
    }

    // MARK: - Unified folder row
    // Replaces the old folderToggleRow (nested) + folderHeaderRow (root) pair.
    // indent=0  → root section header style (full opacity, no folder icon)
    // indent>0  → nested subfolder style (dimmed by depth, shows folder icon)

    private func folderRow(_ folder: CloudFolder, indent: CGFloat) -> some View {
        let depth    = max(0, Int((indent - 16) / 16))
        let tone     = indent == 0 ? 1.0 : max(0.45, 1.0 - (Double(depth) * 0.12))
        let icon     = indent == 0 ? "opticaldisc" : "folder"
        let isExpanded = expandedKeys.contains(folder.key)

        return Button {
            toggleFolder(folder)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                    .font(.caption2)
                    .foregroundColor(Color.navyBlue.opacity(tone))
                if indent > 0 {
                    Image(systemName: icon)
                        .foregroundColor(Color.navyBlue.opacity(tone))
                }
                Text(folder.name)
                    .font(.subheadline)
                    .foregroundColor(Color.navyBlue.opacity(tone))
                    .textCase(nil)
                Spacer()
            }
            .padding(.leading, indent)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Expanded content

    private func folderExpandedContent(_ folder: CloudFolder, indent: CGFloat) -> AnyView {
        guard expandedKeys.contains(folder.key) else { return AnyView(EmptyView()) }

        if loadingKeys.contains(folder.key) {
            return AnyView(
                HStack {
                    Spacer()
                    ProgressView("Loading…")
                    Spacer()
                }
            )
        }

        guard let content = contents[folder.key] else { return AnyView(EmptyView()) }

        return AnyView(
            Group {
                ForEach(content.subFolders) { sub in
                    folderRow(sub, indent: indent)
                    folderExpandedContent(sub, indent: indent + 16)
                }
                let mp3s = content.files.filter(\.isMp3)
                ForEach(mp3s) { file in
                    trackRow(file, indent: indent)
                }
                if content.subFolders.isEmpty && mp3s.isEmpty {
                    Text("Empty folder")
                        .foregroundColor(.secondary)
                        .font(.caption)
                        .padding(.leading, indent)
                }
            }
        )
    }

    private func trackRow(_ file: CloudFile, indent: CGFloat = 16) -> some View {
        let depth = max(0, Int((indent - 16) / 16))
        let tone  = max(0.5, 1.0 - (Double(depth) * 0.12))
        return HStack {
            Image(systemName: "music.note").foregroundColor(Color.navyBlue.opacity(tone))
            Text(file.displayTitle)
                .font(.body)
                .foregroundColor(Color.navyBlue.opacity(tone))
                .lineLimit(1)
            Spacer()
        }
        .padding(.leading, indent)
    }

    @ViewBuilder
    private var cloudSearchResults: some View {
        if isLoadingCatalog {
            ProgressView("Searching cloud…")
        } else if let catalogError {
            ContentUnavailableView(catalogError, systemImage: "exclamationmark.triangle")
        } else if searchResults.isEmpty {
            ContentUnavailableView.search(text: searchText)
        } else {
            List {
                ForEach(searchResults) { file in
                    cloudSearchRow(file)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
        }
    }

    private func cloudSearchRow(_ file: CloudFile) -> some View {
        let isLocal = file.musicRelativePath.map { localPaths.contains($0.lowercased()) } ?? false
        let isDownloading = downloadingKeys.contains(file.key)

        return HStack(spacing: 10) {
            Image(systemName: isLocal ? "checkmark.circle.fill" : "music.note")
                .foregroundColor(isLocal ? .green : Color.navyBlue)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.displayTitle)
                    .font(.body)
                    .foregroundColor(Color.navyBlue)
                    .lineLimit(1)
                if let folder = file.musicRelativeFolder {
                    Text(folder)
                        .font(.caption)
                        .foregroundColor(Color.navyBlue.opacity(0.6))
                        .lineLimit(1)
                }
            }
            Spacer()
            if isDownloading {
                ProgressView()
            } else if !isLocal {
                Button {
                    Task { await downloadSearchResult(file) }
                } label: {
                    Image(systemName: "icloud.and.arrow.down")
                        .foregroundColor(Color.navyBlue)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 2)
        .listRowBackground(Color.appBackground)
    }

    // MARK: - Data Actions

    private func loadRoot() async {
        isLoading = true
        errorMessage = nil
        do {
            let result = try await service.listFiles(prefix: "Music/")
            rootFolders = result.folders
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func toggleFolder(_ folder: CloudFolder) {
        if expandedKeys.contains(folder.key) {
            expandedKeys.remove(folder.key)
        } else {
            expandedKeys.insert(folder.key)
            if contents[folder.key] == nil {
                Task { await loadContents(for: folder) }
            }
        }
    }

    private func loadContents(for folder: CloudFolder) async {
        loadingKeys.insert(folder.key)
        do {
            let result = try await service.listFiles(prefix: folder.key)
            contents[folder.key] = FolderContent(subFolders: result.folders, files: result.files)
        } catch {
            errorMessage = error.localizedDescription
            contents[folder.key] = FolderContent(subFolders: [], files: [])
        }
        loadingKeys.remove(folder.key)
    }

    private func loadCatalogIfNeeded() async {
        guard allCloudMp3s.isEmpty, !isLoadingCatalog else { return }
        isLoadingCatalog = true
        catalogError = nil
        do {
            allCloudMp3s = try await service.listAllMp3s()
        } catch {
            catalogError = error.localizedDescription
        }
        isLoadingCatalog = false
    }

    private func downloadSearchResult(_ file: CloudFile) async {
        downloadingKeys.insert(file.key)
        do {
            let url = try await service.downloadTrack(file, subfolder: file.musicRelativeFolder)
            onDownloaded(url)
            currentLocalTracks.append(Track(url: url))
        } catch {
            downloadError = error.localizedDescription
        }
        downloadingKeys.remove(file.key)
    }
}
