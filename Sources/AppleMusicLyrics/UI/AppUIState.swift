import AppKit
import Combine
import SwiftUI

struct FloatingThemePreset: Identifiable {
    let id: String
    let zhName: String
    let enName: String
    let activeColor: NSColor?
    let inactiveColor: NSColor?
    let previewActive: Color
    let previewInactive: Color
    let previewBackground: [Color]

    var name: String { L(zhName, enName) }

    static let all: [FloatingThemePreset] = [
        FloatingThemePreset(
            id: "system",
            zhName: "原生默认",
            enName: "System",
            activeColor: nil,
            inactiveColor: nil,
            previewActive: .white,
            previewInactive: .white.opacity(0.35),
            previewBackground: [Color(red: 0.16, green: 0.17, blue: 0.21), Color(red: 0.10, green: 0.11, blue: 0.14)]
        ),
        FloatingThemePreset(
            id: "pureWhite",
            zhName: "极光纯白",
            enName: "Pure White",
            activeColor: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.98),
            inactiveColor: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.34),
            previewActive: .white,
            previewInactive: .white.opacity(0.36),
            previewBackground: [Color(red: 0.12, green: 0.16, blue: 0.24), Color(red: 0.08, green: 0.10, blue: 0.16)]
        ),
        FloatingThemePreset(
            id: "warmAmber",
            zhName: "暖调琥珀",
            enName: "Warm Amber",
            activeColor: NSColor(srgbRed: 1.0, green: 0.87, blue: 0.62, alpha: 0.98),
            inactiveColor: NSColor(srgbRed: 1.0, green: 0.92, blue: 0.78, alpha: 0.32),
            previewActive: Color(red: 1.0, green: 0.87, blue: 0.62),
            previewInactive: Color(red: 1.0, green: 0.92, blue: 0.78).opacity(0.35),
            previewBackground: [Color(red: 0.24, green: 0.15, blue: 0.10), Color(red: 0.14, green: 0.09, blue: 0.07)]
        ),
        FloatingThemePreset(
            id: "applePink",
            zhName: "霓虹绯红",
            enName: "Crimson",
            activeColor: NSColor(srgbRed: 1.0, green: 0.31, blue: 0.48, alpha: 0.98),
            inactiveColor: NSColor(srgbRed: 1.0, green: 0.85, blue: 0.89, alpha: 0.34),
            previewActive: Color(red: 1.0, green: 0.31, blue: 0.48),
            previewInactive: Color(red: 1.0, green: 0.85, blue: 0.89).opacity(0.38),
            previewBackground: [Color(red: 0.23, green: 0.09, blue: 0.15), Color(red: 0.12, green: 0.06, blue: 0.10)]
        )
    ]
}

@MainActor
final class AppUIState: ObservableObject {
    // MARK: - Live playback & lyrics state

    @Published var status: AppStatus = .idle
    @Published var currentTrack: TrackInfo?
    @Published var currentLyrics: LyricsDocument?
    @Published var artworkImage: NSImage?
    @Published var isCheckingForUpdates = false

    var hasAvailableTranslation: Bool {
        currentLyrics?.lines.contains { !($0.translation?.isEmpty ?? true) } ?? false
    }

    var hasAvailableTransliteration: Bool {
        currentLyrics?.lines.contains { !($0.transliteration?.isEmpty ?? true) } ?? false
    }

    // MARK: - Preferences

    @Published var appLanguage: AppLanguage = AppPreferences.appLanguage
    @Published var floatingVisible: Bool = AppPreferences.floatingLyricsVisible
    @Published var floatingLocked: Bool = AppPreferences.floatingLyricsLocked
    @Published var floatingClickThrough: Bool = AppPreferences.floatingLyricsClickThrough
    @Published var floatingMode: FloatingLyricsMode = AppPreferences.floatingLyricsMode
    @Published var floatingOpacity: Double = AppPreferences.floatingLyricsOpacity
    @Published var floatingBlurStrength: FloatingLyricsBlurStrength = AppPreferences.floatingLyricsBlurStrength
    @Published var floatingAmbientBackdrop: Bool = AppPreferences.floatingLyricsAmbientBackdrop
    @Published var floatingSpaceBehavior: FloatingLyricsSpaceBehavior = AppPreferences.floatingLyricsSpaceBehavior
    @Published var floatingShowOverFullScreen: Bool = AppPreferences.floatingLyricsShowOverFullScreen
    @Published var floatingShowTranslation: Bool = AppPreferences.floatingLyricsShowTranslation
    @Published var floatingShowTransliteration: Bool = AppPreferences.floatingLyricsShowTransliteration
    @Published var floatingSimulateWordTiming: Bool = AppPreferences.floatingLyricsSimulateWordTiming
    @Published var floatingFontPercentage: Int = AppPreferences.floatingLyricsFontPercentage

