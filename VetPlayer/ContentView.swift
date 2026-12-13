import SwiftUI
import SwiftData
import AVFoundation
import UniformTypeIdentifiers

// MARK: - MAIN CONTENT VIEW
enum SidebarSelection: Hashable {
    case home
    case allSongs
    case favorites
    case album(Album)
}

// MARK: - MAIN CONTENT VIEW (3-COLUMN STUDIO LAYOUT)
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    
    @Query(sort: \Album.dateCreated, order: .reverse) private var albums: [Album]
    @Query(sort: \Song.dateAdded, order: .reverse) private var allSongs: [Song]
    
    @State private var selection: SidebarSelection? = .home
    @State private var showQueuePanel = true
    @State private var searchText = ""
    
    @State private var isCreatingAlbum = false
    @State private var isImportingLibrary = false
    @State private var isShowingSettings = false
    @State private var newAlbumName = ""
    @State private var albumToEdit: Album?
    
    var playableSongs: [Song] { allSongs.filter { !$0.isDivider } }
    var favoriteCount: Int { playableSongs.filter { $0.isFavorite }.count }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                NavigationSplitView {
                    // LEFT SIDEBAR
                    List(selection: $selection) {
                        Section("Discover") {
                            Label("Home", systemImage: "house.fill")
                                .tag(SidebarSelection.home)
                        }
                        
                        Section("Library") {
                            HStack {
                                Label("All Songs", systemImage: "music.note.list")
                                Spacer()
                                Text("\(playableSongs.count)").font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(SidebarSelection.allSongs)
                            
                            HStack {
                                Label("Favorites", systemImage: "heart.fill")
                                    .foregroundStyle(.pink)
                                Spacer()
                                Text("\(favoriteCount)").font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(SidebarSelection.favorites)
                        }
                        
                        Section("Albums") {
                            ForEach(albums) { album in
                                HStack(spacing: 8) {
                                    ArtworkThumbnail(id: album.id.uuidString, data: album.artworkData, icon: "opticaldisc", size: 22)
                                    Text(album.name).lineLimit(1)
                                }
                                .tag(SidebarSelection.album(album))
                                .contextMenu {
                                    Button("Edit Album Info...", systemImage: "pencil") { albumToEdit = album }
                                    Divider()
                                    Button("Delete Album", systemImage: "trash", role: .destructive) {
                                        if selection == .album(album) { selection = .home }
                                        modelContext.delete(album)
                                        try? modelContext.save()
                                    }
                                }
                            }
                        }
                    }
                    .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 260)
                    .listStyle(.sidebar)
                } detail: {
                    // CENTRAL STAGE
                    Group {
                        switch selection {
                        case .home, .none:
                            HomeDashboardView(
                                albums: albums,
                                recentSongs: Array(playableSongs.prefix(8)),
                                onSelectAlbum: { selection = .album($0) }
                            )
                        case .allSongs:
                            AllSongsView()
                        case .favorites:
                            FavoritesView()
                        case .album(let album):
                            AlbumDetailView(album: album)
                        }
                    }
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: { isShowingSettings = true }) {
                                Label("Appearance", systemImage: "paintbrush")
                            }
                            .appTooltip("Theme, Crossfade, Zoom & Tooltips")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: { isImportingLibrary = true }) {
                                Label("Add Music", systemImage: "plus")
                            }
                            .appTooltip("Import audio files")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: { isCreatingAlbum = true }) {
                                Label("New Album", systemImage: "folder.badge.plus")
                            }
                            .appTooltip("Create a new album")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: { withAnimation { showQueuePanel.toggle() } }) {
                                Label("Queue", systemImage: "sidebar.right")
                            }
                            .appTooltip("Toggle Now Playing & Queue Panel")
                        }
                    }
                }
                
                // RIGHT-SIDE NOW PLAYING & QUEUE PANEL
                if showQueuePanel {
                    Divider()
                    RightQueuePanel()
                        .frame(width: 260)
                        .transition(.move(edge: .trailing))
                }
            }
            
            // FLOATING GLASS PLAYER DOCK
            if playerViewModel.currentSong != nil {
                PlayerControlView(vm: playerViewModel)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
        }
        .sheet(isPresented: $isShowingSettings) { ThemeSettingsSheet() }
        .sheet(item: $albumToEdit) { album in EditAlbumSheet(album: album) }
        .alert("New Album", isPresented: $isCreatingAlbum) {
            TextField("Album Name", text: $newAlbumName)
            Button("Cancel", role: .cancel) { newAlbumName = "" }
            Button("Create") {
                guard !newAlbumName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let newAlbum = Album(name: newAlbumName)
                modelContext.insert(newAlbum)
                try? modelContext.save()
                selection = .album(newAlbum)
                newAlbumName = ""
            }
        }
        .fileImporter(isPresented: $isImportingLibrary, allowedContentTypes: [UTType.audio], allowsMultipleSelection: true) { result in
            Task { await importAudioFiles(result: result, to: nil, context: modelContext) }
        }
    }
}

