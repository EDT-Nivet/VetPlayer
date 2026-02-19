//
//  DataModels.swift
//  VetPlayer
//
//  Created by Tevin Jones on 2/19/26.
//

import Foundation
import SwiftData
import SwiftUI

@Model
class Album: Identifiable {
    var id: UUID
    var name: String
    var dateCreated: Date
    @Attribute(.externalStorage) var artworkData: Data?
    @Relationship(deleteRule: .cascade, inverse: \Song.album) var songs: [Song] = []
    
    init(name: String, artworkData: Data? = nil) {
        self.id = UUID()
        self.name = name
        self.dateCreated = Date()
        self.artworkData = artworkData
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
    var id: UUID
    var title: String
    var artist: String
    var fileName: String
    var duration: TimeInterval
    var sortIndex: Int
    var isDivider: Bool = false
    @Attribute(.externalStorage) var artworkData: Data?
    var album: Album?
    
    init(
        title: String,
        artist: String = "Unknown Artist",
        fileName: String = "",
        duration: TimeInterval = 0.0,
        sortIndex: Int = 0,
        isDivider: Bool = false,
        artworkData: Data? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.artist = artist
        self.fileName = fileName
        self.duration = duration
        self.sortIndex = sortIndex
        self.isDivider = isDivider
        self.artworkData = artworkData
    }
}

// MARK: - Cross-Platform Image & Time Helpers

extension Image {
    init?(data: Data?) {
        guard let data = data else { return nil }
        #if os(macOS)
        guard let nsImage = NSImage(data: data) else { return nil }
        self.init(nsImage: nsImage)
        #else
        guard let uiImage = UIImage(data: data) else { return nil }
        self.init(uiImage: uiImage)
        #endif
    }
}

func formatTime(_ time: TimeInterval) -> String {
    guard time.isFinite && !time.isNaN && time >= 0 else { return "0:00" }
    let totalSeconds = Int(time)
    let hours = totalSeconds / 3600
    let minutes = (totalSeconds % 3600) / 60
    let seconds = totalSeconds % 60
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
    } else {
        return String(format: "%d:%02d", minutes, seconds)
    }
}