    @Published var floatingActiveColor: Color = Color(
        nsColor: AppPreferences.floatingLyricsActiveColor ?? AppPreferences.defaultFloatingLyricsActiveColor
    )
    @Published var floatingInactiveColor: Color = Color(
        nsColor: AppPreferences.floatingLyricsInactiveColor ?? AppPreferences.defaultFloatingLyricsInactiveColor
    )
    @Published var menuBarActiveColor: Color = Color(nsColor: AppPreferences.menuBarLyricsActiveColor)
    @Published var menuBarInactiveColor: Color = Color(nsColor: AppPreferences.menuBarLyricsInactiveColor)

    @Published var exportIncludeTranslation: Bool = AppPreferences.exportIncludeTranslation
    @Published var exportIncludeTransliteration: Bool = AppPreferences.exportIncludeTransliteration

    // MARK: - Callbacks to AppDelegate / Controllers

    var onToggleFloating: (() -> Void)?
    var onToggleFloatingLock: (() -> Void)?
    var onToggleFloatingClickThrough: (() -> Void)?
    var onSelectFloatingMode: ((FloatingLyricsMode) -> Void)?
    var onFloatingAppearanceChanged: (() -> Void)?
    var onFloatingSpaceChanged: (() -> Void)?
    var onFloatingSupplementaryChanged: (() -> Void)?
    var onFloatingStyleChanged: (() -> Void)?
    var onMenuBarColorsChanged: (() -> Void)?

    var onPreviousTrack: (() -> Void)?
    var onTogglePlayPause: (() -> Void)?
    var onNextTrack: (() -> Void)?
    var onSeek: ((TimeInterval) -> Void)?
    var onOpenMusic: (() -> Void)?
    var onRefreshLyrics: (() -> Void)?
    var onExportLyrics: ((LyricsExportFormat) -> Void)?
    var onCopyLyrics: (() -> Void)?
    var onCheckForUpdates: (() -> Void)?
    var onToggleImmersive: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onOpenAutomationSettings: (() -> Void)?
    var onQuit: (() -> Void)?

    // MARK: - Artwork loading

    private var loadedArtworkURL: URL?
    private var artworkTask: URLSessionDataTask?
    private var artworkCache: [URL: NSImage] = [:]

    deinit {
        artworkTask?.cancel()
    }

    func apply(status: AppStatus) {
        self.status = status
        switch status {
        case .idle, .musicNotRunning, .stopped, .error:
            currentTrack = nil
            currentLyrics = nil
            updateArtwork(url: nil)

        case .loadingLyrics(let track):
            currentTrack = track
            currentLyrics = nil

        case .showing(let track, let lyrics, _):
            currentTrack = track
            currentLyrics = lyrics
            updateArtwork(url: lyrics.artworkURL)

        case .noLyrics(let track):
            currentTrack = track
            currentLyrics = nil
            updateArtwork(url: nil)
        }
    }

    func updateTrackProgress(_ track: TrackInfo) {
        currentTrack = track
    }

    func updateArtwork(url: URL?) {
        guard loadedArtworkURL != url else { return }
        loadedArtworkURL = url
        artworkTask?.cancel()
        artworkTask = nil

        guard let url else {
            artworkImage = nil
            return
        }
        if let cached = artworkCache[url] {
            artworkImage = cached
            return
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        request.timeoutInterval = 10
        artworkTask = URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data, let image = NSImage(data: data) else { return }
            DispatchQueue.main.async {
                guard let self, self.loadedArtworkURL == url else { return }
                if self.artworkCache.count > 24 {
                    self.artworkCache.removeAll()
                }
                self.artworkCache[url] = image
                self.artworkImage = image
            }
        }
        artworkTask?.resume()
    }

    // MARK: - Preference mutations

    func setAppLanguage(_ language: AppLanguage) {
        appLanguage = language
        AppPreferences.appLanguage = language
        objectWillChange.send()
    }

    func setFloatingMode(_ mode: FloatingLyricsMode) {
        guard floatingMode != mode else { return }
        floatingMode = mode
        AppPreferences.floatingLyricsMode = mode
        onSelectFloatingMode?(mode)
    }

    func setFloatingOpacity(_ value: Double) {
        floatingOpacity = value
        AppPreferences.floatingLyricsOpacity = value
        onFloatingAppearanceChanged?()
    }

