//
//  CustomUIComponents.swift
//  VetPlayer
//
//  Created by Tevin Jones on 12/11/26.
//

import SwiftUI

// MARK: - Interactive Waveform Scrubber
struct WaveformScrubber: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    let seed: UUID
    let accentColor: Color
    let onSeek: (TimeInterval) -> Void
    
    private let barCount = 48
    @State private var isDragging = false
    @State private var dragProgress: Double = 0
    
    // Generates a consistent, organic waveform pattern per song
    private var barHeights: [CGFloat] {
        let bytes = withUnsafeBytes(of: seed.uuid) { Array($0) }
        return (0..<barCount).map { i in
            let b1 = Double(bytes[i % bytes.count])
            let b2 = Double(bytes[(i * 7 + 3) % bytes.count])
            let wave = sin(Double(i) * 0.45) * 0.25 + 0.5
            let normalized = ((b1 + b2) / 510.0) * 0.7 + wave * 0.3
            return CGFloat(max(0.18, min(1.0, normalized)))
        }
    }
    
    private var progress: Double {
        if isDragging { return dragProgress }
        guard duration > 0 else { return 0 }
        return max(0, min(1, currentTime / duration))
    }
    
    var body: some View {
        GeometryReader { geo in
            let heights = barHeights
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<barCount, id: \.self) { index in
                    let barProgress = Double(index) / Double(barCount)
                    let isPlayed = barProgress <= progress
                    
                    Capsule()
                        .fill(isPlayed ? accentColor : Color.secondary.opacity(0.28))
                        .frame(height: max(4, geo.size.height * heights[index]))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        let pct = max(0, min(1, value.location.x / geo.size.width))
                        dragProgress = pct
                    }
                    .onEnded { value in
                        let pct = max(0, min(1, value.location.x / geo.size.width))
                        isDragging = false
                        onSeek(pct * duration)
                    }
            )
        }
        .frame(height: 26)
    }
}

// MARK: - Spinning Vinyl / Artwork Disc
struct VinylArtworkView: View {
    let id: String
    let data: Data?
    let isPlaying: Bool
    let size: CGFloat
    
    @State private var rotation: Double = 0
    
    var body: some View {
        ZStack {
            // Outer vinyl record ring
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.black.opacity(0.9), Color(white: 0.15), Color.black],
                        center: .center,
                        startRadius: size * 0.2,
                        endRadius: size * 0.5
                    )
                )
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            
            // Subtle vinyl grooves
            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                .frame(width: size * 0.88, height: size * 0.88)
            Circle()
                .stroke(Color.white.opacity(0.06), lineWidth: 1)
                .frame(width: size * 0.76, height: size * 0.76)
            
            // Center label artwork
            ArtworkThumbnail(id: id, data: data, icon: "music.note", size: size * 0.62)
                .clipShape(Circle())
            
            // Center spindle hole
            Circle()
                .fill(Color.black.opacity(0.85))
                .frame(width: size * 0.1, height: size * 0.1)
                .overlay(Circle().stroke(Color.white.opacity(0.3), lineWidth: 1))
        }
        .rotationEffect(.degrees(rotation))
        .onChange(of: isPlaying) { _, playing in
            if playing {
                withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) {
                    rotation += 360
                }
            } else {
                withAnimation(.easeOut(duration: 0.4)) {
                    rotation = rotation.truncatingRemainder(dividingBy: 360)
                }
            }
        }
        .onAppear {
            if isPlaying {
                withAnimation(.linear(duration: 12).repeatForever(autoreverses: false)) {
                    rotation = 360
                }
            }
        }
    }
}

// MARK: - Horizontal Album Shelf Card
struct AlbumShelfCard: View {
    let album: Album
    let scale: Double
    @EnvironmentObject var theme: ThemeManager
    @State private var isHovering = false
    
    var body: some View {
        let cardSize = 148 * scale
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                ArtworkThumbnail(id: album.id.uuidString, data: album.artworkData, icon: "opticaldisc", size: cardSize)
                    .shadow(color: .black.opacity(isHovering ? 0.35 : 0.18), radius: isHovering ? 12 : 6, y: isHovering ? 6 : 3)
                
                if isHovering {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.white, theme.accentColor)
                        .padding(8)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(album.name)
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .lineLimit(1)
                Text(album.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: cardSize, alignment: .leading)
        }
        .scaleEffect(isHovering ? 1.03 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: isHovering)
        .onHover { isHovering = $0 }
    }
}
