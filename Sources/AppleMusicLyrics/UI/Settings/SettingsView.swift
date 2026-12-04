import AppKit
import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case appearance
    case floating
    case menuBar
    case diagnostics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return L("外观", "Appearance")
        case .floating: return L("浮动窗口", "Floating")
        case .menuBar: return L("菜单栏与导出", "Menu Bar")
        case .diagnostics: return L("诊断与更新", "Diagnostics")
        }
    }

    var symbol: String {
        switch self {
        case .appearance: return "paintbrush"
        case .floating: return "macwindow"
        case .menuBar: return "menubar.rectangle"
        case .diagnostics: return "stethoscope"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var state: AppUIState
    @State private var selectedTab: SettingsTab = .appearance

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            ScrollView {
                Group {
                    switch selectedTab {
                    case .appearance:
                        AppearanceSettingsPane(state: state)
                    case .floating:
                        FloatingSettingsPane(state: state)
                    case .menuBar:
                        MenuBarExportSettingsPane(state: state)
                    case .diagnostics:
                        DiagnosticsSettingsPane(state: state)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 580, height: 500)
        .id(state.appLanguage)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(SettingsTab.allCases) { tab in
                Button {
                    selectedTab = tab
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 16, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 11, weight: selectedTab == tab ? .semibold : .regular))
                    }
                    .frame(width: 96, height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedTab == tab ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(selectedTab == tab ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Appearance

private struct AppearanceSettingsPane: View {
    @ObservedObject var state: AppUIState

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: L("语言 / Language", "Language")) {
                HStack {
                    Text(L("界面语言", "Interface Language"))
                    Spacer()
                    Picker(
                        "",
                        selection: Binding(
                            get: { state.appLanguage },
                            set: { state.setAppLanguage($0) }
                        )
                    ) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.title).tag(language)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 320)
                }
            }

            SettingsCard(title: L("主题配色预设", "Theme Presets")) {
                HStack(spacing: 10) {
                    ForEach(FloatingThemePreset.all) { preset in
                        Button {
                            state.applyThemePreset(preset)
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    LinearGradient(
                                        colors: preset.previewBackground,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    VStack(spacing: 3) {
                                        Text(L("此刻歌词", "Active Line"))
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(preset.previewActive)
                                        Text(L("下一句预览", "Next Line"))
                                            .font(.system(size: 9, weight: .medium))
                                            .foregroundStyle(preset.previewInactive)
                                    }
                                }
                                .frame(height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                                )
                                Text(preset.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SettingsCard(title: L("浮窗材质与背景", "Backdrop & Material")) {
                VStack(spacing: 12) {
                    SettingsToggleRow(
                        title: L("专辑封面氛围流光背景", "Ambient Artwork Glow"),
                        isOn: Binding(
                            get: { state.floatingAmbientBackdrop },
                            set: { state.setFloatingAmbientBackdrop($0) }
                        )
                    )

                    Divider()

                    HStack {
                        Text(L("毛玻璃强度", "Blur Strength"))
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.floatingBlurStrength },
                                set: { state.setFloatingBlurStrength($0) }
                            )
                        ) {
                            ForEach(FloatingLyricsBlurStrength.allCases, id: \.self) { strength in
                                Text(strength.title).tag(strength)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 210)
                    }

                    HStack {
                        Text(L("窗口不透明度", "Opacity"))
                        Spacer()
                        Slider(
                            value: Binding(
                                get: { state.floatingOpacity },
                                set: { state.setFloatingOpacity($0) }
                            ),
                            in: 0.35...1.0
                        )
                        .frame(width: 170)
                        Text("\(Int((state.floatingOpacity * 100).rounded()))%")
                            .font(.system(size: 12).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }

            SettingsCard(title: L("字号与自定义颜色", "Typography & Colors")) {
                VStack(spacing: 12) {
                    HStack {
                        Text(L("歌词字号比例", "Font Scale"))
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.floatingFontPercentage },
                                set: { state.setFloatingFontPercentage($0) }
                            )
                        ) {
                            ForEach(AppPreferences.floatingLyricsFontPercentages, id: \.self) { pct in
                                Text("\(pct)%").tag(pct)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 280)
                    }

                    Divider()

                    HStack {
                        ColorPicker(
                            L("高亮歌词颜色", "Active Color"),
                            selection: Binding(
                                get: { state.floatingActiveColor },
                                set: { state.setFloatingActiveColor($0) }
                            ),
                            supportsOpacity: true
                        )
                        Spacer(minLength: 24)
                        ColorPicker(
                            L("未高亮歌词颜色", "Inactive Color"),
                            selection: Binding(
                                get: { state.floatingInactiveColor },
                                set: { state.setFloatingInactiveColor($0) }
                            ),
                            supportsOpacity: true
                        )
                    }

                    HStack {
                        Spacer()
                        Button(L("恢复默认样式", "Reset Style")) {
                            state.resetFloatingStyle()
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }
}

// MARK: - Floating

private struct FloatingSettingsPane: View {
    @ObservedObject var state: AppUIState
    @State private var opensFullScreen = AppPreferences.immersiveOpensFullScreen
    @State private var onBuiltInDisplay = AppPreferences.immersiveOnBuiltInDisplay
    @State private var brightness = AppPreferences.backgroundBrightness

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: L("显示内容与模式", "Display & Mode")) {
                VStack(spacing: 12) {
                    HStack {
                        Text(L("默认显示模式", "Display Mode"))
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.floatingMode },
                                set: { state.setFloatingMode($0) }
                            )
                        ) {
                            ForEach(FloatingLyricsMode.allCases, id: \.self) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 190)
                    }

                    Divider()

                    SettingsToggleRow(
                        title: L("显示翻译歌词", "Show Translation"),
                        isOn: Binding(
                            get: { state.floatingShowTranslation },
                            set: { state.setFloatingShowTranslation($0) }
                        )
                    )

                    SettingsToggleRow(
                        title: L("显示发音（拼音 / 罗马音）", "Show Pronunciation"),
                        isOn: Binding(
                            get: { state.floatingShowTransliteration },
                            set: { state.setFloatingShowTransliteration($0) }
                        )
                    )

                    Divider()

                    SettingsToggleRow(
                        title: L("无逐字数据时模拟逐字推进", "Simulate Word-by-Word Sweep"),
                        isOn: Binding(
                            get: { state.floatingSimulateWordTiming },
                            set: { state.setFloatingSimulateWordTiming($0) }
                        )
                    )
                }
            }

            SettingsCard(title: L("多桌面与全屏行为", "Desktop & Full Screen")) {
                VStack(spacing: 12) {
                    HStack {
                        Text(L("桌面空间跟随", "Spaces"))
                        Spacer()
                        Picker(
                            "",
                            selection: Binding(
                                get: { state.floatingSpaceBehavior },
                                set: { state.setFloatingSpaceBehavior($0) }
                            )
                        ) {
                            ForEach(FloatingLyricsSpaceBehavior.allCases, id: \.self) { behavior in
                                Text(behavior.title).tag(behavior)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 210)
                    }

                    Divider()

                    SettingsToggleRow(
                        title: L("在全屏应用上方显示", "Show Above Full-Screen Apps"),
                        isOn: Binding(
                            get: { state.floatingShowOverFullScreen },
                            set: { state.setFloatingShowOverFullScreen($0) }
                        )
                    )
                }
            }

            SettingsCard(title: L("全屏歌词播放器", "Full-Screen Lyrics Player")) {
                VStack(spacing: 12) {
                    SettingsToggleRow(
                        title: L("打开时进入全屏", "Open in Full Screen"),
                        isOn: $opensFullScreen
                    )
                    .onChange(of: opensFullScreen) { AppPreferences.immersiveOpensFullScreen = $0 }

                    SettingsToggleRow(
                        title: L("优先在内建显示器打开", "Prefer Built-In Display"),
                        isOn: $onBuiltInDisplay
                    )
                    .onChange(of: onBuiltInDisplay) { AppPreferences.immersiveOnBuiltInDisplay = $0 }

                    Picker(L("背景亮度", "Background Brightness"), selection: $brightness) {
                        Text(L("较暗", "Darker")).tag(BackgroundBrightness.darker)
                        Text(L("均衡", "Balanced")).tag(BackgroundBrightness.balanced)
                        Text(L("较亮", "Brighter")).tag(BackgroundBrightness.brighter)
                    }
                    .onChange(of: brightness) { AppPreferences.backgroundBrightness = $0 }
                }
            }

            SettingsCard(title: L("全局快捷键与交互提示", "Shortcuts & Gestures")) {
                VStack(spacing: 8) {
                    ShortcutRow(label: L("显示 / 隐藏浮动歌词", "Toggle Floating Lyrics"), shortcut: "⌃ ⌥ L")
                    ShortcutRow(label: L("锁定 / 解锁浮动歌词", "Lock / Unlock Floating Lyrics"), shortcut: "⌃ ⌥ K")
                    ShortcutRow(label: L("锁定或穿透时临时交互", "Temporary Interaction When Locked"), shortcut: L("按住 ⌥", "Hold ⌥"))
                    ShortcutRow(label: L("双击浮窗顶部", "Double-Click Top Bar"), shortcut: L("切换全屏 / 还原", "Zoom / Restore"))
                }
            }
        }
    }
}

// MARK: - Menu Bar & Export

private struct MenuBarExportSettingsPane: View {
    @ObservedObject var state: AppUIState
    @State private var lrclibEnabled = AppPreferences.lrclibEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: L("菜单栏卡拉 OK 歌词颜色", "Menu Bar Karaoke Colors")) {
                VStack(spacing: 12) {
                    HStack {
                        ColorPicker(
                            L("高亮颜色", "Active Color"),
                            selection: Binding(
                                get: { state.menuBarActiveColor },
                                set: { state.setMenuBarActiveColor($0) }
                            ),
                            supportsOpacity: true
                        )
                        Spacer(minLength: 24)
                        ColorPicker(
                            L("未高亮颜色", "Inactive Color"),
                            selection: Binding(
                                get: { state.menuBarInactiveColor },
                                set: { state.setMenuBarInactiveColor($0) }
                            ),
                            supportsOpacity: true
                        )
                    }

                    HStack {
                        Spacer()
                        Button(L("恢复菜单栏默认颜色", "Reset Colors")) {
                            state.resetMenuBarColors()
                        }
                        .controlSize(.small)
                    }
                }
            }

            SettingsCard(title: L("歌词来源", "Lyrics Sources")) {
                SettingsToggleRow(
                    title: L("使用 LRCLIB 查找缺失歌词", "Search LRCLIB for Missing Lyrics"),
                    isOn: Binding(
                        get: { lrclibEnabled },
                        set: {
                            lrclibEnabled = $0
                            AppPreferences.lrclibEnabled = $0
                            state.onRefreshLyrics?()
                        }
                    )
                )
            }

            SettingsCard(title: L("导出歌词默认选项", "Lyrics Export Options")) {
                VStack(spacing: 12) {
                    SettingsToggleRow(
                        title: L("导出与拷贝时包含翻译", "Include Translation"),
                        isOn: Binding(
                            get: { state.exportIncludeTranslation },
                            set: { state.setExportIncludeTranslation($0) }
                        )
                    )

                    SettingsToggleRow(
                        title: L("导出与拷贝时包含发音", "Include Pronunciation"),
                        isOn: Binding(
                            get: { state.exportIncludeTransliteration },
                            set: { state.setExportIncludeTransliteration($0) }
                        )
                    )
                }
            }
        }
    }
}

// MARK: - Diagnostics & Updates

private struct DiagnosticsSettingsPane: View {
    @ObservedObject var state: AppUIState
    @State private var logText: String = DiagnosticLogger.shared.contents()
    @State private var filterText: String = ""
    @State private var copiedFeedback = false

    private var filteredLog: String {
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return logText }
        return logText
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.localizedCaseInsensitiveContains(query) }
            .joined(separator: "\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCard(title: L("软件更新", "Software Update")) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Music Lyrics")
                            .font(.system(size: 13, weight: .semibold))
                        Text(
                            L("版本 ", "Version ")
                                + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Dev")
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(state.isCheckingForUpdates ? L("正在检查…", "Checking…") : L("检查更新", "Check for Updates")) {
                        state.onCheckForUpdates?()
                    }
                    .disabled(state.isCheckingForUpdates)
                }
            }

            SettingsCard(title: L("诊断日志", "Diagnostic Log")) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        TextField(L("搜索日志关键字…", "Filter logs…"), text: $filterText)
                            .textFieldStyle(.roundedBorder)
                        Button(L("刷新", "Refresh")) {
                            logText = DiagnosticLogger.shared.contents()
                        }
                        Button(copiedFeedback ? L("已复制", "Copied") : L("复制", "Copy")) {
                            let pasteboard = NSPasteboard.general
                            pasteboard.clearContents()
                            pasteboard.setString(DiagnosticLogger.shared.contents(), forType: .string)
                            copiedFeedback = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedFeedback = false
                            }
                        }
                        Button(L("在访达中显示", "Reveal in Finder")) {
                            DiagnosticLogger.shared.prepareFile()
                            NSWorkspace.shared.activateFileViewerSelecting([DiagnosticLogger.shared.logFileURL])
                        }
                    }

                    ScrollView {
                        Text(filteredLog.isEmpty ? L("暂无日志", "No logs yet") : filteredLog)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(height: 190)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.black.opacity(0.06))
                    )
                }
            }
        }
        .onAppear {
            logText = DiagnosticLogger.shared.contents()
        }
    }
}

// MARK: - Shared UI Components

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
            content
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
    }
}

private struct ShortcutRow: View {
    let label: String
    let shortcut: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
            Spacer()
            Text(shortcut)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
        }
    }
}
