import AppKit
import SwiftUI

struct FloatingAmbientBackdropView: View {
    @ObservedObject var state: AppUIState

    var body: some View {
        ZStack {
            if state.floatingAmbientBackdrop,
               !state.floatingLocked,
               let artwork = state.artworkImage {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(1.35)
                    .blur(radius: 56)
                    .saturation(1.35)
                    .opacity(0.32 * state.floatingOpacity)
                    .animation(.easeInOut(duration: 0.8), value: state.artworkImage)
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

struct FloatingHeaderOverlayView: View {
    @ObservedObject var state: AppUIState
    let isHovering: Bool
    let onToggleLocked: () -> Void
    let onToggleClickThrough: () -> Void
    let onToggleMode: () -> Void
    let onHide: () -> Void

    private var titleText: String {
        switch state.status {
        case .idle: return L("未播放", "No Track")
        case .musicNotRunning: return L("音乐未运行", "Music Not Running")
        case .stopped: return L("播放已停止", "Playback Stopped")
        case .loadingLyrics(let track), .noLyrics(let track): return track.title
        case .showing(let track, _, _): return track.title
        case .error: return L("无法显示歌词", "Unable to Show Lyrics")
        }
    }

    private var subtitleText: String {
        switch state.status {
        case .idle, .stopped, .error:
            return ""
        case .musicNotRunning:
            return L("打开“音乐”以同步歌词", "Open Music to sync lyrics")
        case .loadingLyrics(let track):
            return track.artist
        case .showing(let track, _, _), .noLyrics(let track):
            let playback = track.state == .paused ? L("已暂停", "Paused") : L("播放中", "Playing")
            return track.artist.isEmpty ? playback : "\(track.artist) · \(playback)"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            if !state.floatingLocked {
                HStack(spacing: 8) {
                    miniArtwork
                    VStack(alignment: .leading, spacing: 1) {
                        Text(titleText)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary.opacity(0.92))
                            .lineLimit(1)
                        if !subtitleText.isEmpty {
                            Text(subtitleText)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary.opacity(0.8))
                                .lineLimit(1)
                        }
                    }
                }
            }

            Spacer(minLength: 8)

            if isHovering {
                HStack(spacing: 3) {
                    if let track = state.currentTrack {
                        toolbarButton(
                            symbol: track.state == .playing ? "pause.fill" : "play.fill",
                            help: track.state == .playing ? L("暂停", "Pause") : L("播放", "Play"),
                            isActive: false
                        ) {
                            state.onTogglePlayPause?()
                        }
                    }

                    translationMenuButton

                    toolbarButton(
                        symbol: state.floatingLocked ? "lock.fill" : "lock.open",
                        help: state.floatingLocked ? L("解锁浮动歌词", "Unlock Floating Lyrics") : L("锁定浮动歌词", "Lock Floating Lyrics"),
                        isActive: state.floatingLocked,
                        action: onToggleLocked
                    )

                    toolbarButton(
                        symbol: state.floatingClickThrough ? "cursorarrow.slash" : "cursorarrow.rays",
                        help: state.floatingClickThrough ? L("关闭鼠标穿透", "Disable Click-Through") : L("开启鼠标穿透", "Enable Click-Through"),
                        isActive: state.floatingClickThrough,
                        action: onToggleClickThrough
                    )

                    toolbarButton(
                        symbol: state.floatingMode == .immersive
                            ? "rectangle.compress.vertical"
                            : "rectangle.expand.vertical",
                        help: L("切换沉浸 / 桌面模式", "Switch Immersive / Desktop Mode"),
                        isActive: false,
                        action: onToggleMode
                    )

                    toolbarButton(
                        symbol: "gearshape",
                        help: L("偏好设置", "Settings"),
                        isActive: false
                    ) {
                        state.onOpenSettings?()
                    }

                    toolbarButton(
                        symbol: "xmark",
                        help: L("隐藏浮动歌词", "Hide Floating Lyrics"),
                        isActive: false,
                        action: onHide
                    )
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .trailing)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .animation(.easeOut(duration: 0.16), value: isHovering)
        .id(state.appLanguage)
    }

    private var miniArtwork: some View {
        Group {
            if let artwork = state.artworkImage {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.primary.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 26, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 3, y: 1)
    }

    private var translationMenuButton: some View {
        let hasAny = state.hasAvailableTranslation || state.hasAvailableTransliteration
        let isAnyActive = (state.hasAvailableTranslation && state.floatingShowTranslation)
            || (state.hasAvailableTransliteration && state.floatingShowTransliteration)

        return Menu {
            Button {
                state.setFloatingShowTranslation(!state.floatingShowTranslation)
            } label: {
                Label(
                    state.floatingShowTranslation ? L("隐藏翻译", "Hide Translation") : L("显示翻译", "Show Translation"),
                    systemImage: "character.bubble"
                )
            }
            .disabled(!state.hasAvailableTranslation)

            Button {
                state.setFloatingShowTransliteration(!state.floatingShowTransliteration)
            } label: {
                Label(
                    state.floatingShowTransliteration ? L("隐藏发音", "Hide Pronunciation") : L("显示发音", "Show Pronunciation"),
                    systemImage: "textformat.abc"
                )
            }
            .disabled(!state.hasAvailableTransliteration)
        } label: {
            Image(systemName: "character.bubble")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(
                    isAnyActive
                        ? Color.accentColor
                        : .primary.opacity(hasAny ? 0.85 : 0.35)
                )
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isAnyActive ? Color.accentColor.opacity(0.18) : Color.clear)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 24, height: 24)
        .disabled(!hasAny)
        .help(hasAny ? L("翻译与发音", "Translation & Pronunciation") : L("当前歌曲无翻译或发音", "No translation or pronunciation"))
    }

    private func toolbarButton(
        symbol: String,
        help: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(isActive ? Color.accentColor : .primary.opacity(0.85))
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isActive ? Color.accentColor.opacity(0.18) : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct FloatingProgressBarView: View {
    @ObservedObject var state: AppUIState
    let isHovering: Bool

    var body: some View {
        if isHovering,
           !state.floatingLocked,
           let track = state.currentTrack,
           track.duration > 0 {
            let fraction = min(1, max(0, track.position / track.duration))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.16))
                        .frame(height: 3)
                    Capsule()
                        .fill(Color.accentColor.opacity(0.9))
                        .frame(width: max(3, geo.size.width * fraction), height: 3)
                }
                .frame(height: 10)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onEnded { value in
                            let ratio = min(1, max(0, value.location.x / max(1, geo.size.width)))
                            state.onSeek?(track.duration * ratio)
                        }
                )
            }
            .frame(height: 10)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .transition(.opacity)
        }
    }
}

struct FloatingStatusOverlayView: View {
    @ObservedObject var state: AppUIState

