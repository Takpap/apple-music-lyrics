import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let karaokeTitleView = KaraokeStatusTitleView()
    private let state: AppUIState

    init(state: AppUIState) {
        self.state = state
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configurePopover()
        configureStatusItem()
    }

    /// Lightweight update for playback time without rebuilding the popover.
    func updatePlaybackProgress(track: TrackInfo) {
        state.updateTrackProgress(track)
    }

    /// Repaints the status bar title without rebuilding the popover.
    func updateKaraokeProgress(track: TrackInfo, lyrics: LyricsDocument) {
        updatePlaybackProgress(track: track)
        guard let index = lyrics.lineIndex(at: track.position),
              index < lyrics.lines.count else { return }
        let nextLine = lyrics.lines.indices.contains(index + 1) ? lyrics.lines[index + 1] : nil
        setKaraokeTitle(
            line: lyrics.lines[index],
            nextLine: nextLine,
            track: track,
            hasWordTiming: lyrics.hasKaraoke
        )
    }

    func reloadColors() {
        karaokeTitleView.reloadColors()
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        let rootView = MenuBarPopoverView(state: state) { [weak self] in
            self?.popover.performClose(nil)
        }
        popover.contentViewController = NSHostingController(rootView: rootView)
    }

    private func configureStatusItem() {
        if let button = statusItem.button {
            button.title = "♪"
            button.toolTip = "Apple Music Lyrics"
            button.font = NSFont.menuBarFont(ofSize: 13)
            button.imagePosition = .imageLeading
            button.wantsLayer = true
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            karaokeTitleView.frame = button.bounds
            karaokeTitleView.autoresizingMask = [.width, .height]
            karaokeTitleView.isHidden = true
            button.addSubview(karaokeTitleView)
        }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if let window = popover.contentViewController?.view.window {
                window.makeKey()
                window.makeFirstResponder(nil)
            }
        }
    }

    // MARK: - Public updates

    func apply(status: AppStatus) {
        switch status {
        case .idle:
            setTitle("♪")

        case .musicNotRunning:
            setTitle("♪ Music")

        case .stopped:
            setTitle(L("♪ 已停止", "♪ Stopped"))

        case .loadingLyrics(let track):
            setTitle(truncate("… \(track.title)"))

        case .showing(let track, let lyrics, let currentLine):
            if lyrics.isSynced, lyrics.lineIndex(at: track.position) != nil {
                updateKaraokeProgress(track: track, lyrics: lyrics)
            } else {
                let prefix = track.state == .paused ? "⏸ " : ""
                let display = currentLine.isEmpty ? track.displayName : currentLine
                setTitle(truncate(prefix + display))
            }

        case .noLyrics(let track):
            let prefix = track.state == .paused ? "⏸ " : "♪ "
            setTitle(truncate(prefix + track.displayName))

        case .error:
            setTitle(L("♪ 错误", "♪ Error"))
        }
    }

    // MARK: - Helpers

    private func setTitle(_ title: String) {
        karaokeTitleView.deactivate()
        karaokeTitleView.isHidden = true
        statusItem.length = NSStatusItem.variableLength
        statusItem.button?.title = title
    }

    private func setKaraokeTitle(line: LyricLine, nextLine: LyricLine?, track: TrackInfo, hasWordTiming: Bool) {
        guard let button = statusItem.button else { return }

        let displayText = karaokeTitleView.update(
            line: line,
            nextLine: nextLine,
            track: track,
            limit: 120,
            hasWordTiming: hasWordTiming
        )
        let screen = button.window?.screen ?? NSScreen.main
        let screenWidth = screen?.frame.width ?? 1440
        let maximumWidth: CGFloat
        if let rightArea = screen?.auxiliaryTopRightArea, rightArea.width > 0 {
            maximumWidth = min(200, max(160, rightArea.width * 0.25))
        } else if screenWidth <= 1800 {
            maximumWidth = 180
        } else {
            maximumWidth = 200
        }
        statusItem.length = maximumWidth
        if button.attributedTitle.string != displayText {
            button.attributedTitle = NSAttributedString(
                string: displayText,
                attributes: [
                    .font: NSFont.menuBarFont(ofSize: 13),
                    .foregroundColor: NSColor.clear
                ]
            )
        }
        karaokeTitleView.isHidden = false
        karaokeTitleView.needsDisplay = true
    }

    private func truncate(_ text: String, limit: Int = 48) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        let end = trimmed.index(trimmed.startIndex, offsetBy: limit - 1)
        return String(trimmed[..<end]) + "…"
    }
}
