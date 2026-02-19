import SwiftUI
import SwiftData
import AVFoundation
import UniformTypeIdentifiers

enum SongSortOption: String, CaseIterable {
    case custom = "Custom Sequence"
    case titleAsc = "Title (A-Z)"
    case titleDesc = "Title (Z-A)"
}

// MARK: - MAIN CONTENT VIEW
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    
    @Query(sort: \Album.dateCreated, order: .reverse) private var albums: [Album]
    @Query(sort: \Song.title) private var allSongs: [Song]
    
    @State private var isCreatingAlbum = false
    @State private var isImportingLibrary = false
    @State private var newAlbumName = ""
    
    // Artwork picker state for Albums
    @State private var albumForArtwork: Album?
    @State private var isPickingAlbumArtwork = false
    
    var playableSongsCount: Int {
        allSongs.filter { !$0.isDivider }.count
    }
    
    var body: some View {
        VStack(spacing: 0) {
            NavigationStack {
                List {
                    Section("Library") {
                        NavigationLink(destination: AllSongsView()) {
                            HStack(spacing: 12) {
                                Image(systemName: "music.note.list")
                                    .font(.title3)
                                    .foregroundStyle(.blue)
                                    .frame(width: 36, height: 36)
                                    .background(Color.blue.opacity(0.12))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                
                                VStack(alignment: .leading) {
                                    Text("All Songs").font(.headline)
                                    Text("\(playableSongsCount) tracks").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    
                    Section("Albums") {
                        if albums.isEmpty {
                            Text("No albums created yet")
                                .foregroundStyle(.secondary)
                                .italic()
                        } else {
                            ForEach(albums) { album in
                                NavigationLink(destination: AlbumDetailView(album: album)) {
                                    HStack(spacing: 12) {
                                        ArtworkThumbnail(data: album.artworkData, icon: "opticaldisc", size: 42)
                                        
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(album.name).font(.headline)
                                            Text("\(album.trackCount) tracks • \(formatTime(album.totalDuration))")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                                .contextMenu {
                                    Button("Set Album Artwork...", systemImage: "photo") {
                                        albumForArtwork = album
                                        isPickingAlbumArtwork = true
                                    }
                                    Divider()
                                    Button("Delete Album", systemImage: "trash", role: .destructive) {
                                        modelContext.delete(album)
                                        try? modelContext.save()
                                    }
                                }
                            }
                            .onDelete(perform: deleteAlbums)
                        }
                    }
                }
                .navigationTitle("VetPlayer")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: { isImportingLibrary = true }) {
                            Label("Add Music", systemImage: "plus")
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: { isCreatingAlbum = true }) {
                            Label("New Album", systemImage: "folder.badge.plus")
                        }
                    }
                }
            }
            
            // PERSISTENT BOTTOM PLAYER BAR (Stays visible across all views)
            if playerViewModel.currentSong != nil {
                Divider()
                PlayerControlView(vm: playerViewModel)
            }
        }
        .alert("New Album", isPresented: $isCreatingAlbum) {
            TextField("Album Name", text: $newAlbumName)
            Button("Cancel", role: .cancel) { newAlbumName = "" }
            Button("Create") {
                guard !newAlbumName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                modelContext.insert(Album(name: newAlbumName))
                try? modelContext.save()
                newAlbumName = ""
            }
        }
        .fileImporter(isPresented: $isImportingLibrary, allowedContentTypes: [UTType.audio], allowsMultipleSelection: true) { result in
            importAudioFiles(result: result, to: nil, context: modelContext)
        }
        .fileImporter(isPresented: $isPickingAlbumArtwork, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, let album = albumForArtwork {
                if url.startAccessingSecurityScopedResource() {
                    defer { url.stopAccessingSecurityScopedResource() }
                    album.artworkData = try? Data(contentsOf: url)
                    try? modelContext.save()
                }
            }
        }
    }
    
    private func deleteAlbums(offsets: IndexSet) {
        withAnimation {
            for index in offsets { modelContext.delete(albums[index]) }
            try? modelContext.save()
        }
    }
}

// MARK: - ALBUM DETAIL VIEW
struct AlbumDetailView: View {
    @Bindable var album: Album
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.modelContext) private var modelContext
    
    @State private var sortOption: SongSortOption = .custom
    @State private var isImporting = false
    
    // Divider state
    @State private var isAddingDivider = false
    @State private var newDividerName = ""
    
    // Move to position state
    @State private var showMoveAlert = false
    @State private var moveTargetPosition = ""
    @State private var songToMove: Song?
    
    // Artwork state
    @State private var isPickingAlbumArt = false
    @State private var songForArtwork: Song?
    @State private var isPickingSongArt = false
    
    var displayedItems: [Song] {
        switch sortOption {
        case .custom:
            return album.songs.sorted { $0.sortIndex < $1.sortIndex }
        case .titleAsc:
            return album.songs.filter { !$0.isDivider }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .titleDesc:
            return album.songs.filter { !$0.isDivider }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }
    
    // Calculates track number while ignoring section dividers
    private func trackNumber(for item: Song, in list: [Song]) -> Int {
        var count = 0
        for s in list {
            if !s.isDivider { count += 1 }
            if s.id == item.id { return count }
        }
        return count
    }
    
    var body: some View {
        let items = displayedItems
        
        List {
            // ALBUM HEADER
            Section {
                HStack(spacing: 16) {
                    ArtworkThumbnail(data: album.artworkData, icon: "opticaldisc", size: 88)
                        .onTapGesture { isPickingAlbumArt = true }
                        .help("Click to change album artwork")
                    
                    VStack(alignment: .leading, spacing: 6) {
                        Text(album.name)
                            .font(.title2.bold())
                        Text("\(album.trackCount) Tracks • \(formatTime(album.totalDuration))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        
                        HStack(spacing: 10) {
                            Button(action: {
                                if let first = items.first(where: { !$0.isDivider }) {
                                    playerViewModel.play(song: first, context: items)
                                }
                            }) {
                                Label("Play", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            
                            Button(action: {
                                playerViewModel.isShuffled = true
                                if let random = items.filter({ !$0.isDivider }).randomElement() {
                                    playerViewModel.play(song: random, context: items)
                                }
                            }) {
                                Label("Shuffle", systemImage: "shuffle")
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 8)
            }
            
            // TRACKS & DIVIDERS
            Section {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if item.isDivider {
                        // NAMED SECTION DIVIDER
                        HStack {
                            Text(item.title.uppercased())
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                                .tracking(1.2)
                            VStack { Divider() }
                            if sortOption == .custom {
                                ReorderButtons(index: index, count: items.count) { dir in
                                    moveItem(item, direction: dir)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .contextMenu {
                            if sortOption == .custom {
                                Button("Move to Position #...", systemImage: "number") {
                                    songToMove = item
                                    moveTargetPosition = ""
                                    showMoveAlert = true
                                }
                            }
                            Button("Delete Divider", systemImage: "trash", role: .destructive) {
                                modelContext.delete(item)
                                try? modelContext.save()
                            }
                        }
                    } else {
                        // SONG ROW
                        HStack(spacing: 12) {
                            Text("\(trackNumber(for: item, in: items))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 22, alignment: .trailing)
                            
                            ArtworkThumbnail(data: item.artworkData ?? album.artworkData, icon: "music.note", size: 36)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.headline)
                                    .foregroundStyle(playerViewModel.currentSong?.id == item.id ? .blue : .primary)
                                Text(item.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer()
                            
                            Text(formatTime(item.duration))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            
                            if playerViewModel.currentSong?.id == item.id {
                                Image(systemName: "waveform")
                                    .foregroundStyle(.blue)
                            }
                            
                            if sortOption == .custom {
                                ReorderButtons(index: index, count: items.count) { dir in
                                    moveItem(item, direction: dir)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            playerViewModel.play(song: item, context: items)
                        }
                        .contextMenu {
                            if sortOption == .custom {
                                Button("Move to Position #...", systemImage: "number") {
                                    songToMove = item
                                    moveTargetPosition = ""
                                    showMoveAlert = true
                                }
                            }
                            Button("Set Song Artwork...", systemImage: "photo") {
                                songForArtwork = item
                                isPickingSongArt = true
                            }
                            Divider()
                            Button("Remove from Album", systemImage: "minus.circle", role: .destructive) {
                                item.album = nil
                                try? modelContext.save()
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(album.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Sort By", selection: $sortOption) {
                        ForEach(SongSortOption.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { isAddingDivider = true }) {
                    Label("Add Divider", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { isImporting = true }) {
                    Label("Add Songs", systemImage: "plus")
                }
            }
        }
        .alert("New Section Divider", isPresented: $isAddingDivider) {
            TextField("Section Name (e.g. Side B)", text: $newDividerName)
            Button("Cancel", role: .cancel) { newDividerName = "" }
            Button("Add") {
                guard !newDividerName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let divider = Song(title: newDividerName, sortIndex: album.songs.count, isDivider: true)
                divider.album = album
                modelContext.insert(divider)
                try? modelContext.save()
                newDividerName = ""
            }
        }
        .alert("Reorder Item", isPresented: $showMoveAlert) {
            TextField("Position (e.g. 1)", text: $moveTargetPosition)
            Button("Move") {
                if let target = Int(moveTargetPosition), let item = songToMove {
                    moveItemToPosition(item: item, target: target)
                }
            }
            Button("Cancel", role: .cancel) { }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [UTType.audio], allowsMultipleSelection: true) { result in
            importAudioFiles(result: result, to: album, context: modelContext)
        }
        .fileImporter(isPresented: $isPickingAlbumArt, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                album.artworkData = try? Data(contentsOf: url)
                try? modelContext.save()
            }
        }
        .fileImporter(isPresented: $isPickingSongArt, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, let song = songForArtwork, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                song.artworkData = try? Data(contentsOf: url)
                try? modelContext.save()
            }
        }
    }
    
    private func moveItem(_ item: Song, direction: Int) {
        var sorted = album.songs.sorted { $0.sortIndex < $1.sortIndex }
        guard let currentIndex = sorted.firstIndex(where: { $0.id == item.id }) else { return }
        let newIndex = currentIndex + direction
        if newIndex >= 0 && newIndex < sorted.count {
            sorted.swapAt(currentIndex, newIndex)
            for (idx, s) in sorted.enumerated() { s.sortIndex = idx }
            try? modelContext.save()
        }
    }
    
    private func moveItemToPosition(item: Song, target: Int) {
        var sorted = album.songs.sorted { $0.sortIndex < $1.sortIndex }
        guard let currentIndex = sorted.firstIndex(where: { $0.id == item.id }) else { return }
        let targetIndex = max(0, min(target - 1, sorted.count - 1))
        let moved = sorted.remove(at: currentIndex)
        sorted.insert(moved, at: targetIndex)
        for (idx, s) in sorted.enumerated() { s.sortIndex = idx }
        try? modelContext.save()
    }
}

// MARK: - ALL SONGS VIEW
struct AllSongsView: View {
    @Query(sort: \Song.title) var songs: [Song]
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.modelContext) private var modelContext
    
    @State private var sortAscending = true
    @State private var songForArtwork: Song?
    @State private var isPickingSongArt = false
    
    var playableSongs: [Song] {
        let filtered = songs.filter { !$0.isDivider }
        return sortAscending
            ? filtered.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            : filtered.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
    }
    
    var body: some View {
        let list = playableSongs
        List {
            if list.isEmpty {
                ContentUnavailableView("No Music", systemImage: "music.note", description: Text("Tap + on the home screen to add songs."))
            } else {
                ForEach(list) { song in
                    HStack(spacing: 12) {
                        ArtworkThumbnail(data: song.artworkData ?? song.album?.artworkData, icon: "music.note", size: 38)
                        VStack(alignment: .leading) {
                            Text(song.title)
                                .font(.headline)
                                .foregroundStyle(playerViewModel.currentSong?.id == song.id ? .blue : .primary)
                            Text(song.artist).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(formatTime(song.duration))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if playerViewModel.currentSong?.id == song.id {
                            Image(systemName: "waveform").foregroundStyle(.blue)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        playerViewModel.play(song: song, context: list)
                    }
                    .contextMenu {
                        Button("Set Song Artwork...", systemImage: "photo") {
                            songForArtwork = song
                            isPickingSongArt = true
                        }
                        Divider()
                        Button("Delete from Library", systemImage: "trash", role: .destructive) {
                            deleteSongForever(song)
                        }
                    }
                }
            }
        }
        .navigationTitle("All Songs")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { sortAscending.toggle() }) {
                    Label(sortAscending ? "A-Z" : "Z-A", systemImage: "arrow.up.arrow.down")
                }
            }
        }
        .fileImporter(isPresented: $isPickingSongArt, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, let song = songForArtwork, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                song.artworkData = try? Data(contentsOf: url)
                try? modelContext.save()
            }
        }
    }
    
    private func deleteSongForever(_ song: Song) {
        let fileManager = FileManager.default
        if let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? fileManager.removeItem(at: docs.appendingPathComponent(song.fileName))
        }
        modelContext.delete(song)
        try? modelContext.save()
    }
}

// MARK: - PERSISTENT PLAYER CONTROL BAR
struct PlayerControlView: View {
    @ObservedObject var vm: AudioPlayerViewModel
    
    var body: some View {
        VStack(spacing: 8) {
            // Progress Bar & Timestamps
            HStack(spacing: 10) {
                Text(formatTime(vm.currentTime))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
                
                Slider(
                    value: Binding(get: { vm.currentTime }, set: { vm.seek(to: $0) }),
                    in: 0...max(vm.duration, 1)
                )
                
                Text(formatTime(vm.duration))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .leading)
            }
            .padding(.horizontal)
            
            // Track Info, Playback Controls, & Volume
            HStack {
                // Left: Artwork & Title
                if let song = vm.currentSong {
                    HStack(spacing: 10) {
                        ArtworkThumbnail(data: song.artworkData ?? song.album?.artworkData, icon: "music.note", size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title)
                                .font(.subheadline.bold())
                                .lineLimit(1)
                            Text(song.album?.name ?? song.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: 200, alignment: .leading)
                }
                
                Spacer()
                
                // Center: Controls
                HStack(spacing: 22) {
                    Button(action: { vm.toggleShuffle() }) {
                        Image(systemName: "shuffle")
                            .foregroundStyle(vm.isShuffled ? .blue : .secondary)
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { vm.playPrevious() }) {
                        Image(systemName: "backward.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { vm.togglePlayPause() }) {
                        Image(systemName: vm.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 36))
                    }
                    .buttonStyle(.plain)
                    
                    Button(action: { vm.playNext() }) {
                        Image(systemName: "forward.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                }
                
                Spacer()
                
                // Right: Volume Slider
                HStack(spacing: 6) {
                    Image(systemName: vm.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $vm.volume, in: 0...1)
                        .frame(width: 85)
                }
                .frame(maxWidth: 130, alignment: .trailing)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }
}

// MARK: - REUSABLE COMPONENTS & SHARED IMPORT

struct ArtworkThumbnail: View {
    let data: Data?
    let icon: String
    let size: CGFloat
    
    var body: some View {
        if let image = Image(data: data) {
            image
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            Image(systemName: icon)
                .font(.system(size: size * 0.45))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .background(Color.gray.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct ReorderButtons: View {
    let index: Int
    let count: Int
    let onMove: (Int) -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Button(action: { onMove(-1) }) {
                Image(systemName: "chevron.up").font(.caption.bold())
            }
            .buttonStyle(.plain)
            .opacity(index > 0 ? 1 : 0.2)
            .disabled(index == 0)
            
            Button(action: { onMove(1) }) {
                Image(systemName: "chevron.down").font(.caption.bold())
            }
            .buttonStyle(.plain)
            .opacity(index < count - 1 ? 1 : 0.2)
            .disabled(index >= count - 1)
        }
        .padding(.leading, 6)
    }
}

func importAudioFiles(result: Result<[URL], Error>, to album: Album?, context: ModelContext) {
    guard case .success(let urls) = result else { return }
    let fileManager = FileManager.default
    guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
    
    for url in urls {
        guard url.startAccessingSecurityScopedResource() else { continue }
        defer { url.stopAccessingSecurityScopedResource() }
        
        let fileName = url.lastPathComponent
        let destination = docs.appendingPathComponent(fileName)
        
        if !fileManager.fileExists(atPath: destination.path) {
            try? fileManager.copyItem(at: url, to: destination)
        }
        
        // Extract audio duration on import
        let duration = (try? AVAudioPlayer(contentsOf: destination).duration) ?? 0.0
        let cleanTitle = url.deletingPathExtension().lastPathComponent
        let sortIndex = album?.songs.count ?? 0
        
        let newSong = Song(title: cleanTitle, fileName: fileName, duration: duration, sortIndex: sortIndex)
        newSong.album = album
        context.insert(newSong)
    }
    try? context.save()
}
