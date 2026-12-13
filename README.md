

https://github.com/user-attachments/assets/03d8c66a-9787-4ed3-bf33-d691e3d834f9

# VetPlayer

A local, music player for macOS and iOS (Optimized for Horizontal Orientation) built with SwiftUI, SwiftData, and AVFoundation. Designed to give users complete ownership of their offline audio library with a clean and clear interface, hardware media integration, and customizable playback features.

---
## Screenshots & Demo

| Home Dashboard & Queue | Dynamic Synced Lyrics | IOS Support | 
| :---: | :---: |
| ![Home Dashboard](<img src="/docs/screenshots/desktop-home.png" width="420">) | ![Lyric View](<img src="/docs/screenshots/lyric-view.png" width="420">) | ![IOS View](<img src="/docs/screenshots/ios-home.png" width="420">) |

### Interactive Waveform & Spinning Vinyl
![Video View Demo](https://github.com/user-attachments/assets/cb2cabb0-e529-4486-9cb8-3e6ab2840249)
---

## Key Features

### Playback & Audio Engine
* **Singleton Audio Engine:** Prevents overlapping audio across multiple macOS windows while maintaining persistent playback controls across all views.
* **System Media Integration:** Full support for hardware keyboard media keys (Play, Pause, Next, Previous) and macOS/iOS Control Center Now Playing metadata and scrubbing via `MediaPlayer`.
* **Optional Crossfade:** Smooth dual-player volume fading (`1–12s`) with automatic delegate handoff and cleanup on manual seek or skip.
* **Interactive Waveform Scrubber:** Custom draggable vertical-bar waveform progress bar paired with a floating frosted-glass player dock and volume slider.
* **Pop-Out Mini Player (macOS):** Dedicated compact floating window for lightweight background control.

### Library & Organization
* **Automatic ID3 Metadata Extraction:** Asynchronously reads track title, artist, year, duration, and embedded cover art from local audio files on import using `AVURLAsset`.
* **Many-to-Many Albums & Favorites:** Add tracks to multiple albums, remove tracks from an album without interrupting playback, and curate a dedicated Favorites library.
* **Named Section Dividers & Custom Sequencing:** Insert custom section headers (e.g., *Side A / Side B*) into albums, reorder tracks via buttons or exact position numbers, and sort by Custom Sequence, Title, Artist, Year, or Date Added.
* **In-Place Audio Version Replacement:** Swap out an underlying audio file (e.g., replacing a demo with a final master) without losing album placement, metadata, or play state.

### Visuals & Personalization
* **Dynamic Synced Lyrics (`.lrc`):** Built-in `.lrc` parser and editor that highlights and auto-scrolls lyrics in real time, with tap-to-seek support.
* **Looping Video Canvas:** Attach muted, aspect-fill looping videos (`AVQueuePlayer` + `AVPlayerLooper`) to individual tracks for a full-stage Now Playing experience.
* **Themes & Accessibility:** Switch between *Classic*, *Modern*, *Futuristic*, and *Custom Accent* themes, adjust UI zoom scaling (`⌘+` / `⌘-`), and toggle button tooltips.

---

## Technical Architecture

| Layer | Technology | Implementation Highlights |
| :--- | :--- | :--- |
| **UI & Layout** | `SwiftUI` | 3-column `NavigationSplitView` studio layout, custom `WaveformScrubber`, spinning `VinylArtworkView`, and `@AppStorage`-backed `ThemeManager`. |
| **Persistence** | `SwiftData` | Many-to-many `Album` ↔ `Song` relationships, `@Attribute(.externalStorage)` for binary artwork, and persistent custom track ordering. |
| **Performance** | `NSCache` | In-memory `ArtworkCache` prevents redundant image decoding during fast list scrolling. |
| **Audio & Video** | `AVFoundation` | Dual `AVAudioPlayer` crossfade pipeline, async `AVURLAsset` metadata extraction, and `AVQueuePlayer`/`AVPlayerLooper` video canvases. |
| **OS Integration** | `MediaPlayer` | `MPRemoteCommandCenter` and `MPNowPlayingInfoCenter` bindings for lock screen, Control Center, and keyboard media keys. |

---

## Project Structure

```text
VetPlayer/
├── VetPlayerApp.swift          # App entry point, WindowGroup, Mini Player scene, & View menu commands
├── DataModels.swift            # SwiftData models (Album, Song), ArtworkCache, sorting, & .lrc parser
├── AudioPlayerViewModel.swift  # Singleton playback engine, queue, crossfade, ID3 extraction, & MediaPlayer
├── ThemeManager.swift          # Theme presets, custom hex colors, UI zoom scaling, & conditional tooltips
├── ContentView.swift           # 3-column studio shell, Home dashboard, Albums, Favorites, & Player dock
├── CustomUIComponents.swift    # WaveformScrubber, VinylArtworkView, & AlbumShelfCard
├── LyricsView.swift            # Synced .lrc reader, tap-to-seek, & built-in lyrics editor
└── VideoCanvasView.swift       # Cross-platform LoopingVideoPlayer & NowPlayingVisualView stage
```

---

## Getting Started

### Prerequisites
* **Xcode 15+**
* **macOS 14 (Sonoma)+** or **iOS 17+**

### Setup & Run
1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/VetPlayer.git
   cd VetPlayer
   ```
2. Open `VetPlayer.xcodeproj` in Xcode.
3. Select the **VetPlayer** target → **Signing & Capabilities**:
   * **App Sandbox (macOS):** Set *User Selected File* to **Read Only** (or *Read/Write*).
   * **Background Modes (iOS):** Enable **Audio, AirPlay, and Picture in Picture**.
4. Choose **My Mac** (or a connected iPhone) as the run destination and press **`⌘R`**.

---

## Roadmap (v1.1+)
* [ ] Custom UI mockup overhaul
* [ ] Audio equalizer (EQ) presets via `AVAudioEngine`
* [ ] iCloud Drive / CloudKit library sync across Mac and iPhone

---

## License
Distributed under the MIT License. See `LICENSE` for more information.
