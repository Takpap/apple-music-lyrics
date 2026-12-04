import AppKit
import Foundation

/// How much the full-screen player darkens its artwork background.
enum BackgroundBrightness: String, CaseIterable {
    case darker
    case balanced
    case brighter

    var title: String {
        switch self {
        case .darker: return "Darker"
        case .balanced: return "Balanced"
        case .brighter: return "Brighter"
        }
    }

    /// Opacity of the black layer over the whole background.
    var shade: CGFloat {
        switch self {
        case .darker: return 0.36
        case .balanced: return 0.2
        case .brighter: return 0.06
        }
    }

    /// Extra darkening at the window's edges.
    var vignette: CGFloat {
        switch self {
        case .darker: return 0.32
        case .balanced: return 0.24
        case .brighter: return 0.16
        }
    }

    static let didChange = Notification.Name("local.applemusiclyrics.backgroundBrightnessChanged")
}


enum FloatingLyricsMode: String, CaseIterable {
    case immersive
    case desktop

    var title: String {
        switch self {
        case .immersive: return L("沉浸模式", "Immersive")
        case .desktop: return L("桌面模式", "Desktop")
        }
    }
}

enum FloatingLyricsSpaceBehavior: String, CaseIterable {
    case currentDesktop
    case allSpaces

    var title: String {
        switch self {
        case .currentDesktop: return L("当前桌面", "Current Desktop")
        case .allSpaces: return L("所有桌面", "All Desktops")
        }
    }
}

enum FloatingLyricsBlurStrength: String, CaseIterable {
    case subtle
    case regular
    case strong

    var title: String {
        switch self {
        case .subtle: return L("轻柔", "Subtle")
        case .regular: return L("标准", "Regular")
        case .strong: return L("浓郁", "Strong")
        }
    }

    var material: NSVisualEffectView.Material {
        switch self {
        case .subtle: return .sidebar
        case .regular: return .popover
        case .strong: return .hudWindow
        }
    }
}

enum AppPreferences {
    private enum Key {
        static let immersiveOpensFullScreen = "immersiveLyrics.opensFullScreen"
        static let immersiveOnBuiltInDisplay = "immersiveLyrics.onBuiltInDisplay"
        static let backgroundBrightness = "immersiveLyrics.backgroundBrightness"
        static let lrclibEnabled = "lyrics.lrclibEnabled"
        static let translationDownloadsOffered = "translation.downloadsOffered"
        static let floatingVisible = "floatingLyrics.visible"
        static let locked = "floatingLyrics.locked"
        static let clickThrough = "floatingLyrics.clickThrough"
        static let mode = "floatingLyrics.mode"
        static let opacity = "floatingLyrics.opacity"
        static let blurStrength = "floatingLyrics.blurStrength"
        static let ambientBackdrop = "floatingLyrics.ambientBackdrop"
        static let spaceBehavior = "floatingLyrics.spaceBehavior"
        static let showOverFullScreen = "floatingLyrics.showOverFullScreen"
        static let showTranslation = "floatingLyrics.showTranslation"
        static let showTransliteration = "floatingLyrics.showTransliteration"
        static let simulateWordTiming = "floatingLyrics.simulateWordTiming"
        static let framesByDisplay = "floatingLyrics.framesByDisplay"
        static let lastDisplay = "floatingLyrics.lastDisplay"
        static let immersiveHeight = "floatingLyrics.immersiveHeight"
        static let floatingFontScale = "floatingLyrics.fontScale"
        static let floatingActiveColor = "floatingLyrics.activeColor"
        static let floatingInactiveColor = "floatingLyrics.inactiveColor"
        static let menuBarActiveColor = "menuBarLyrics.activeColor"
        static let menuBarInactiveColor = "menuBarLyrics.inactiveColor"
        static let exportIncludeTranslation = "export.includeTranslation"
        static let exportIncludeTransliteration = "export.includeTransliteration"
        static let lastUpdateCheck = "updates.lastCheck"
        static let lastNotifiedVersion = "updates.lastNotifiedVersion"
        static let appLanguage = "app.language"
    }