    private var shouldShow: Bool {
        switch state.status {
        case .showing(_, let lyrics, _):
            return !lyrics.isSynced && (lyrics.plainText?.isEmpty ?? true)
        default:
            return true
        }
    }

    var body: some View {
        if shouldShow {
            Group {
                if state.floatingLocked {
                    lockedStatusView
                } else {
                    unlockedStatusView
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.25), value: state.status)
            .id(state.appLanguage)
        }
    }

    @ViewBuilder
    private var lockedStatusView: some View {
        switch state.status {
        case .loadingLyrics(let track):
            Text("♪  \(track.displayName)")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .shadow(color: .black.opacity(0.45), radius: 6, y: 2)
                .lineLimit(1)
        default:
            EmptyView()
        }
    }

    private var unlockedStatusView: some View {
        VStack(spacing: 10) {
            switch state.status {
            case .idle:
                statusContent(
                    symbol: "music.note",
                    title: L("等待播放音乐", "Waiting for Music"),
                    subtitle: L("在 Apple Music 中播放歌曲即可显示逐字歌词", "Play a track in Apple Music to display lyrics"),
                    actionTitle: L("打开音乐", "Open Music"),
                    action: { state.onOpenMusic?() }
                )

            case .musicNotRunning:
                statusContent(
                    symbol: "play.circle",
                    title: L("Apple Music 未运行", "Apple Music Is Not Running"),
                    subtitle: L("启动“音乐”应用并播放任意歌曲", "Launch Music and start playing a song"),
                    actionTitle: L("打开音乐", "Open Music"),
                    action: { state.onOpenMusic?() }
                )

            case .stopped:
                statusContent(
                    symbol: "stop.circle",
                    title: L("播放已停止", "Playback Stopped"),
                    subtitle: L("点击播放继续同步歌词", "Resume playback to sync lyrics"),
                    actionTitle: nil,
                    action: nil
                )

            case .loadingLyrics(let track):
                VStack(spacing: 6) {
                    Text(track.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.88))
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

            case .noLyrics:
                statusContent(
                    symbol: "text.quote",
                    title: L("暂未找到缓存歌词", "No Cached Lyrics Found"),
                    subtitle: L("请在 Apple Music 中打开一次歌词面板，或点击刷新重试", "Open the lyrics panel in Apple Music once, or click Refresh"),
                    actionTitle: L("刷新歌词", "Refresh Lyrics"),
                    action: { state.onRefreshLyrics?() }
                )

            case .showing:
                statusContent(
                    symbol: "text.quote",
                    title: L("暂无歌词", "No Lyrics"),
                    subtitle: nil,
                    actionTitle: nil,
                    action: nil
                )

            case .error(let message):
                let isPermissionError = message.localizedCaseInsensitiveContains("Automation")
                    || message.contains("自动化")
                statusContent(
                    symbol: isPermissionError ? "lock.shield" : "exclamationmark.triangle",
                    title: isPermissionError ? L("需要“自动化”控制权限", "Automation Permission Required") : L("无法获取播放信息", "Unable to Read Playback"),
                    subtitle: isPermissionError
                        ? L("请在系统设置 → 隐私与安全性 → 自动化 中允许控制“音乐”", "Allow controlling Music in System Settings → Privacy & Security → Automation")
                        : message,
                    actionTitle: isPermissionError ? L("打开系统设置", "Open System Settings") : L("重试", "Retry"),
                    action: {
                        if isPermissionError {
                            state.onOpenAutomationSettings?()
                        } else {
                            state.onRefreshLyrics?()
                        }
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func statusContent(
        symbol: String,
        title: String,
        subtitle: String?,
        actionTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 26, weight: .medium))
            .foregroundStyle(.secondary.opacity(0.85))
        Text(title)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.primary.opacity(0.88))
            .multilineTextAlignment(.center)
        if let subtitle, !subtitle.isEmpty {
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        if let actionTitle, let action {
            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(.top, 2)
        }
    }
}
