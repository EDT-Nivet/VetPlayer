//
//  AudioPlayerViewModel.swift
//  VetPlayer
//
//  Created by Tevin Jones on 2/19/26.
//

import Foundation
import AVFoundation
import SwiftUI
import Combine
import MediaPlayer

struct ExtractedMetadata {
    var title: String
    var artist: String
    var year: String
    var duration: TimeInterval
    var artworkData: Data?
}

@MainActor
class AudioPlayerViewModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = AudioPlayerViewModel()
    
    @Published var isPlaying = false
    @Published var currentSong: Song?
    @Published var duration: TimeInterval = 0.0
    @Published var currentTime: TimeInterval = 0.0
    @Published var isShuffled = false
    @Published var volume: Float = 1.0 {
        didSet { audioPlayer?.volume = volume }
    }
    
    // Crossfade Settings (Persisted)
    @Published var crossfadeEnabled: Bool {
        didSet { UserDefaults.standard.set(crossfadeEnabled, forKey: "crossfadeEnabled") }
    }
    @Published var crossfadeDuration: Double {
        didSet { UserDefaults.standard.set(crossfadeDuration, forKey: "crossfadeDuration") }
    }
    
    private var audioPlayer: AVAudioPlayer?
    private var fadingOutPlayer: AVAudioPlayer?
    private var isCrossfading = false
    
    private var progressTask: Task<Void, Error>?
    private var crossfadeCleanupTask: Task<Void, Never>?
    
    private var originalQueue: [Song] = []
    @Published var activeQueue: [Song] = []
    
    private override init() {
        self.crossfadeEnabled = UserDefaults.standard.bool(forKey: "crossfadeEnabled")
        let savedDuration = UserDefaults.standard.double(forKey: "crossfadeDuration")
        self.crossfadeDuration = savedDuration > 0 ? savedDuration : 3.0
        super.init()
        setupAudioSession()
        setupRemoteCommandCenter()
    }
    
    private func setupAudioSession() {
        #if os(iOS)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            print("Failed to set up audio session: \(error)")
        }
        #endif
    }
    
    // MARK: - Automatic ID3 Metadata Extraction
    nonisolated static func extractMetadata(from url: URL) async -> ExtractedMetadata {
        let asset = AVURLAsset(url: url)
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        var title = fallbackTitle
        var artist = "Unknown Artist"
        var year = ""
        var artworkData: Data? = nil
        var duration: TimeInterval = 0.0
        
        if let cmDuration = try? await asset.load(.duration) {
            let seconds = CMTimeGetSeconds(cmDuration)
            if seconds.isFinite { duration = seconds }
        }
        
        if let metadata = try? await asset.load(.commonMetadata) {
            for item in metadata {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let val = try? await item.load(.stringValue), !val.isEmpty { title = val }
                case .commonKeyArtist:
                    if let val = try? await item.load(.stringValue), !val.isEmpty { artist = val }
                case .commonKeyCreationDate:
                    if let val = try? await item.load(.stringValue), val.count >= 4 {
                        year = String(val.prefix(4))
                    }
                case .commonKeyArtwork:
                    if let data = try? await item.load(.dataValue) { artworkData = data }
                default:
                    break
                }
            }
        }
        
        return ExtractedMetadata(title: title, artist: artist, year: year, duration: duration, artworkData: artworkData)
    }
    
    // MARK: - Media Keys & Control Center
    private func setupRemoteCommandCenter() {
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNext() }
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playPrevious() }
            return .success
        }
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            if let positionEvent = event as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in self?.seek(to: positionEvent.positionTime) }
                return .success
            }
            return .commandFailed
        }
    }
    
    func updateNowPlayingInfo() {
        guard let song = currentSong else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        
        if let albumName = song.albums.first?.name {
            info[MPMediaItemPropertyAlbumTitle] = albumName
        }
        
        if let artData = song.artworkData ?? song.albums.first?.artworkData,
           let img = ArtworkCache.shared.image(for: song.id.uuidString, data: artData) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
    
    // MARK: - Playback Controls
    func play(song: Song, context: [Song]) {
        guard !song.isDivider else { return }
        let playableContext = context.filter { !$0.isDivider }
        self.originalQueue = playableContext
        
        if isShuffled {
            var shuffled = playableContext.filter { $0.id != song.id }.shuffled()
            shuffled.insert(song, at: 0)
            self.activeQueue = shuffled
        } else {
            self.activeQueue = playableContext
        }
        startPlayback(of: song)
    }
    
    func reloadIfPlaying(song: Song) {
        if currentSong?.id == song.id {
            let wasPlaying = isPlaying
            startPlayback(of: song)
            if !wasPlaying { pause() }
        }
    }
    
    private func stopFadingPlayer() {
        crossfadeCleanupTask?.cancel()
        crossfadeCleanupTask = nil
        fadingOutPlayer?.stop()
        fadingOutPlayer = nil
        isCrossfading = false
    }
    
    private func startPlayback(of song: Song) {
        stopFadingPlayer()
        
        let fileManager = FileManager.default
        guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = docs.appendingPathComponent(song.fileName)
        
        do {
            audioPlayer?.stop()
            audioPlayer = try AVAudioPlayer(contentsOf: fileURL)
            audioPlayer?.delegate = self
            audioPlayer?.volume = volume
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
            
            self.currentSong = song
            self.isPlaying = true
            self.duration = audioPlayer?.duration ?? 0.0
            self.currentTime = 0.0
            
            updateNowPlayingInfo()
            startProgressLoop()
        } catch {
            print("Error playing file: \(error.localizedDescription)")
        }
    }
    
    private func performCrossfade(to nextSong: Song) {
        let fileManager = FileManager.default
        guard let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let fileURL = docs.appendingPathComponent(nextSong.fileName)
        
        do {
            let nextPlayer = try AVAudioPlayer(contentsOf: fileURL)
            nextPlayer.delegate = self
            nextPlayer.volume = 0.0
            nextPlayer.prepareToPlay()
            
            // Move current player to fade-out slot and detach its delegate
            stopFadingPlayer()
            isCrossfading = true
            fadingOutPlayer = audioPlayer
            fadingOutPlayer?.delegate = nil
            
            let fadeTime = crossfadeDuration
            fadingOutPlayer?.setVolume(0.0, fadeDuration: fadeTime)
            
            // Start incoming track and fade it in
            audioPlayer = nextPlayer
            audioPlayer?.play()
            audioPlayer?.setVolume(volume, fadeDuration: fadeTime)
            
            self.currentSong = nextSong
            self.isPlaying = true
            self.duration = nextPlayer.duration
            self.currentTime = 0.0
            updateNowPlayingInfo()
            
            // Clean up old player once fade completes
            crossfadeCleanupTask = Task {
                try? await Task.sleep(nanoseconds: UInt64((fadeTime + 0.15) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self.fadingOutPlayer?.stop()
                self.fadingOutPlayer = nil
                self.isCrossfading = false
            }
        } catch {
            print("Crossfade error: \(error.localizedDescription)")
            startPlayback(of: nextSong)
        }
    }
    
    private func nextSongInQueue() -> Song? {
        guard let current = currentSong,
              let index = activeQueue.firstIndex(where: { $0.id == current.id }) else { return nil }
        let nextIndex = index + 1
        return nextIndex < activeQueue.count ? activeQueue[nextIndex] : nil
    }
    
    func toggleShuffle() {
        isShuffled.toggle()
        guard let current = currentSong else { return }
        if isShuffled {
            var shuffled = originalQueue.filter { $0.id != current.id }.shuffled()
            shuffled.insert(current, at: 0)
            activeQueue = shuffled
        } else {
            activeQueue = originalQueue
        }
    }
    
    func resume() {
        guard let player = audioPlayer, !player.isPlaying else { return }
        player.play()
        isPlaying = true
        updateNowPlayingInfo()
        startProgressLoop()
    }
    
    func pause() {
        stopFadingPlayer()
        guard let player = audioPlayer, player.isPlaying else { return }
        player.pause()
        isPlaying = false
        progressTask?.cancel()
        updateNowPlayingInfo()
    }
    
    func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }
    
    func seek(to time: TimeInterval) {
        stopFadingPlayer()
        guard let player = audioPlayer else { return }
        let clamped = max(0, min(time, duration))
        player.currentTime = clamped
        self.currentTime = clamped
        updateNowPlayingInfo()
    }
    
    func playNext() {
        if let next = nextSongInQueue() {
            startPlayback(of: next)
        } else {
            stopFadingPlayer()
            isPlaying = false
            audioPlayer?.stop()
            currentTime = 0
            updateNowPlayingInfo()
        }
    }
    
    func playPrevious() {
        guard let current = currentSong,
              let index = activeQueue.firstIndex(where: { $0.id == current.id }) else { return }
        if currentTime > 3 {
            seek(to: 0)
        } else {
            let prevIndex = index - 1
            if prevIndex >= 0 {
                startPlayback(of: activeQueue[prevIndex])
            } else {
                seek(to: 0)
            }
        }
    }
    
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playNext() }
    }
    
    private func startProgressLoop() {
        progressTask?.cancel()
        progressTask = Task {
            while !Task.isCancelled && isPlaying {
                if let player = audioPlayer {
                    let current = player.currentTime
                    self.currentTime = current
                    
                    // Trigger crossfade when approaching the end of the track
                    if crossfadeEnabled,
                       !isCrossfading,
                       duration > crossfadeDuration + 1.0,
                       current >= duration - crossfadeDuration,
                       let next = nextSongInQueue() {
                        performCrossfade(to: next)
                    }
                }
                try await Task.sleep(nanoseconds: 200_000_000) // 0.2s
            }
        }
    }
}