// MARK: - HOME DASHBOARD (HERO BANNER + ALBUM SHELF + RECENTLY ADDED)
struct HomeDashboardView: View {
    let albums: [Album]
    let recentSongs: [Song]
    let onSelectAlbum: (Album) -> Void
    
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    
    var featuredAlbum: Album? { albums.first }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                // HERO BANNER
                if let hero = featuredAlbum {
                    ZStack(alignment: .leading) {
                        ArtworkThumbnail(id: hero.id.uuidString, data: hero.artworkData, icon: "opticaldisc", size: 400)
                            .frame(maxWidth: .infinity, maxHeight: 200)
                            .clipped()
                            .blur(radius: 28)
                            .overlay(
                                LinearGradient(
                                    colors: [.black.opacity(0.75), theme.accentColor.opacity(0.35), .black.opacity(0.6)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                        
                        HStack(spacing: 20) {
                            ArtworkThumbnail(id: hero.id.uuidString, data: hero.artworkData, icon: "opticaldisc", size: 136 * theme.uiScale)
                                .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                            
                            VStack(alignment: .leading, spacing: 6) {
                                Text("FEATURED ALBUM")
                                    .font(.caption.bold())
                                    .tracking(1.5)
                                    .foregroundStyle(.white.opacity(0.75))
                                
                                Text(hero.name)
                                    .font(.system(size: 28 * theme.uiScale, weight: .bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                
                                Text("\(hero.artist) • \(hero.trackCount) tracks • \(formatTime(hero.totalDuration))")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.8))
                                
                                HStack(spacing: 12) {
                                    Button(action: {
                                        let list = hero.orderedSongs
                                        if let first = list.first(where: { !$0.isDivider }) {
                                            playerViewModel.play(song: first, context: list)
                                        }
                                    }) {
                                        Label("Play Now", systemImage: "play.fill")
                                            .padding(.horizontal, 6)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    
                                    Button("Open Album") { onSelectAlbum(hero) }
                                        .buttonStyle(.bordered)
                                        .tint(.white)
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(24)
                    }
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius + 6))
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
                }
                
                // HORIZONTAL ALBUM SHELF
                if !albums.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Your Albums")
                            .font(.title3.bold())
                        
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 18) {
                                ForEach(albums) { album in
                                    AlbumShelfCard(album: album, scale: theme.uiScale)
                                        .onTapGesture { onSelectAlbum(album) }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                
                // RECENTLY ADDED TRACKS
                if !recentSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recently Added")
                            .font(.title3.bold())
                        
                        VStack(spacing: 6) {
                            ForEach(recentSongs) { song in
                                SongRowView(
                                    song: song,
                                    albumFallbackArt: song.albums.first?.artworkData,
                                    trackNumber: nil,
                                    isPlaying: playerViewModel.currentSong?.id == song.id
                                ) { EmptyView() }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: theme.cornerRadius)
                                        .fill(playerViewModel.currentSong?.id == song.id ? theme.accentColor.opacity(0.12) : Color.primary.opacity(0.03))
                                )
                                .onTapGesture {
                                    playerViewModel.play(song: song, context: recentSongs)
                                }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("Welcome to VetPlayer", systemImage: "waveform.circle", description: Text("Click + in the top bar to import local tracks or create your first album."))
                        .padding(.top, 40)
                }
            }
            .padding(24)
        }
        .navigationTitle("Home")
    }
}

// MARK: - RIGHT-SIDE NOW PLAYING & LIVE QUEUE PANEL
struct RightQueuePanel: View {
    @EnvironmentObject var vm: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    
    var body: some View {
        VStack(spacing: 16) {
            Text("NOW PLAYING")
                .font(.caption.bold())
                .tracking(1.4)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 14)
            
            if let song = vm.currentSong {
                VinylArtworkView(
                    id: song.id.uuidString,
                    data: song.artworkData ?? song.albums.first?.artworkData,
                    isPlaying: vm.isPlaying,
                    size: 164
                )
                .padding(.vertical, 4)
                
                VStack(spacing: 3) {
                    Text(song.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "opticaldisc")
                        .font(.system(size: 56))
                        .foregroundStyle(.secondary.opacity(0.3))
                    Text("Nothing Playing")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(height: 180)
            }
            
            Divider()
            
            Text("UP NEXT")
                .font(.caption.bold())
                .tracking(1.4)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            if vm.activeQueue.isEmpty {
                Text("Queue is empty")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(vm.activeQueue) { queuedSong in
                            let isCurrent = vm.currentSong?.id == queuedSong.id
                            HStack(spacing: 10) {
                                ArtworkThumbnail(
                                    id: queuedSong.id.uuidString,
                                    data: queuedSong.artworkData ?? queuedSong.albums.first?.artworkData,
                                    icon: "music.note",
                                    size: 32
                                )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(queuedSong.title)
                                        .font(.caption.weight(isCurrent ? .bold : .medium))
                                        .foregroundStyle(isCurrent ? theme.accentColor : .primary)
                                        .lineLimit(1)
                                    Text(queuedSong.artist)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if isCurrent {
                                    Image(systemName: "waveform")
                                        .font(.caption2)
                                        .foregroundStyle(theme.accentColor)
                                }
                            }
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isCurrent ? theme.accentColor.opacity(0.12) : Color.clear)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                vm.play(song: queuedSong, context: vm.activeQueue)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .background(.ultraThinMaterial)
    }
}

// MARK: - FLOATING GLASS PLAYER DOCK (WITH WAVEFORM SCRUBBER)
struct PlayerControlView: View {
    @ObservedObject var vm: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    @State private var isShowingLyrics = false
    @State private var isShowingVisualStage = false
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif
    
    var body: some View {
        VStack(spacing: 8) {
            // Interactive Waveform Scrubber
            if let song = vm.currentSong {
                HStack(spacing: 10) {
                    Text(formatTime(vm.currentTime))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                    
                    WaveformScrubber(
                        currentTime: vm.currentTime,
                        duration: vm.duration,
                        seed: song.id,
                        accentColor: theme.accentColor
                    ) { targetTime in
                        vm.seek(to: targetTime)
                    }
                    
                    Text(formatTime(vm.duration))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .leading)
                }
                .padding(.horizontal, 14)
            }
            
            HStack {
                // Track Info
                if let song = vm.currentSong {
                    HStack(spacing: 10) {
                        ArtworkThumbnail(id: song.id.uuidString, data: song.artworkData ?? song.albums.first?.artworkData, icon: "music.note", size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title).font(.subheadline.bold()).lineLimit(1)
                            Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: 210, alignment: .leading)
                }
                
                Spacer()
                
                // Transport Controls
                HStack(spacing: 22) {
                    Button(action: { vm.toggleShuffle() }) {
                        Image(systemName: "shuffle")
                            .foregroundStyle(vm.isShuffled ? theme.accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Toggle Shuffle")
                    
                    Button(action: { vm.playPrevious() }) {
                        Image(systemName: "backward.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Previous Track")
                    
                    Button(action: { vm.togglePlayPause() }) {
                        Image(systemName: vm.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(theme.accentColor)
                    }
                    .buttonStyle(.plain)
                    .appTooltip(vm.isPlaying ? "Pause" : "Play")
                    
                    Button(action: { vm.playNext() }) {
                        Image(systemName: "forward.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Next Track")
                }
                
                Spacer()
                
                // Volume + Lyrics + Visual Stage + Mini Player
                HStack(spacing: 10) {
                    Image(systemName: vm.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(value: $vm.volume, in: 0...1)
                        .frame(width: 75)
                        .appTooltip("Volume")
                    
                    Button(action: { isShowingLyrics = true }) {
                        Image(systemName: "quote.bubble").font(.subheadline)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Show Lyrics")
                    
                    Button(action: { isShowingVisualStage = true }) {
                        Image(systemName: "film").font(.subheadline)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Open Now Playing Visuals")
                    
                    #if os(macOS)
                    Button(action: { openWindow(id: "mini-player") }) {
                        Image(systemName: "pip.enter").font(.subheadline)
                    }
                    .buttonStyle(.plain)
                    .appTooltip("Open Mini Player")
                    #endif
                }
                .frame(maxWidth: 210, alignment: .trailing)
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius + 6))
        .overlay(
            RoundedRectangle(cornerRadius: theme.cornerRadius + 6)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        .sheet(isPresented: $isShowingLyrics) {
            if let song = vm.currentSong { LyricsView(song: song) }
        }
        .sheet(isPresented: $isShowingVisualStage) {
            NowPlayingVisualView()
        }
    }
}
// MARK: - ALBUM DETAIL VIEW
struct AlbumDetailView: View {
    @Bindable var album: Album
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Album.name) private var allAlbums: [Album]
    
    @State private var sortField: LibrarySortField = .custom
    @State private var sortAscending: Bool = true
    @State private var isImporting = false
    @State private var isAddingDivider = false
    @State private var newDividerName = ""
    
    @State private var isEditingAlbum = false
    @State private var songToEdit: Song?
    @State private var songToReplace: Song?
    @State private var isReplacingAudio = false
    
    @State private var showMoveAlert = false
    @State private var moveTargetPosition = ""
    @State private var songToMove: Song?
    
    var displayedItems: [Song] {
        sortSongs(album.songs, by: sortField, ascending: sortAscending, customOrdered: album.orderedSongs)
    }
    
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
                    ArtworkThumbnail(id: album.id.uuidString, data: album.artworkData, icon: "opticaldisc", size: 88 * theme.uiScale)
                        .onTapGesture { isEditingAlbum = true }
                        .appTooltip("Click to edit album info and artwork")
                    
                    VStack(alignment: .leading, spacing: 6) {
                        Text(album.name)
                            .font(.system(size: 22 * theme.uiScale, weight: .bold))
                        Text("\(album.artist)\(album.year.isEmpty ? "" : " • \(album.year)") • \(album.trackCount) Tracks • \(formatTime(album.totalDuration))")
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
                            .appTooltip("Play album from the beginning")
                            
                            Button(action: {
                                playerViewModel.isShuffled = true
                                if let random = items.filter({ !$0.isDivider }).randomElement() {
                                    playerViewModel.play(song: random, context: items)
                                }
                            }) {
                                Label("Shuffle", systemImage: "shuffle")
                            }
                            .buttonStyle(.bordered)
                            .appTooltip("Shuffle tracks in this album")
                            
                            Button(action: { isEditingAlbum = true }) {
                                Label("Edit", systemImage: "pencil")
                            }
                            .buttonStyle(.bordered)
                            .appTooltip("Edit album name, artist, year, or artwork")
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
                        HStack {
                            Text(item.title.uppercased())
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                                .tracking(1.2)
                            VStack { Divider() }
                            if sortField == .custom {
                                ReorderButtons(index: index, count: items.count) { dir in
                                    moveItem(item, direction: dir)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .contextMenu {
                            if sortField == .custom {
                                Button("Move to Position #...", systemImage: "number") {
                                    songToMove = item
                                    moveTargetPosition = ""
                                    showMoveAlert = true
                                }
                            }
                            Button("Delete Divider", systemImage: "trash", role: .destructive) {
                                let itemID = item.id
                                album.songs.removeAll { song in song.id == itemID }
                                album.songOrder.removeAll { id in id == itemID }
                                modelContext.delete(item)
                                try? modelContext.save()
                            }
                        }
                    } else {
                        SongRowView(
                            song: item,
                            albumFallbackArt: album.artworkData,
                            trackNumber: trackNumber(for: item, in: items),
                            isPlaying: playerViewModel.currentSong?.id == item.id
                        ) {
                            if sortField == .custom {
                                ReorderButtons(index: index, count: items.count) { dir in
                                    moveItem(item, direction: dir)
                                }
                            }
                        }
                        .onTapGesture {
                            playerViewModel.play(song: item, context: items)
                        }
                        .contextMenu {
                            songContextMenu(for: item, in: album)
                        }
                    }
                }
            }
        }
        .navigationTitle(album.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SortMenuButton(field: $sortField, ascending: $sortAscending, includeCustom: true)
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { isAddingDivider = true }) {
                    Label("Add Divider", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                .appTooltip("Insert a named section divider")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { isImporting = true }) {
                    Label("Add Songs", systemImage: "plus")
                }
                .appTooltip("Import songs into this album")
            }
        }
        .sheet(isPresented: $isEditingAlbum) { EditAlbumSheet(album: album) }
        .sheet(item: $songToEdit) { song in EditSongSheet(song: song) }
        .alert("New Section Divider", isPresented: $isAddingDivider) {
            TextField("Section Name (e.g. Side B)", text: $newDividerName)
            Button("Cancel", role: .cancel) { newDividerName = "" }
            Button("Add") {
                guard !newDividerName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let divider = Song(title: newDividerName, isDivider: true)
                modelContext.insert(divider)
                album.songs.append(divider)
                album.songOrder.append(divider.id)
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
            Task { await importAudioFiles(result: result, to: album, context: modelContext) }
        }
        .fileImporter(isPresented: $isReplacingAudio, allowedContentTypes: [UTType.audio]) { result in
            if let song = songToReplace {
                switch result {
                case .success(let url):
                    Task { await replaceAudioFile(for: song, result: .success([url]), context: modelContext) }
                case .failure(let error):
                    Task { await replaceAudioFile(for: song, result: .failure(error), context: modelContext) }
                }
            }
        }
    }
    
    @ViewBuilder
    private func songContextMenu(for song: Song, in currentAlbum: Album) -> some View {
        Button(song.isFavorite ? "Unfavorite" : "Favorite", systemImage: song.isFavorite ? "heart.slash" : "heart") {
            song.isFavorite.toggle()
            try? modelContext.save()
        }
        Button("Edit Song Info...", systemImage: "pencil") {
            songToEdit = song
        }
        Button("Replace Audio Version...", systemImage: "arrow.triangle.2.circlepath") {
            songToReplace = song
            isReplacingAudio = true
        }
        
        let otherAlbums = allAlbums.filter { $0.id != currentAlbum.id && !$0.songs.contains(where: { $0.id == song.id }) }
        if !otherAlbums.isEmpty {
            Menu("Add to Another Album") {
                ForEach(otherAlbums) { targetAlbum in
                    Button(targetAlbum.name) {
                        targetAlbum.songs.append(song)
                        targetAlbum.songOrder.append(song.id)
                        try? modelContext.save()
                    }
                }
            }
        }
        
        if sortField == .custom {
            Divider()
            Button("Move to Position #...", systemImage: "number") {
                songToMove = song
                moveTargetPosition = ""
                showMoveAlert = true
            }
        }
        
        Divider()
        Button("Remove from Album", systemImage: "minus.circle", role: .destructive) {
            currentAlbum.songs.removeAll { $0.id == song.id }
            currentAlbum.songOrder.removeAll { $0 == song.id }
            try? modelContext.save()
        }
    }
    
    private func moveItem(_ item: Song, direction: Int) {
        var order = album.orderedSongs.map { $0.id }
        guard let currentIndex = order.firstIndex(of: item.id) else { return }
        let newIndex = currentIndex + direction
        if newIndex >= 0 && newIndex < order.count {
            order.swapAt(currentIndex, newIndex)
            album.songOrder = order
            try? modelContext.save()
        }
    }
    
    private func moveItemToPosition(item: Song, target: Int) {
        var order = album.orderedSongs.map { $0.id }
        guard let currentIndex = order.firstIndex(of: item.id) else { return }
        let targetIndex = max(0, min(target - 1, order.count - 1))
        let moved = order.remove(at: currentIndex)
        order.insert(moved, at: targetIndex)
        album.songOrder = order
        try? modelContext.save()
    }
}

// MARK: - ALL SONGS & FAVORITES VIEWS
struct AllSongsView: View {
    @Query(sort: \Song.title) var songs: [Song]
    @Query(sort: \Album.name) var allAlbums: [Album]
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.modelContext) private var modelContext
    
    @State private var sortField: LibrarySortField = .title
    @State private var sortAscending = true
    @State private var songToEdit: Song?
    @State private var songToReplace: Song?
    @State private var isReplacingAudio = false
    
    var playableSongs: [Song] {
        sortSongs(songs, by: sortField, ascending: sortAscending)
    }

    
    var body: some View {
        let list = playableSongs
        List {
            if list.isEmpty {
                ContentUnavailableView("No Music", systemImage: "music.note", description: Text("Tap + on the home screen to add songs."))
            } else {
                ForEach(list) { song in
                    SongRowView(song: song, albumFallbackArt: song.albums.first?.artworkData, trackNumber: nil, isPlaying: playerViewModel.currentSong?.id == song.id) {
                        EmptyView()
                    }
                    .onTapGesture { playerViewModel.play(song: song, context: list) }
                    .contextMenu {
                        Button(song.isFavorite ? "Unfavorite" : "Favorite", systemImage: song.isFavorite ? "heart.slash" : "heart") {
                            song.isFavorite.toggle()
                            try? modelContext.save()
                        }
                        Button("Edit Song Info...", systemImage: "pencil") { songToEdit = song }
                        Button("Replace Audio Version...", systemImage: "arrow.triangle.2.circlepath") {
                            songToReplace = song
                            isReplacingAudio = true
                        }
                        if !allAlbums.isEmpty {
                            Menu("Add to Album") {
                                ForEach(allAlbums) { album in
                                    Button(album.name) {
                                        if !album.songs.contains(where: { $0.id == song.id }) {
                                            album.songs.append(song)
                                            album.songOrder.append(song.id)
                                            try? modelContext.save()
                                        }
                                    }
                                }
                            }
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
                SortMenuButton(field: $sortField, ascending: $sortAscending, includeCustom: false)
            }
        }
        .sheet(item: $songToEdit) { song in EditSongSheet(song: song) }
        .fileImporter(isPresented: $isReplacingAudio, allowedContentTypes: [UTType.audio]) { result in
            if let song = songToReplace {
                switch result {
                case .success(let url):
                    Task { await replaceAudioFile(for: song, result: .success([url]), context: modelContext) }
                case .failure(let error):
                    Task { await replaceAudioFile(for: song, result: .failure(error), context: modelContext) }
                }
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

struct FavoritesView: View {
    @State private var sortField: LibrarySortField = .dateAdded
    @State private var sortAscending = false
    
    @Query(filter: #Predicate<Song> { $0.isFavorite && !$0.isDivider }, sort: \Song.title) var favorites: [Song]
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.modelContext) private var modelContext
    
    var displayedFavorites: [Song] {
        sortSongs(favorites, by: sortField, ascending: sortAscending)
    }
    
    var body: some View {
        let list = displayedFavorites
        List {
            if list.isEmpty {
                ContentUnavailableView("No Favorites Yet", systemImage: "heart", description: Text("Click the heart icon on any song to add it here."))
            } else {
                ForEach(list) { song in
                    SongRowView(song: song, albumFallbackArt: song.albums.first?.artworkData, trackNumber: nil, isPlaying: playerViewModel.currentSong?.id == song.id) {
                        EmptyView()
                    }
                    .onTapGesture { playerViewModel.play(song: song, context: list) }
                    .contextMenu {
                        Button("Remove from Favorites", systemImage: "heart.slash", role: .destructive) {
                            song.isFavorite = false
                            try? modelContext.save()
                        }
                    }
                }
            }
        }
        .navigationTitle("Favorites")
        
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                SortMenuButton(field: $sortField, ascending: $sortAscending, includeCustom: false)
            }
        }
    }
}

// MARK: - REUSABLE SONG ROW
struct SongRowView<Trailing: View>: View {
    @Bindable var song: Song
    let albumFallbackArt: Data?
    let trackNumber: Int?
    let isPlaying: Bool
    @ViewBuilder let trailing: () -> Trailing
    
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.modelContext) private var modelContext
    
    var body: some View {
        HStack(spacing: 12) {
            if let num = trackNumber {
                Text("\(num)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 22, alignment: .trailing)
            }
            
            ArtworkThumbnail(id: song.id.uuidString, data: song.artworkData ?? albumFallbackArt, icon: "music.note", size: 36 * theme.uiScale)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 14 * theme.uiScale, weight: .medium))
                    .foregroundStyle(isPlaying ? theme.accentColor : .primary)
                Text("\(song.artist)\(song.year.isEmpty ? "" : " • \(song.year)")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            Button(action: {
                song.isFavorite.toggle()
                try? modelContext.save()
            }) {
                Image(systemName: song.isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(song.isFavorite ? .pink : .secondary.opacity(0.5))
            }
            .buttonStyle(.plain)
            .appTooltip(song.isFavorite ? "Remove from Favorites" : "Add to Favorites")
            
            Text(formatTime(song.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            
            if isPlaying {
                Image(systemName: "waveform")
                    .foregroundStyle(theme.accentColor)
            }
            
            trailing()
        }
        .contentShape(Rectangle())
    }
}

// MARK: - MINI PLAYER WINDOW (macOS)
struct MiniPlayerView: View {
    @EnvironmentObject var vm: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    
    var body: some View {
        VStack(spacing: 10) {
            if let song = vm.currentSong {
                HStack(spacing: 12) {
                    ArtworkThumbnail(id: song.id.uuidString, data: song.artworkData ?? song.albums.first?.artworkData, icon: "music.note", size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.headline).lineLimit(1)
                        Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                }
                
                Slider(value: Binding(get: { vm.currentTime }, set: { vm.seek(to: $0) }), in: 0...max(vm.duration, 1))
                
                HStack(spacing: 24) {
                    Button(action: { vm.playPrevious() }) { Image(systemName: "backward.fill") }.buttonStyle(.plain)
                    Button(action: { vm.togglePlayPause() }) {
                        Image(systemName: vm.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title)
                            .foregroundStyle(theme.accentColor)
                    }.buttonStyle(.plain)
                    Button(action: { vm.playNext() }) { Image(systemName: "forward.fill") }.buttonStyle(.plain)
                }
            } else {
                Text("No Track Playing").foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(width: 280, height: 145)
        .background(.ultraThinMaterial)
    }
}

// MARK: - EDIT SHEETS & THEME SETTINGS
struct EditSongSheet: View {
    @Bindable var song: Song
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var isPickingArt = false
    @State private var isPickingVideo = false
    
    var body: some View {
        Form {
            Section("Track Metadata") {
                TextField("Title", text: $song.title)
                TextField("Artist", text: $song.artist)
                TextField("Year", text: $song.year)
            }
            Section("Artwork") {
                HStack {
                    ArtworkThumbnail(id: song.id.uuidString, data: song.artworkData, icon: "music.note", size: 60)
                    Button("Choose Image...") { isPickingArt = true }
                }
                Section("Canvas Video") {
                    HStack {
                        if song.videoFileName != nil {
                            Label("Video Attached", systemImage: "film.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            Button("Replace...") { isPickingVideo = true }
                            Button("Remove", role: .destructive) {
                                if let old = song.videoFileName,
                                   let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                                    try? FileManager.default.removeItem(at: docs.appendingPathComponent(old))
                                }
                                song.videoFileName = nil
                            }
                        } else {
                            Button("Attach Looping Video...") { isPickingVideo = true }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 340, minHeight: 260)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    try? modelContext.save()
                    AudioPlayerViewModel.shared.updateNowPlayingInfo()
                    dismiss()
                }
            }
        }
        .fileImporter(isPresented: $isPickingArt, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                song.artworkData = try? Data(contentsOf: url)
                ArtworkCache.shared.invalidate(for: song.id.uuidString)
            }
        }
        .fileImporter(isPresented: $isPickingVideo, allowedContentTypes: [UTType.movie]) { result in
            if case .success(let url) = result, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                let fileManager = FileManager.default
                if let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
                    // Remove old video if replacing
                    if let old = song.videoFileName {
                        try? fileManager.removeItem(at: docs.appendingPathComponent(old))
                    }
                    let newVideoName = "video_\(UUID().uuidString)_\(url.lastPathComponent)"
                    let destination = docs.appendingPathComponent(newVideoName)
                    if (try? fileManager.copyItem(at: url, to: destination)) != nil {
                        song.videoFileName = newVideoName
                    }
                }
            }
        }
    }
}

struct EditAlbumSheet: View {
    @Bindable var album: Album
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var isPickingArt = false
    
    var body: some View {
        Form {
            Section("Album Info") {
                TextField("Album Name", text: $album.name)
                TextField("Artist", text: $album.artist)
                TextField("Year", text: $album.year)
            }
            Section("Artwork") {
                HStack {
                    ArtworkThumbnail(id: album.id.uuidString, data: album.artworkData, icon: "opticaldisc", size: 60)
                    Button("Choose Image...") { isPickingArt = true }
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 340, minHeight: 260)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    try? modelContext.save()
                    dismiss()
                }
            }
        }
        .fileImporter(isPresented: $isPickingArt, allowedContentTypes: [UTType.image]) { result in
            if case .success(let url) = result, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                album.artworkData = try? Data(contentsOf: url)
                ArtworkCache.shared.invalidate(for: album.id.uuidString)
            }
        }
    }
}

struct ThemeSettingsSheet: View {
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var customColor: Color = .blue
    
    var body: some View {
        Form {
            Section("Interface Style") {
                Picker("Theme", selection: $theme.selectedTheme) {
                    ForEach(AppTheme.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                if theme.selectedTheme == .custom {
                    ColorPicker("Custom Accent Color", selection: $customColor)
                        .onChange(of: customColor) { _, newVal in
                            theme.customAccentHex = newVal.toHex()
                        }
                }
            }
            
            Section("Playback") {
                Toggle("Crossfade Tracks", isOn: $playerViewModel.crossfadeEnabled)
                if playerViewModel.crossfadeEnabled {
                    Slider(value: $playerViewModel.crossfadeDuration, in: 1...12, step: 0.5) {
                        Text("Crossfade Duration (\(String(format: "%.1f", playerViewModel.crossfadeDuration))s)")
                    }
                }
            }
            
            Section("Display & Accessibility") {
                Slider(value: $theme.uiScale, in: 0.75...1.5, step: 0.05) {
                    Text("Zoom Scale (\(Int(theme.uiScale * 100))%)")
                }
                Toggle("Show Button Tooltips", isOn: $theme.showTooltips)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 380, minHeight: 320)
        .onAppear { customColor = Color(hex: theme.customAccentHex) ?? .blue }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}
// MARK: - HELPER VIEWS & ASYNC IMPORT / REPLACE
struct ArtworkThumbnail: View {
    let id: String
    let data: Data?
    let icon: String
    let size: CGFloat
    @EnvironmentObject var theme: ThemeManager
    
    var body: some View {
        if let platformImg = ArtworkCache.shared.image(for: id, data: data) {
            #if os(macOS)
            Image(nsImage: platformImg)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
            #else
            Image(uiImage: platformImg)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
            #endif
        } else {
            Image(systemName: icon)
                .font(.system(size: size * 0.45))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
                .background(Color.gray.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: theme.cornerRadius))
        }
    }
}

struct ReorderButtons: View {
    let index: Int
    let count: Int
    let onMove: (Int) -> Void
    
    var body: some View {
        HStack(spacing: 6) {
            Button(action: { onMove(-1) }) { Image(systemName: "chevron.up").font(.caption.bold()) }
                .buttonStyle(.plain)
                .opacity(index > 0 ? 1 : 0.2)
                .disabled(index == 0)
            Button(action: { onMove(1) }) { Image(systemName: "chevron.down").font(.caption.bold()) }
                .buttonStyle(.plain)
                .opacity(index < count - 1 ? 1 : 0.2)
                .disabled(index >= count - 1)
        }
        .padding(.leading, 6)
    }
}

@MainActor
func importAudioFiles(result: Result<[URL], Error>, to album: Album?, context: ModelContext) async {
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
        
        let meta = await AudioPlayerViewModel.extractMetadata(from: destination)
        let newSong = Song(
            title: meta.title,
            artist: meta.artist,
            year: meta.year,
            fileName: fileName,
            duration: meta.duration,
            artworkData: meta.artworkData
        )
        
        context.insert(newSong)
        if let album = album {
            album.songs.append(newSong)
            album.songOrder.append(newSong.id)
        }
    }
    try? context.save()
}

@MainActor
func replaceAudioFile(for song: Song, result: Result<[URL], Error>, context: ModelContext) async {
    guard case .success(let urls) = result, let url = urls.first else { return }
    guard url.startAccessingSecurityScopedResource() else { return }
    defer { url.stopAccessingSecurityScopedResource() }
    
    let fileManager = FileManager.default
    guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
    
    let newFileName = "\(UUID().uuidString)_\(url.lastPathComponent)"
    let destination = docs.appendingPathComponent(newFileName)
    
    do {
        try fileManager.copyItem(at: url, to: destination)
        // Clean up old file
        let oldURL = docs.appendingPathComponent(song.fileName)
        try? fileManager.removeItem(at: oldURL)
        
        let meta = await AudioPlayerViewModel.extractMetadata(from: destination)
        song.fileName = newFileName
        song.duration = meta.duration
        try? context.save()
        
        AudioPlayerViewModel.shared.reloadIfPlaying(song: song)
    } catch {
        print("Replace error: \(error)")
    }
}

struct SortMenuButton: View {
    @Binding var field: LibrarySortField
    @Binding var ascending: Bool
    let includeCustom: Bool
    
    var availableFields: [LibrarySortField] {
        includeCustom ? LibrarySortField.allCases : LibrarySortField.allCases.filter { $0 != .custom }
    }
    
    var body: some View {
        Menu {
            Picker("Sort By", selection: $field) {
                ForEach(availableFields) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            if field != .custom {
                Divider()
                Button(action: { ascending = true }) {
                    Label("Ascending", systemImage: ascending ? "checkmark" : "")
                }
                Button(action: { ascending = false }) {
                    Label("Descending", systemImage: !ascending ? "checkmark" : "")
                }
            }
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
        .appTooltip("Sort tracks by title, artist, year, or date added")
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
    }
    return String(format: "%d:%02d", minutes, seconds)
}

