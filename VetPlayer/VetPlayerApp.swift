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
    @StateObject private var themeManager = ThemeManager.shared
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(playerViewModel)
                .environmentObject(themeManager)
                .tint(themeManager.accentColor)
                .fontDesign(themeManager.fontDesign)
        }
        .modelContainer(for: [Album.self, Song.self])
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Zoom In") { themeManager.zoomIn() }
                    .keyboardShortcut("+", modifiers: .command)
                Button("Zoom Out") { themeManager.zoomOut() }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Actual Size") { themeManager.resetZoom() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
                Toggle("Show Button Tooltips", isOn: $themeManager.showTooltips)
            }
        }
        
        #if os(macOS)
        Window("Mini Player", id: "mini-player") {
            MiniPlayerView()
                .environmentObject(playerViewModel)
                .environmentObject(themeManager)
                .tint(themeManager.accentColor)
                .fontDesign(themeManager.fontDesign)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultSize(width: 280, height: 140)
        #endif
    }
}
