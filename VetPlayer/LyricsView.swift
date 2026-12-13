//
//  LyricsView.swift
//  VetPlayer
//
//  Created by Tevin Jones on 12/11/26.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LyricsView: View {
    @Bindable var song: Song
    @EnvironmentObject var vm: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    
    @State private var isEditing = false
    @State private var isImportingLRC = false
    
    private var lines: [LyricLine] {
        parseLyrics(song.lyrics)
    }
    
    private var isSynced: Bool {
        lines.contains { $0.time != nil }
    }
    
    private var activeLineID: UUID? {
        guard isSynced, vm.currentSong?.id == song.id else { return nil }
        return lines.last(where: { ($0.time ?? .infinity) <= vm.currentTime })?.id
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                ArtworkThumbnail(id: song.id.uuidString, data: song.artworkData ?? song.albums.first?.artworkData, icon: "music.note", size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.headline).lineLimit(1)
                    Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                
                Button(action: { isImportingLRC = true }) {
                    Label("Import .lrc", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.bordered)
                .appTooltip("Import a synced .lrc or .txt lyrics file")
                
                Button(isEditing ? "Save" : "Edit") {
                    if isEditing { try? modelContext.save() }
                    isEditing.toggle()
                }
                .buttonStyle(.borderedProminent)
                
                Button("Close") { dismiss() }
            }
            .padding()
            .background(.ultraThinMaterial)
            
            Divider()
            
            // Body
            if isEditing {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tip: Use [mm:ss.xx] at the start of each line for dynamic synced lyrics (e.g., [00:12.50] First line).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $song.lyrics)
                        .font(.system(.body, design: .monospaced))
                        .padding(4)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.25)))
                }
                .padding()
            } else if lines.isEmpty {
                ContentUnavailableView(
                    "No Lyrics Added",
                    systemImage: "quote.bubble",
                    description: Text("Click Edit to paste lyrics or Import .lrc to load synced lyrics.")
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(lines) { line in
                                let isActive = (line.id == activeLineID)
                                Text(line.text)
                                    .font(.system(size: isActive ? 22 : 17, weight: isActive ? .bold : .medium))
                                    .foregroundStyle(isActive ? theme.accentColor : (isSynced ? .secondary : .primary))
                                    .scaleEffect(isActive ? 1.02 : 1.0, anchor: .leading)
                                    .animation(.easeInOut(duration: 0.2), value: isActive)
                                    .id(line.id)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        if let targetTime = line.time, vm.currentSong?.id == song.id {
                                            vm.seek(to: targetTime)
                                        }
                                    }
                            }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: activeLineID) { _, newID in
                        if let id = newID {
                            withAnimation(.easeInOut(duration: 0.35)) {
                                proxy.scrollTo(id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .frame(minWidth: 420, minHeight: 460)
        .fileImporter(
            isPresented: $isImportingLRC,
            allowedContentTypes: [UTType(filenameExtension: "lrc") ?? .plainText, .plainText]
        ) { result in
            if case .success(let url) = result, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    song.lyrics = text
                    try? modelContext.save()
                }
            }
        }
    }
}
