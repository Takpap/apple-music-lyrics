import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var state: AppUIState
    let onDismiss: () -> Void

    @State private var isDraggingSlider = false
    @State private var dragPosition: Double = 0

    private var activeTrack: TrackInfo? { state.currentTrack }
    private var hasExportableLyrics: Bool {
        guard let lyrics = state.currentLyrics else { return false }
        return LyricsExportFormat.plainText.isAvailable(for: lyrics)
    }

    var body: some View {
        VStack(spacing: 12) {
            playerCard
            quickControlsGrid
            supplementaryStrip
            Divider().opacity(0.6)
            footerActionBar
        }
        .padding(14)
        .frame(width: 326)
        .background(.regularMaterial)
        .id(state.appLanguage)
    }

    // MARK: - Mini Player Card

    private var playerCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                artworkThumbnail
                    .onTapGesture {
                        onDismiss()
                        state.onOpenMusic?()
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(playerTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                    Text(playerSubtitle)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 16) {
                        transportButton(symbol: "backward.fill", size: 13, help: L("上一首", "Previous Track")) {
                            state.onPreviousTrack?()
                        }
                        transportButton(
                            symbol: activeTrack?.state == .playing ? "pause.fill" : "play.fill",
                            size: 16,
                            help: activeTrack?.state == .playing ? L("暂停", "Pause") : L("播放", "Play")
                        ) {
                            state.onTogglePlayPause?()
                        }
                        transportButton(symbol: "forward.fill", size: 13, help: L("下一首", "Next Track")) {
                            state.onNextTrack?()
                        }
                    }
                    .padding(.top, 4)
                    .disabled(activeTrack == nil)
                    .opacity(activeTrack == nil ? 0.45 : 1)
                }
                Spacer(minLength: 0)
            }

            progressBar
        }
        .padding(12)
        .background {
            ZStack {
                Color.primary.opacity(0.06)
                if let artwork = state.artworkImage {
                    Image(nsImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 28)
                        .opacity(0.24)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var artworkThumbnail: some View {
        Group {
            if let artwork = state.artworkImage {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.25), Color.primary.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .help(L("打开 Apple Music", "Open Apple Music"))
    }

    private func transportButton(symbol: String, size: CGFloat, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var progressBar: some View {
        let duration = max(activeTrack?.duration ?? 0, 0)
        let current = isDraggingSlider ? dragPosition : min(duration, max(0, activeTrack?.position ?? 0))
        let fraction = duration > 0 ? min(1, max(0, current / duration)) : 0

        return VStack(spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.14))
                        .frame(height: 4)
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: max(4, geo.size.width * fraction), height: 4)
                }
                .frame(height: 12)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard duration > 0 else { return }
                            isDraggingSlider = true
                            let ratio = min(1, max(0, value.location.x / max(1, geo.size.width)))
                            dragPosition = duration * ratio
                        }
                        .onEnded { value in
                            guard duration > 0 else { return }
                            let ratio = min(1, max(0, value.location.x / max(1, geo.size.width)))
                            let target = duration * ratio
                            dragPosition = target
                            isDraggingSlider = false
                            state.onSeek?(target)
                        }
                )
            }
            .frame(height: 12)
            .disabled(duration <= 0)

            HStack {
                Text(formatTime(current))
                Spacer()
                Text("-\(formatTime(max(0, duration - current)))")
            }
            .font(.system(size: 10).monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Control Center Quick Tiles

    private var quickControlsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ControlTileButton(
                title: L("浮动歌词", "Floating Lyrics"),
                subtitle: state.floatingVisible ? L("已开启", "Visible") : L("已隐藏", "Hidden"),
                symbol: state.floatingVisible ? "captions.bubble.fill" : "captions.bubble",
                isActive: state.floatingVisible
            ) {
                state.onToggleFloating?()
            }

            ControlTileButton(
                title: L("锁定位置", "Lock Position"),
                subtitle: state.floatingLocked ? L("已锁定", "Locked") : L("可拖动", "Unlocked"),
                symbol: state.floatingLocked ? "lock.fill" : "lock.open",
                isActive: state.floatingLocked
            ) {
                state.onToggleFloatingLock?()
            }

            ControlTileButton(
                title: L("鼠标穿透", "Click-Through"),
                subtitle: state.floatingClickThrough ? L("已开启", "On") : L("已关闭", "Off"),
                symbol: state.floatingClickThrough ? "cursorarrow.slash" : "cursorarrow.rays",
                isActive: state.floatingClickThrough
            ) {
                state.onToggleFloatingClickThrough?()
            }

            ControlTileButton(
                title: state.floatingMode == .immersive ? L("沉浸模式", "Immersive") : L("桌面模式", "Desktop"),
                subtitle: L("点击切换", "Tap to switch"),
                symbol: state.floatingMode == .immersive ? "rectangle.expand.vertical" : "rectangle.compress.vertical",
                isActive: state.floatingMode == .immersive
            ) {
                let next: FloatingLyricsMode = state.floatingMode == .immersive ? .desktop : .immersive
                state.setFloatingMode(next)
            }
        }
    }

    // MARK: - Translation / Pronunciation Pills

    private var supplementaryStrip: some View {
        HStack(spacing: 8) {
            TogglePill(
                title: L("翻译", "Translate"),
                symbol: "character.bubble",
                isActive: state.floatingShowTranslation && state.hasAvailableTranslation,
                isEnabled: state.hasAvailableTranslation
            ) {
                state.setFloatingShowTranslation(!state.floatingShowTranslation)
            }
            .help(state.hasAvailableTranslation ? L("切换显示翻译", "Toggle translation") : L("当前歌曲无翻译", "No translation available"))

            TogglePill(
                title: L("发音", "Pronounce"),
                symbol: "textformat.abc",
                isActive: state.floatingShowTransliteration && state.hasAvailableTransliteration,
                isEnabled: state.hasAvailableTransliteration
            ) {
                state.setFloatingShowTransliteration(!state.floatingShowTransliteration)
            }
            .help(state.hasAvailableTransliteration ? L("切换显示发音", "Toggle pronunciation") : L("当前歌曲无发音", "No pronunciation available"))

            TogglePill(
                title: L("氛围背景", "Ambient"),
                symbol: "sparkles",
                isActive: state.floatingAmbientBackdrop,
                isEnabled: true
            ) {
                state.setFloatingAmbientBackdrop(!state.floatingAmbientBackdrop)
            }
        }
    }

    // MARK: - Footer Action Bar

    private var footerActionBar: some View {
        HStack(spacing: 8) {
            FooterIconButton(symbol: "arrow.clockwise", label: L("刷新", "Refresh")) {
                state.onRefreshLyrics?()
            }

            Menu {
                ForEach(LyricsExportFormat.allCases, id: \.rawValue) { format in
                    Button(L("导出为 \(format.title)…", "Export as \(format.title)…")) {
                        onDismiss()
                        state.onExportLyrics?(format)
                    }
                    .disabled(!(state.currentLyrics.map { format.isAvailable(for: $0) } ?? false))
                }
                Divider()
                Button(L("拷贝纯文本歌词", "Copy Plain Lyrics")) {
                    onDismiss()
                    state.onCopyLyrics?()
                }
                .disabled(!hasExportableLyrics)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 11.5, weight: .medium))
                    Text(L("导出", "Export"))
                        .font(.system(size: 11.5, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(!hasExportableLyrics)

            Spacer()

            FooterIconButton(symbol: "arrow.up.left.and.arrow.down.right", label: L("全屏歌词", "Full-Screen Lyrics")) {
                onDismiss()
                state.onToggleImmersive?()
            }
            FooterIconButton(symbol: "gearshape", label: L("设置", "Settings")) {
                onDismiss()
                state.onOpenSettings?()
            }

            Button {
                onDismiss()
                state.onQuit?()
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
            }
            .buttonStyle(.plain)
            .help(L("退出 Apple Music Lyrics", "Quit Apple Music Lyrics"))
        }
    }

    // MARK: - Helpers

    private var playerTitle: String {
        if let track = activeTrack, !track.title.isEmpty {
            return track.title
        }
        return "Apple Music Lyrics"
    }

    private var playerSubtitle: String {
        switch state.status {
        case .idle:
            return L("未播放歌曲", "Not Playing")
        case .musicNotRunning:
            return L("打开“音乐”并开始播放", "Open Music to start")
        case .stopped:
            return L("播放已停止", "Playback Stopped")
        case .loadingLyrics(let track):
            return track.artist.isEmpty ? L("正在加载歌词…", "Loading lyrics…") : "\(track.artist) · \(L("加载歌词…", "Loading…"))"
        case .showing(let track, _, _), .noLyrics(let track):
            if track.artist.isEmpty {
                return track.state == .paused ? L("已暂停", "Paused") : L("正在播放", "Playing")
            }
            return track.artist
        case .error(let message):
            return message
        }
    }

    private func formatTime(_ time: TimeInterval) -> String {
        let seconds = max(0, Int(time.rounded(.down)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct ControlTileButton: View {
    let title: String
    let subtitle: String
    let symbol: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(isActive ? Color.accentColor : Color.primary.opacity(0.10))
                        .frame(width: 28, height: 28)
                    Image(systemName: symbol)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(isActive ? .white : .primary)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isActive ? Color.accentColor.opacity(0.32) : Color.primary.opacity(0.07),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct TogglePill: View {
    let title: String
    let symbol: String
    let isActive: Bool
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .foregroundStyle(isActive ? Color.accentColor : .secondary)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isActive ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
            )
            .opacity(isEnabled ? 1 : 0.42)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }
}

private struct FooterIconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11.5, weight: .medium))
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
        }
        .buttonStyle(.plain)
    }
}
