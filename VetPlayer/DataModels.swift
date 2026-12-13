//
//  DataModels.swift
//  VetPlayer
//
//  Created by Tevin Jones on 2/19/26.
//

import Foundation
import SwiftData
import SwiftUI

#if os(macOS)
typealias PlatformImage = NSImage
#else
typealias PlatformImage = UIImage
#endif

// MARK: - Fast In-Memory Image Cache
final class ArtworkCache {
    static let shared = ArtworkCache()
    private let cache = NSCache<NSString, PlatformImage>()
    
    func image(for key: String, data: Data?) -> PlatformImage? {
        guard let data = data else { return nil }
        let cacheKey = key as NSString
        if let cached = cache.object(forKey: cacheKey) {
            return cached
        }
        guard let decoded = PlatformImage(data: data) else { return nil }
        cache.setObject(decoded, forKey: cacheKey)
        return decoded
    }
    
    func invalidate(for key: String) {
        cache.removeObject(forKey: key as NSString)
    }
}

// MARK: - SwiftData Models
@Model
class Album: Identifiable {
    @Attribute(.unique) var id: UUID = UUID()
    var name: String
    var artist: String
    var year: String
    var dateCreated: Date
    @Attribute(.externalStorage) var artworkData: Data?
    @Relationship(inverse: \Song.albums) var songs: [Song] = []
    var songOrder: [UUID] = []
    
    init(name: String, artist: String = "Various Artists", year: String = "", artworkData: Data? = nil) {
        self.name = name
        self.artist = artist
        self.year = year
        self.dateCreated = Date()
        self.artworkData = artworkData
    }
    
    var orderedSongs: [Song] {
        let map = Dictionary(uniqueKeysWithValues: songs.map { ($0.id, $0) })
        var result = songOrder.compactMap { map[$0] }
        let existingIDs = Set(result.map { $0.id })
        let remaining = songs.filter { !existingIDs.contains($0.id) }
        result.append(contentsOf: remaining)
        return result
    }
    
    var totalDuration: TimeInterval {
        songs.filter { !$0.isDivider }.reduce(0) { $0 + $1.duration }
    }
    
    var trackCount: Int {
        songs.filter { !$0.isDivider }.count
    }
}

@Model
class Song: Identifiable {
    @Attribute(.unique) var id: UUID = UUID()
    var title: String
    var artist: String
    var year: String
    var dateAdded: Date = Date()
    var fileName: String
    var duration: TimeInterval
    var isDivider: Bool = false
    var isFavorite: Bool = false
    var lyrics: String = ""
    var videoFileName: String? = nil
    @Attribute(.externalStorage) var artworkData: Data?
    var albums: [Album] = []

    
    init(
        title: String,
        artist: String = "Unknown Artist",
        year: String = "",
        dateAdded: Date = Date(),
        fileName: String = "",
        duration: TimeInterval = 0.0,
        isDivider: Bool = false,
        isFavorite: Bool = false,
        lyrics: String = "",
        videoFileName: String? = nil,
        artworkData: Data? = nil,
    ) {
        self.title = title
        self.artist = artist
        self.year = year
        self.dateAdded = dateAdded
        self.fileName = fileName
        self.duration = duration
        self.isDivider = isDivider
        self.isFavorite = isFavorite
        self.lyrics = lyrics
        self.videoFileName = videoFileName
        self.artworkData = artworkData
    }
}

// MARK: - Unified Sorting
enum LibrarySortField: String, CaseIterable, Identifiable {
    case custom = "Custom Sequence"
    case title = "Title"
    case artist = "Artist"
    case year = "Year"
    case dateAdded = "Date Added"
    
    var id: String { rawValue }
}

func sortSongs(
    _ songs: [Song],
    by field: LibrarySortField,
    ascending: Bool,
    customOrdered: [Song]? = nil
) -> [Song] {
    if field == .custom, let custom = customOrdered {
        return custom
    }
    
    let playable = songs.filter { !$0.isDivider }
    return playable.sorted { a, b in
        let result: Bool
        switch field {
        case .custom, .title:
            result = a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        case .artist:
            if a.artist.localizedCaseInsensitiveCompare(b.artist) == .orderedSame {
                result = a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            } else {
                result = a.artist.localizedCaseInsensitiveCompare(b.artist) == .orderedAscending
            }
        case .year:
            let yA = Int(a.year) ?? 0
            let yB = Int(b.year) ?? 0
            result = yA == yB
                ? a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
                : yA < yB
        case .dateAdded:
            result = a.dateAdded < b.dateAdded
        }
        return ascending ? result : !result
    }
}

// MARK: - Dynamic Lyrics (.lrc) Parser
struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval? // nil for plain unsynced text
    let text: String
}

func parseLyrics(_ raw: String) -> [LyricLine] {
    let lines = raw.components(separatedBy: .newlines)
    var parsed: [LyricLine] = []
    let regex = try? NSRegularExpression(pattern: #"^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$"#)
    
    for line in lines {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { continue }
        
        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        if let match = regex?.firstMatch(in: trimmed, range: nsRange),
           let minRange = Range(match.range(at: 1), in: trimmed),
           let secRange = Range(match.range(at: 2), in: trimmed),
           let textRange = Range(match.range(at: 3), in: trimmed),
           let minutes = Double(trimmed[minRange]),
           let seconds = Double(trimmed[secRange]) {
            let timestamp = (minutes * 60.0) + seconds
            let text = String(trimmed[textRange])
            if !text.isEmpty {
                parsed.append(LyricLine(time: timestamp, text: text))
            }
        } else {
            parsed.append(LyricLine(time: nil, text: trimmed))
        }
    }
    return parsed
}