    static var appLanguage: AppLanguage {
        get { enumValue(Key.appLanguage, default: .system) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Key.appLanguage) }
    }

    static let defaultMenuBarLyricsActiveColor = NSColor.labelColor.withAlphaComponent(0.96)
    static let defaultMenuBarLyricsInactiveColor = NSColor.labelColor.withAlphaComponent(0.42)

    static var lrclibEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Key.lrclibEnabled) }
        set { UserDefaults.standard.set(newValue, forKey: Key.lrclibEnabled) }
    }

    /// Whether the Apple-style lyrics player takes its own full-screen Space.
    static var immersiveOpensFullScreen: Bool {
        get { defaultedBool(Key.immersiveOpensFullScreen, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.immersiveOpensFullScreen) }
    }

    /// Open the full-screen player on the Mac's own display (when it has
    /// one) rather than the display with the active window.
    static var immersiveOnBuiltInDisplay: Bool {
        get { defaultedBool(Key.immersiveOnBuiltInDisplay, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.immersiveOnBuiltInDisplay) }
    }

    /// Languages whose on-device translation download was already offered
    /// automatically, so the prompt appears once per language.
    static var translationDownloadsOffered: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Key.translationDownloadsOffered) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: Key.translationDownloadsOffered) }
    }

    static var backgroundBrightness: BackgroundBrightness {
        get { enumValue(Key.backgroundBrightness, default: .balanced) }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: Key.backgroundBrightness)
            NotificationCenter.default.post(name: BackgroundBrightness.didChange, object: nil)
        }
    }

    static var floatingLyricsVisible: Bool {
        get { defaultedBool(Key.floatingVisible, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.floatingVisible) }
    }

    static var floatingLyricsLocked: Bool {
        get { UserDefaults.standard.bool(forKey: Key.locked) }
        set { UserDefaults.standard.set(newValue, forKey: Key.locked) }
    }

    static var floatingLyricsClickThrough: Bool {
        get { UserDefaults.standard.bool(forKey: Key.clickThrough) }
        set { UserDefaults.standard.set(newValue, forKey: Key.clickThrough) }
    }

    static var floatingLyricsMode: FloatingLyricsMode {
        get { enumValue(Key.mode, default: .immersive) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Key.mode) }
    }

    static var floatingLyricsOpacity: Double {
        get {
            guard UserDefaults.standard.object(forKey: Key.opacity) != nil else { return 0.92 }
            return min(1, max(0.35, UserDefaults.standard.double(forKey: Key.opacity)))
        }
        set { UserDefaults.standard.set(min(1, max(0.35, newValue)), forKey: Key.opacity) }
    }

    static var floatingLyricsBlurStrength: FloatingLyricsBlurStrength {
        get { enumValue(Key.blurStrength, default: .strong) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Key.blurStrength) }
    }

    static var floatingLyricsAmbientBackdrop: Bool {
        get { defaultedBool(Key.ambientBackdrop, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.ambientBackdrop) }
    }

    static var floatingLyricsSpaceBehavior: FloatingLyricsSpaceBehavior {
        get { enumValue(Key.spaceBehavior, default: .allSpaces) }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: Key.spaceBehavior) }
    }

    static var floatingLyricsShowOverFullScreen: Bool {
        get { defaultedBool(Key.showOverFullScreen, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showOverFullScreen) }
    }

    static var floatingLyricsShowTranslation: Bool {
        get { defaultedBool(Key.showTranslation, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showTranslation) }
    }

    static var floatingLyricsShowTransliteration: Bool {
        get { defaultedBool(Key.showTransliteration, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.showTransliteration) }
    }

    static var floatingLyricsSimulateWordTiming: Bool {
        get { defaultedBool(Key.simulateWordTiming, default: false) }
        set { UserDefaults.standard.set(newValue, forKey: Key.simulateWordTiming) }
    }

    static var exportIncludeTranslation: Bool {
        get { defaultedBool(Key.exportIncludeTranslation, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: Key.exportIncludeTranslation) }
    }

    static var exportIncludeTransliteration: Bool {
        get { defaultedBool(Key.exportIncludeTransliteration, default: false) }
        set { UserDefaults.standard.set(newValue, forKey: Key.exportIncludeTransliteration) }
    }

    static var lyricsExportOptions: LyricsExportOptions {
        LyricsExportOptions(
            includeTranslation: exportIncludeTranslation,
            includeTransliteration: exportIncludeTransliteration
        )
    }

    static var floatingLyricsFramesByDisplay: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: Key.framesByDisplay) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: Key.framesByDisplay) }
    }

    static var floatingLyricsLastDisplay: String? {
        get { UserDefaults.standard.string(forKey: Key.lastDisplay) }
        set { UserDefaults.standard.set(newValue, forKey: Key.lastDisplay) }
    }

    static var floatingLyricsImmersiveHeight: Double {
        get {
            guard UserDefaults.standard.object(forKey: Key.immersiveHeight) != nil else { return 380 }
            return max(220, UserDefaults.standard.double(forKey: Key.immersiveHeight))
        }
        set { UserDefaults.standard.set(max(220, newValue), forKey: Key.immersiveHeight) }
    }

    static let floatingLyricsFontPercentages = [75, 90, 100, 115, 130, 150]

    static var floatingLyricsFontPercentage: Int {
        get {
            let value = UserDefaults.standard.integer(forKey: Key.floatingFontScale)
            return floatingLyricsFontPercentages.contains(value) ? value : 100
        }
        set { UserDefaults.standard.set(newValue, forKey: Key.floatingFontScale) }
    }

    static var floatingLyricsActiveColor: NSColor? {
        get { storedColor(Key.floatingActiveColor) }
        set { storeFloatingColor(newValue, forKey: Key.floatingActiveColor) }
    }

    static var floatingLyricsInactiveColor: NSColor? {
        get { storedColor(Key.floatingInactiveColor) }
        set { storeFloatingColor(newValue, forKey: Key.floatingInactiveColor) }
    }

    static let defaultFloatingLyricsActiveColor = NSColor.labelColor.withAlphaComponent(0.98)
    static let defaultFloatingLyricsInactiveColor = NSColor.labelColor.withAlphaComponent(0.30)

    static func resetFloatingLyricsStyle() {
        [Key.floatingFontScale, Key.floatingActiveColor, Key.floatingInactiveColor]
            .forEach(UserDefaults.standard.removeObject(forKey:))
    }

    private static func storeFloatingColor(_ color: NSColor?, forKey key: String) {
        if let color {
            setColor(color, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static var menuBarLyricsActiveColor: NSColor {
        get { color(Key.menuBarActiveColor, default: defaultMenuBarLyricsActiveColor) }
        set { setColor(newValue, forKey: Key.menuBarActiveColor) }
    }

    static var menuBarLyricsInactiveColor: NSColor {
        get { color(Key.menuBarInactiveColor, default: defaultMenuBarLyricsInactiveColor) }
        set { setColor(newValue, forKey: Key.menuBarInactiveColor) }
    }

    static func resetMenuBarLyricsColors() {
        [Key.menuBarActiveColor, Key.menuBarInactiveColor]
            .forEach(UserDefaults.standard.removeObject(forKey:))
    }

    static var lastUpdateCheck: Date? {
        get { UserDefaults.standard.object(forKey: Key.lastUpdateCheck) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: Key.lastUpdateCheck) }
    }

    static var lastNotifiedUpdateVersion: String? {
        get { UserDefaults.standard.string(forKey: Key.lastNotifiedVersion) }
        set { UserDefaults.standard.set(newValue, forKey: Key.lastNotifiedVersion) }
    }

    private static func defaultedBool(_ key: String, default value: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) == nil
            ? value
            : UserDefaults.standard.bool(forKey: key)
    }

    private static func enumValue<T: RawRepresentable>(
        _ key: String,
        default value: T
    ) -> T where T.RawValue == String {
        guard let rawValue = UserDefaults.standard.string(forKey: key),
              let result = T(rawValue: rawValue) else { return value }
        return result
    }

    private static func color(_ key: String, default defaultColor: NSColor) -> NSColor {
        storedColor(key) ?? defaultColor
    }

    private static func storedColor(_ key: String) -> NSColor? {
        guard let stored = UserDefaults.standard.array(forKey: key), stored.count == 4 else {
            return nil
        }
        let components = stored.compactMap { ($0 as? NSNumber)?.doubleValue }
        guard components.count == 4,
              components.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
            return nil
        }
        return NSColor(
            srgbRed: CGFloat(components[0]),
            green: CGFloat(components[1]),
            blue: CGFloat(components[2]),
            alpha: CGFloat(components[3])
        )
    }

    private static func setColor(_ color: NSColor, forKey key: String) {
        guard let color = color.usingColorSpace(.sRGB) else { return }
        let components = [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
            .map(Double.init)
        guard components.allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return }
        UserDefaults.standard.set(components, forKey: key)
    }
}