    func setFloatingBlurStrength(_ strength: FloatingLyricsBlurStrength) {
        floatingBlurStrength = strength
        AppPreferences.floatingLyricsBlurStrength = strength
        onFloatingAppearanceChanged?()
    }

    func setFloatingAmbientBackdrop(_ enabled: Bool) {
        floatingAmbientBackdrop = enabled
        AppPreferences.floatingLyricsAmbientBackdrop = enabled
        onFloatingAppearanceChanged?()
    }

    func setFloatingSpaceBehavior(_ behavior: FloatingLyricsSpaceBehavior) {
        floatingSpaceBehavior = behavior
        AppPreferences.floatingLyricsSpaceBehavior = behavior
        onFloatingSpaceChanged?()
    }

    func setFloatingShowOverFullScreen(_ enabled: Bool) {
        floatingShowOverFullScreen = enabled
        AppPreferences.floatingLyricsShowOverFullScreen = enabled
        onFloatingSpaceChanged?()
    }

    func setFloatingShowTranslation(_ enabled: Bool) {
        floatingShowTranslation = enabled
        AppPreferences.floatingLyricsShowTranslation = enabled
        onFloatingSupplementaryChanged?()
    }

    func setFloatingShowTransliteration(_ enabled: Bool) {
        floatingShowTransliteration = enabled
        AppPreferences.floatingLyricsShowTransliteration = enabled
        onFloatingSupplementaryChanged?()
    }

    func setFloatingSimulateWordTiming(_ enabled: Bool) {
        floatingSimulateWordTiming = enabled
        AppPreferences.floatingLyricsSimulateWordTiming = enabled
        onFloatingStyleChanged?()
        onMenuBarColorsChanged?()
    }

    func setFloatingFontPercentage(_ percentage: Int) {
        floatingFontPercentage = percentage
        AppPreferences.floatingLyricsFontPercentage = percentage
        onFloatingStyleChanged?()
    }

    func setFloatingActiveColor(_ color: Color) {
        floatingActiveColor = color
        AppPreferences.floatingLyricsActiveColor = NSColor(color)
        onFloatingStyleChanged?()
    }

    func setFloatingInactiveColor(_ color: Color) {
        floatingInactiveColor = color
        AppPreferences.floatingLyricsInactiveColor = NSColor(color)
        onFloatingStyleChanged?()
    }

    func applyThemePreset(_ preset: FloatingThemePreset) {
        AppPreferences.floatingLyricsActiveColor = preset.activeColor
        AppPreferences.floatingLyricsInactiveColor = preset.inactiveColor
        floatingActiveColor = Color(
            nsColor: preset.activeColor ?? AppPreferences.defaultFloatingLyricsActiveColor
        )
        floatingInactiveColor = Color(
            nsColor: preset.inactiveColor ?? AppPreferences.defaultFloatingLyricsInactiveColor
        )
        onFloatingStyleChanged?()
    }

    func resetFloatingStyle() {
        AppPreferences.resetFloatingLyricsStyle()
        floatingFontPercentage = AppPreferences.floatingLyricsFontPercentage
        floatingActiveColor = Color(nsColor: AppPreferences.defaultFloatingLyricsActiveColor)
        floatingInactiveColor = Color(nsColor: AppPreferences.defaultFloatingLyricsInactiveColor)
        onFloatingStyleChanged?()
    }

    func setMenuBarActiveColor(_ color: Color) {
        menuBarActiveColor = color
        AppPreferences.menuBarLyricsActiveColor = NSColor(color)
        onMenuBarColorsChanged?()
    }

    func setMenuBarInactiveColor(_ color: Color) {
        menuBarInactiveColor = color
        AppPreferences.menuBarLyricsInactiveColor = NSColor(color)
        onMenuBarColorsChanged?()
    }

    func resetMenuBarColors() {
        AppPreferences.resetMenuBarLyricsColors()
        menuBarActiveColor = Color(nsColor: AppPreferences.defaultMenuBarLyricsActiveColor)
        menuBarInactiveColor = Color(nsColor: AppPreferences.defaultMenuBarLyricsInactiveColor)
        onMenuBarColorsChanged?()
    }

    func setExportIncludeTranslation(_ enabled: Bool) {
        exportIncludeTranslation = enabled
        AppPreferences.exportIncludeTranslation = enabled
    }

    func setExportIncludeTransliteration(_ enabled: Bool) {
        exportIncludeTransliteration = enabled
        AppPreferences.exportIncludeTransliteration = enabled
    }
}
