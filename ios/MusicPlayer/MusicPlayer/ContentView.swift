import SwiftUI

struct ContentView: View {

    @StateObject private var vm      = PlayerViewModel()
    @StateObject private var cloud   = CloudService()
    @State private var showCloud     = false
    @State private var showLogin     = false
    @State private var expandedFolders: Set<String> = []
    @State private var pendingDelete: PendingLibraryDelete?
    @State private var reorderTarget: ReorderTarget?
    @State private var searchText = ""

    private var library: LocalLibraryRoot {
        LocalLibraryTree.build(from: vm.tracks, order: vm.trackOrder)
    }

    private var isSearching: Bool {
        !LibrarySearch.normalizedQuery(searchText).isEmpty
    }

    private var searchResults: [Track] {
        LibrarySearch.localTracks(vm.tracks, query: searchText)
    }

    private var folderTree: [LocalFolderNode] {
        library.folders
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {

                // ── Track List ──────────────────────────────────────────
                if vm.tracks.isEmpty {
                    ContentUnavailableView(
                        "No Tracks",
                        systemImage: "music.note",
                        description: Text("Tap the cloud icon to browse and download tracks ☁️")
                    )
                } else if isSearching {
                    if searchResults.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                    } else {
                        List {
                            ForEach(searchResults) { track in
                                trackRow(track, indent: 0, subtitle: track.folder)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(Color.appBackground)
                    }
                } else {
                    List {
                        ForEach(library.rootTracks) { track in
                            trackRow(track, indent: 0)
                        }
                        ForEach(folderTree) { node in
                            folderNodeRow(node, indent: 0)
                            if expandedFolders.contains(node.path) {
                                folderNodeChildren(node, indent: 1)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Color.appBackground)
                }

                // ── Player Bar ──────────────────────────────────────────
                if let track = vm.currentTrack {
                    PlayerBar(
                        title:       track.title,
                        isPlaying:   vm.isPlaying,
                        currentTime: vm.currentTime,
                        duration:    vm.duration,
                        onSkipBack:  { vm.skipBack() },
                        onPlayPause: { vm.isPlaying ? vm.pause() : vm.resume() },
                        onSkipNext:  { vm.skipNext() },
                        onStop:      { vm.stop() },
                        onSeek:      { vm.seek(to: $0) }
                    )
                }
            }
            .navigationTitle("Music")
            .tint(Color.navyBlue)
            .background(Color.appBackground)
            .searchable(text: $searchText, prompt: "Search songs")
            .toolbarBackground(Color.appBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        if cloud.isSignedIn { showCloud = true }
                        else { showLogin = true }
                    } label: {
                        Image(systemName: "icloud.and.arrow.down")
                    }
                }
            }
            .onChange(of: cloud.isSignedIn) { _, signedIn in
                if signedIn { Task { await cloud.sync(localTracks: vm.tracks) } }
            }
            .sheet(isPresented: $showLogin) {
                LoginView(service: cloud)
                    .onDisappear { if cloud.isSignedIn { showCloud = true } }
            }
            .sheet(isPresented: $showCloud) {
                CloudBrowserView(
                    service: cloud,
                    localTracks: vm.tracks,
                    onDownloaded: { vm.importTrack(from: $0) }
                )
                .onDisappear {
                    Task { await cloud.sync(localTracks: vm.tracks) }
                }
            }
            .sheet(item: $reorderTarget) { target in
                FolderReorderView(
                    folderPath: target.path,
                    folderName: target.name,
                    vm: vm
                )
            }
            .alert(
                pendingDelete?.title ?? "Remove from iPhone?",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                presenting: pendingDelete
            ) { item in
                Button("Delete", role: .destructive) {
                    confirmDelete(item)
                }
                Button("Cancel", role: .cancel) {
                    pendingDelete = nil
                }
            } message: { item in
                Text(item.message)
            }
        }
    }

    private func folderNodeChildren(_ node: LocalFolderNode, indent: Int) -> AnyView {
        AnyView(
            Group {
                ForEach(node.children) { child in
                    folderNodeRow(child, indent: indent)
                    if expandedFolders.contains(child.path) {
                        folderNodeChildren(child, indent: indent + 1)
                    }
                }
                if !node.directTracks.isEmpty {
                    ForEach(node.directTracks) { track in
                        trackRow(track, indent: indent + 1)
                    }
                }
            }
        )
    }

    private func folderNodeRow(_ node: LocalFolderNode, indent: Int) -> some View {
        let isExpanded = expandedFolders.contains(node.path)
        let isGroupActive = vm.isPlaying && node.allTracks.contains(where: { $0.url == vm.currentTrack?.url })
        let isPlayActive = isGroupActive && !vm.isShuffled
        let isShuffleActive = isGroupActive && vm.isShuffled

        // Show Play/Shuffle only when the folder directly contains mp3s,
        // or is a leaf (no subdirectories). Pure container folders
        // (subdirectories only, no direct mp3s) are expand-only.
        let showPlayButtons = node.showsPlayButtons

        return HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isExpanded { expandedFolders.remove(node.path) }
                    else { expandedFolders.insert(node.path) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .foregroundColor(Color.navyBlue)
                    Text(node.name)
                        .font(.headline)
                        .foregroundColor(Color.navyBlue)
                        .textCase(nil)
                }
            }
            .buttonStyle(.plain)
            .padding(.leading, CGFloat(indent * 16))

            Spacer()

