//
//  LibrarySearch.swift
//  MusicPlayer
//
//  Case-insensitive song search for the local library and cloud catalog.
//

import Foundation

enum LibrarySearch {

    static func normalizedQuery(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func matches(_ query: String, fields: [String?]) -> Bool {
        let needle = normalizedQuery(query)
        guard !needle.isEmpty else { return true }
        return fields.contains { field in
            guard let field, !field.isEmpty else { return false }
            return field.localizedCaseInsensitiveContains(needle)
        }
    }

    static func localTracks(_ tracks: [Track], query: String) -> [Track] {
        tracks
            .filter { matches(query, fields: [$0.title, $0.relativePath, $0.folder]) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func cloudFiles(_ files: [CloudFile], query: String) -> [CloudFile] {
        files
            .filter(\.isMp3)
            .filter {
                matches(
                    query,
                    fields: [$0.displayTitle, $0.name, $0.musicRelativePath, $0.musicRelativeFolder, $0.key]
                )
            }
            .sorted { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }
    }
}
