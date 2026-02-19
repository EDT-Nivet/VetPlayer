//
//  VetPlayerApp.swift
//  VetPlayer
//
//  Created by Tevin Jones on 2/19/26.
//

import SwiftUI
import SwiftData

@main
struct VetPlayerApp: App {
    @StateObject private var playerViewModel = AudioPlayerViewModel.shared
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(playerViewModel)
        }
        .modelContainer(for: [Album.self, Song.self])
    }
}
}
