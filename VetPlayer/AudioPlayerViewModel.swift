//
//  AudioPlayerViewModel.swift
//  VetPlayer
//
//  Created by Tevin Jones on 2/19/26.
//

import Foundation
import SwiftData
import AVFoundation
import SwiftUI
import Combine
import MediaPlayer

@MainActor
class AudioPlayerViewModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    // Singleton: Prevents multiple windows from playing audio simultaneously
    static let shared = AudioPlayerViewModel()
    
    @Published var isPlaying = false
    @Published var currentSong: Song?
    @Published var duration: TimeInterval = 0.0
    @Published var currentTime: TimeInterval = 0.0
    @Published var isShuffled = false
    @Published var volume: Float = 1.0 {
        didSet {
            audioPlayer?.volume = volume
        }
    }
    
    private var audioPlayer: AVAudioPlayer?
    private var progressTask: Task<Void, Error>?
    
    private var originalQueue: [Song] = []
    private var activeQueue: [Song] = []
    
    private override init() {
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
    
    private func updateNowPlayingInfo() {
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
        
        if let albumName = song.album?.name {
            info[MPMediaItemPropertyAlbumTitle] = albumName
        }
        
        // Use song artwork, or fall back to album artwork
        if let artData = song.artworkData ?? song.album?.artworkData {
            #if os(macOS)
            if let nsImage = NSImage(data: artData) {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: nsImage.size) { _ in nsImage }
            }
            #else
            if let uiImage = UIImage(data: artData) {
                info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: uiImage.size) { _ in uiImage }
            }
            #endif
        }
        
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }
    
    // MARK: - Playback Logic
    
    func play(song: Song, context: [Song]) {
        guard !song.isDivider else { return }
        
        // Filter out section dividers from the playable queue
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
    
    private func startPlayback(of song: Song) {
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
        guard let player = audioPlayer else { return }
        let clamped = max(0, min(time, duration))
        player.currentTime = clamped
        self.currentTime = clamped
        updateNowPlayingInfo()
    }
    
    func skipForward(seconds: TimeInterval = 15) {
        seek(to: currentTime + seconds)
    }
    
    func skipBackward(seconds: TimeInterval = 15) {
        seek(to: currentTime - seconds)
    }
    
    func playNext() {
        guard let current = currentSong,
              let index = activeQueue.firstIndex(where: { $0.id == current.id }) else { return }
        let nextIndex = index + 1
        if nextIndex < activeQueue.count {
            startPlayback(of: activeQueue[nextIndex])
        } else {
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
        Task { @MainActor in
            self.playNext()
        }
    }
    
    private func startProgressLoop() {
        progressTask?.cancel()
        progressTask = Task {
            while !Task.isCancelled && isPlaying {
                if let player = audioPlayer {
                    self.currentTime = player.currentTime
                }
                try await Task.sleep(nanoseconds: 250_000_000) // 0.25s
            }
        }
    }
}

