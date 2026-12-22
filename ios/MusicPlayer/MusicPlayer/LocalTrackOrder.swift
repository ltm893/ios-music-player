//
//  LocalTrackOrder.swift
//  MusicPlayer
//
//  Per-directory custom song order, persisted on device.
//

import Foundation

struct LocalTrackOrder: Equatable, Codable {
    /// Folder path (`""` for Documents root) to ordered relative file paths.
    var folders: [String: [String]] = [:]

    static let empty = LocalTrackOrder()
    static let defaultsKey = "localTrackOrder"

    static func folderKey(for track: Track) -> String {
        track.folder ?? ""
    }

    static func load(from defaults: UserDefaults = .standard) -> LocalTrackOrder {
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(LocalTrackOrder.self, from: data) else {
            return .empty
        }
        return decoded
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    func paths(for folder: String) -> [String] {
        folders[folder] ?? []
    }

    /// Saved order first, then any new tracks by title. Default is title A–Z.
    func ordered(_ tracks: [Track], folder: String) -> [Track] {
        let saved = paths(for: folder)
        guard !saved.isEmpty else {
            return tracks.sorted { $0.title < $1.title }
        }

        var remaining = Dictionary(uniqueKeysWithValues: tracks.map { ($0.relativePath, $0) })
        var result: [Track] = []
        result.reserveCapacity(tracks.count)

        for path in saved {
            if let track = remaining.removeValue(forKey: path) {
                result.append(track)
            }
        }

        result.append(contentsOf: remaining.values.sorted { $0.title < $1.title })
        return result
    }

    mutating func setOrder(_ relativePaths: [String], for folder: String) {
        if relativePaths.isEmpty {
            folders[folder] = nil
        } else {
            folders[folder] = relativePaths
        }
    }

    mutating func move(folder: String, displayedPaths: [String], from source: IndexSet, to destination: Int) {
        var paths = displayedPaths
        let moving = source.sorted().compactMap { index -> String? in
            guard paths.indices.contains(index) else { return nil }
            return paths[index]
        }
        for index in source.sorted(by: >) where paths.indices.contains(index) {
            paths.remove(at: index)
        }
        let insertion = destination - source.filter { $0 < destination }.count
        let clamped = max(0, min(insertion, paths.count))
        paths.insert(contentsOf: moving, at: clamped)
        setOrder(paths, for: folder)
    }

    mutating func removeTrack(_ relativePath: String, folder: String) {
        guard var paths = folders[folder] else { return }
        paths.removeAll { $0 == relativePath }
        setOrder(paths, for: folder)
    }

    mutating func removeFolder(_ path: String) {
        folders = folders.filter { key, _ in
            key != path && !key.hasPrefix(path + "/")
        }
    }

    mutating func prune(keeping tracks: [Track]) {
        let valid = Set(tracks.map(\.relativePath))
        for (folder, paths) in folders {
            setOrder(paths.filter { valid.contains($0) }, for: folder)
        }
    }
}
