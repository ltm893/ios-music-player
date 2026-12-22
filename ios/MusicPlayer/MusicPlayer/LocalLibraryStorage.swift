//
//  LocalLibraryStorage.swift
//  MusicPlayer
//
//  Path-safe helpers for deleting local MP3s and folders under Documents.
//

import Foundation

enum LocalLibraryStorage {

    /// Resolves a Documents-relative path. Rejects empty paths, `.` / `..`,
    /// and anything that would escape the Documents directory.
    static func resolvedURL(relativePath: String, documentsURL: URL) -> URL? {
        let trimmed = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return nil }

        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard !parts.isEmpty else { return nil }
        guard parts.allSatisfy({ $0 != "." && $0 != ".." && !$0.contains("/") }) else { return nil }

        let url = parts.reduce(documentsURL) { partial, part in
            partial.appendingPathComponent(part)
        }

        let docsPath = documentsURL.resolvingSymlinksInPath().standardizedFileURL.path
        let resolvedPath = url.resolvingSymlinksInPath().standardizedFileURL.path
        guard resolvedPath.hasPrefix(docsPath + "/") else { return nil }
        return url
    }

    /// True when `fileURL` is the folder itself or a descendant of it.
    static func isInside(_ fileURL: URL, folderURL: URL) -> Bool {
        let filePath = fileURL.resolvingSymlinksInPath().standardizedFileURL.path
        let folderPath = folderURL.resolvingSymlinksInPath().standardizedFileURL.path
        return filePath == folderPath || filePath.hasPrefix(folderPath + "/")
    }

    /// Removes empty parent directories up to, but not including, Documents.
    static func pruneEmptyParents(of itemURL: URL, documentsURL: URL) {
        let docsPath = documentsURL.resolvingSymlinksInPath().standardizedFileURL.path
        var directory = itemURL.deletingLastPathComponent()

        while true {
            let dirPath = directory.resolvingSymlinksInPath().standardizedFileURL.path
            guard dirPath.hasPrefix(docsPath + "/") else { break }

            let contents = (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )) ?? []
            guard contents.isEmpty else { break }

            try? FileManager.default.removeItem(at: directory)
            directory = directory.deletingLastPathComponent()
        }
    }
}
