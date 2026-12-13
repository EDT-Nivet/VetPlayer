//
//  VideoCanvasView.swift
//  VetPlayer
//
//  Created by Tevin Jones on 12/11/26.
//

import SwiftUI
import AVFoundation

// MARK: - Cross-Platform Looping Video Layer
#if os(macOS)
struct LoopingVideoPlayer: NSViewRepresentable {
    let url: URL
    let isPlaying: Bool
    
    func makeNSView(context: Context) -> LoopingVideoNSView {
        let view = LoopingVideoNSView()
        view.configure(url: url, isPlaying: isPlaying)
        return view
    }
    
    func updateNSView(_ nsView: LoopingVideoNSView, context: Context) {
        nsView.configure(url: url, isPlaying: isPlaying)
    }
}

final class LoopingVideoNSView: NSView {
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private let playerLayer = AVPlayerLayer()
    private var currentURL: URL?
    
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspectFill
        layer?.addSublayer(playerLayer)
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
    }
    
    func configure(url: URL, isPlaying: Bool) {
        if currentURL != url {
            currentURL = url
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer(playerItem: item)
            player.isMuted = true
            player.actionAtItemEnd = .none
            
            self.playerLooper = AVPlayerLooper(player: player, templateItem: item)
            self.queuePlayer = player
            self.playerLayer.player = player
        }
        
        if isPlaying {
            queuePlayer?.play()
        } else {
            queuePlayer?.pause()
        }
    }
}
#else
struct LoopingVideoPlayer: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool
    
    func makeUIView(context: Context) -> LoopingVideoUIView {
        let view = LoopingVideoUIView()
        view.configure(url: url, isPlaying: isPlaying)
        return view
    }
    
    func updateUIView(_ uiView: LoopingVideoUIView, context: Context) {
        uiView.configure(url: url, isPlaying: isPlaying)
    }
}

final class LoopingVideoUIView: UIView {
    private var queuePlayer: AVQueuePlayer?
    private var playerLooper: AVPlayerLooper?
    private let playerLayer = AVPlayerLayer()
    private var currentURL: URL?
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(playerLayer)
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }
    
    func configure(url: URL, isPlaying: Bool) {
        if currentURL != url {
            currentURL = url
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer(playerItem: item)
            player.isMuted = true
            player.actionAtItemEnd = .none
            
            self.playerLooper = AVPlayerLooper(player: player, templateItem: item)
            self.queuePlayer = player
            self.playerLayer.player = player
        }
        
        if isPlaying {
            queuePlayer?.play()
        } else {
            queuePlayer?.pause()
        }
    }
}
#endif

// MARK: - Now Playing Visual Stage
struct NowPlayingVisualView: View {
    @EnvironmentObject var vm: AudioPlayerViewModel
    @EnvironmentObject var theme: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var isShowingLyrics = false
    
    private func videoURL(for song: Song) -> URL? {
        guard let fileName = song.videoFileName, !fileName.isEmpty,
              let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        let url = docs.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    
    var body: some View {
        ZStack {
            if let song = vm.currentSong {
                // Background: Looping Video OR Blurred Artwork
                if let url = videoURL(for: song) {
                    LoopingVideoPlayer(url: url, isPlaying: vm.isPlaying)
                        .ignoresSafeArea()
                } else {
                    ArtworkThumbnail(
                        id: song.id.uuidString,
                        data: song.artworkData ?? song.albums.first?.artworkData,
                        icon: "music.note",
                        size: 600
                    )
                    .blur(radius: 40)
                    .scaleEffect(1.2)
                    .ignoresSafeArea()
                }
                
                // Dark gradient scrim for text legibility
                LinearGradient(
                    colors: [.black.opacity(0.35), .black.opacity(0.15), .black.opacity(0.85)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
                
                // Foreground UI
                VStack {
                    // Top bar
                    HStack {
                        Button(action: { isShowingLyrics = true }) {
                            Label("Lyrics", systemImage: "quote.bubble")
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                        
                        Spacer()
                        
                        Button(action: { dismiss() }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding()
                    
                    Spacer()
                    
                    // Show crisp center artwork only if no video is playing
                    if videoURL(for: song) == nil {
                        ArtworkThumbnail(
                            id: song.id.uuidString,
                            data: song.artworkData ?? song.albums.first?.artworkData,
                            icon: "music.note",
                            size: 220
                        )
                        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                        Spacer()
                    }
                    
                    // Track Info & Controls
                    VStack(spacing: 12) {
                        VStack(spacing: 4) {
                            Text(song.title)
                                .font(.title2.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(song.artist)
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                        
                        HStack(spacing: 10) {
                            Text(formatTime(vm.currentTime))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 40, alignment: .trailing)
                            
                            Slider(value: Binding(get: { vm.currentTime }, set: { vm.seek(to: $0) }), in: 0...max(vm.duration, 1))
                                .tint(.white)
                            
                            Text(formatTime(vm.duration))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(width: 40, alignment: .leading)
                        }
                        
                        HStack(spacing: 32) {
                            Button(action: { vm.toggleShuffle() }) {
                                Image(systemName: "shuffle")
                                    .foregroundStyle(vm.isShuffled ? theme.accentColor : .white.opacity(0.75))
                            }.buttonStyle(.plain)
                            
                            Button(action: { vm.playPrevious() }) {
                                Image(systemName: "backward.fill").font(.title2).foregroundStyle(.white)
                            }.buttonStyle(.plain)
                            
                            Button(action: { vm.togglePlayPause() }) {
                                Image(systemName: vm.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 50))
                                    .foregroundStyle(.white)
                            }.buttonStyle(.plain)
                            
                            Button(action: { vm.playNext() }) {
                                Image(systemName: "forward.fill").font(.title2).foregroundStyle(.white)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(24)
                }
            } else {
                ContentUnavailableView("No Track Playing", systemImage: "film")
            }
        }
        .frame(minWidth: 440, minHeight: 540)
        .sheet(isPresented: $isShowingLyrics) {
            if let song = vm.currentSong {
                LyricsView(song: song)
            }
        }
    }
}