            if showPlayButtons {
                Button { vm.playAll(node.allTracks) } label: {
                    Label("Play", systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(DirectoryButtonStyle(isActive: isPlayActive))
                .controlSize(.mini)

                Button { vm.playShuffle(node.allTracks) } label: {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(DirectoryButtonStyle(isActive: isShuffleActive))
                .controlSize(.mini)
            }
        }
        .listRowBackground(Color.appBackground)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = .folder(node)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            if node.directTracks.count > 1 {
                Button {
                    reorderTarget = ReorderTarget(path: node.path, name: node.name)
                } label: {
                    Label("Reorder Songs", systemImage: "arrow.up.arrow.down")
                }
            }
            Button(role: .destructive) {
                pendingDelete = .folder(node)
            } label: {
                Label("Delete Folder", systemImage: "trash")
            }
        }
    }

    private func trackRow(_ track: Track, indent: Int, subtitle: String? = nil) -> some View {
        TrackRow(
            track: track,
            subtitle: subtitle,
            isPlaying: vm.isPlaying && vm.currentTrack?.url == track.url
        ) {
            if vm.currentTrack?.url == track.url {
                vm.isPlaying ? vm.pause() : vm.resume()
            } else {
                vm.play(track)
            }
        }
        .padding(.leading, CGFloat(indent * 16))
        .listRowBackground(Color.appBackground)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                pendingDelete = .track(track)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .contextMenu {
            if vm.tracks(inFolder: LocalTrackOrder.folderKey(for: track)).count > 1 {
                Button {
                    let folder = LocalTrackOrder.folderKey(for: track)
                    reorderTarget = ReorderTarget(
                        path: folder,
                        name: folder.isEmpty ? "Songs" : (folder.split(separator: "/").last.map(String.init) ?? folder)
                    )
                } label: {
                    Label("Reorder Songs", systemImage: "arrow.up.arrow.down")
                }
            }
            Button(role: .destructive) {
                pendingDelete = .track(track)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func confirmDelete(_ item: PendingLibraryDelete) {
        switch item {
        case .track(let track):
            vm.deleteTrack(track)
        case .folder(let node):
            vm.deleteFolder(node.path)
            expandedFolders = expandedFolders.filter { path in
                path != node.path && !path.hasPrefix(node.path + "/")
            }
        }
        pendingDelete = nil
    }
}

// MARK: - Reorder

private struct ReorderTarget: Identifiable {
    let path: String
    let name: String
    var id: String { path.isEmpty ? "__root__" : path }
}

private struct FolderReorderView: View {
    let folderPath: String
    let folderName: String
    @ObservedObject var vm: PlayerViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(vm.tracks(inFolder: folderPath)) { track in
                    Text(track.title)
                        .foregroundColor(Color.navyBlue)
                        .listRowBackground(Color.appBackground)
                }
                .onMove { source, destination in
                    vm.moveTracks(in: folderPath, from: source, to: destination)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .environment(\.editMode, .constant(.active))
            .navigationTitle(folderName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.appBackground, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Color.navyBlue)
    }
}

// MARK: - Pending Delete

private enum PendingLibraryDelete {
    case track(Track)
    case folder(LocalFolderNode)

    var title: String {
        switch self {
        case .track:  return "Delete Song?"
        case .folder: return "Delete Folder?"
        }
    }

    var message: String {
        switch self {
        case .track(let track):
            return "“\(track.title)” will be removed from this iPhone."
        case .folder(let node):
            let count = node.allTracks.count
            let songs = count == 1 ? "1 song" : "\(count) songs"
            return "“\(node.name)” and its \(songs) will be removed from this iPhone."
        }
    }
}

// MARK: - Track Row

private struct TrackRow: View {
    let track: Track
    var subtitle: String? = nil
    let isPlaying: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle")
                    .font(.title2)
                    .foregroundColor(Color.navyBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .foregroundColor(Color.navyBlue)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(Color.navyBlue.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Player Bar

private struct PlayerBar: View {
    let title:       String
    let isPlaying:   Bool
    let currentTime: Double
    let duration:    Double
    let onSkipBack:  () -> Void
    let onPlayPause: () -> Void
    let onSkipNext:  () -> Void
    let onStop:      () -> Void
    let onSeek:      (Double) -> Void

    @State private var isScrubbing = false
    @State private var scrubTime:  Double = 0

    private var displayTime: Double { isScrubbing ? scrubTime : currentTime }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            VStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .foregroundColor(Color.navyBlue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                VStack(spacing: 2) {
                    Slider(
                        value: Binding(
                            get: { displayTime },
                            set: { newVal in scrubTime = newVal; isScrubbing = true }
                        ),
                        in: 0...(duration > 0 ? duration : 1),
                        onEditingChanged: { editing in
                            if !editing { onSeek(scrubTime); isScrubbing = false }
                        }
                    )
                    .tint(Color.navyBlue)
                    .padding(.horizontal, 20)

                    HStack {
                        Text(formatTime(displayTime))
                        Spacer()
                        Text(formatTime(duration))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(Color.navyBlue.opacity(0.6))
                    .padding(.horizontal, 22)
                }

                HStack(spacing: 32) {
                    Button(action: onSkipBack) {
                        Image(systemName: "backward.fill").font(.title2).foregroundColor(Color.navyBlue)
                    }
                    Button(action: onPlayPause) {
                        Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 44)).foregroundColor(Color.navyBlue)
                    }
                    Button(action: onSkipNext) {
                        Image(systemName: "forward.fill").font(.title2).foregroundColor(Color.navyBlue)
                    }
                    Button(action: onStop) {
                        Image(systemName: "stop.fill").font(.title2).foregroundColor(Color.navyBlue.opacity(0.6))
                    }
                }
                .padding(.bottom, 16)
            }
            .background(.ultraThinMaterial)
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

#Preview {
    ContentView()
}
