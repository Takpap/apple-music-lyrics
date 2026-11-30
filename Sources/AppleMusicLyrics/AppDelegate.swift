import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let uiState = AppUIState()
    private lazy var menuBar = MenuBarController(state: uiState)
    private lazy var floating = FloatingLyricsController(state: uiState)
    private lazy var settingsWindow = SettingsWindowController(state: uiState)
    private let playbackMonitor = PlaybackMonitor()
    private let lyricsService = LyricsService()
    private let playbackController = MusicPlaybackController()
    private let globalHotKeys = GlobalHotKeyController()
    private let updateService = UpdateService()
    private let logger = DiagnosticLogger.shared

    private var currentTrackKey: String?
    private var latestTrack: TrackInfo?
    private var currentLyrics: LyricsDocument = .empty
    private var isLoadingLyrics = false
    private var showsLoadingState = false
    private var lastLyricsAttempt = Date.distantPast
    private var trackChangedAt = Date.distantPast
    private var forceRefresh = false
    private var lastDisplayedLine: String?
    private var lastTrackKeyForUI: String?
    private var lastLoggedPlaybackState: String?
    private var updateTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.startSession()
        playbackMonitor.onUpdate = { [weak self] result in
            self?.handlePlaybackUpdate(result)
        }

        uiState.onRefreshLyrics = { [weak self] in
            self?.forceRefreshLyrics()
        }
        uiState.onCheckForUpdates = { [weak self] in
            self?.checkForUpdates(manual: true)
        }
        uiState.onFloatingStyleChanged = { [weak self] in
            self?.floating.reloadLyricsStyle()
        }
        uiState.onFloatingAppearanceChanged = { [weak self] in
            self?.floating.applyAppearancePreferences()
        }
        uiState.onFloatingSpaceChanged = { [weak self] in
            self?.floating.applySpacePreferences()
        }
        uiState.onFloatingSupplementaryChanged = { [weak self] in
            self?.floating.applySupplementaryPreferences()
        }
        uiState.onSelectFloatingMode = { [weak self] mode in
            self?.floating.applyMode(mode, animated: true)
        }
        uiState.onMenuBarColorsChanged = { [weak self] in
            self?.menuBar.reloadColors()
        }
        uiState.onToggleFloating = { [weak self] in
            self?.floating.toggle()
        }
        uiState.onToggleFloatingLock = { [weak self] in
            self?.floating.toggleLocked()
        }
        uiState.onToggleFloatingClickThrough = { [weak self] in
            self?.floating.toggleClickThrough()
        }
        uiState.onSeek = { [weak self] position in
            self?.playbackController.seek(to: position) {
                self?.playbackMonitor.sampleNow()
            }
        }
        uiState.onPreviousTrack = { [weak self] in
            self?.playbackController.previousTrack {
                self?.playbackMonitor.sampleNow()
            }
        }
        uiState.onTogglePlayPause = { [weak self] in
            self?.playbackController.togglePlayPause {
                self?.playbackMonitor.sampleNow()
            }
        }
        uiState.onNextTrack = { [weak self] in
            self?.playbackController.nextTrack {
                self?.playbackMonitor.sampleNow()
            }
        }
        uiState.onOpenMusic = { [weak self] in
            self?.openMusic()
        }
        uiState.onOpenSettings = { [weak self] in
            self?.settingsWindow.show()
        }
        uiState.onOpenAutomationSettings = {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                NSWorkspace.shared.open(url)
            }
        }
        uiState.onExportLyrics = { [weak self] format in
            self?.exportLyrics(format: format)
        }
        uiState.onCopyLyrics = { [weak self] in
            self?.copyLyrics()
        }
        uiState.onQuit = {
            NSApp.terminate(nil)
        }

        floating.onSeek = { [weak self] position in
            self?.playbackController.seek(to: position) {
                self?.playbackMonitor.sampleNow()
            }
        }
        globalHotKeys.onToggleFloating = { [weak self] in
            self?.floating.toggle()
        }
        globalHotKeys.onToggleLock = { [weak self] in
            self?.floating.toggleLocked()
        }

        floating.onVisibilityChanged = { [weak self] visible in
            AppPreferences.floatingLyricsVisible = visible
            self?.uiState.floatingVisible = visible
        }
        floating.onInteractionChanged = { [weak self] locked, clickThrough in
            self?.uiState.floatingLocked = locked
            self?.uiState.floatingClickThrough = clickThrough
        }

        let showFloating = AppPreferences.floatingLyricsVisible
        floating.setVisible(showFloating)
        uiState.floatingVisible = showFloating
        uiState.floatingLocked = AppPreferences.floatingLyricsLocked
        uiState.floatingClickThrough = AppPreferences.floatingLyricsClickThrough

        apply(.idle)
        playbackMonitor.start()
        checkForUpdates(manual: false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.info("Application terminating")
        updateTask?.cancel()
        playbackMonitor.stop()
    }

    // MARK: - Updates

    private func checkForUpdates(manual: Bool) {
        if !manual,
           let lastCheck = AppPreferences.lastUpdateCheck,
           Date().timeIntervalSince(lastCheck) < 24 * 60 * 60 {
            return
        }
        guard updateTask == nil else { return }

        if manual { uiState.isCheckingForUpdates = true }
        updateTask = Task { [weak self, updateService] in
            do {
                let update = try await updateService.checkForUpdate()
                guard !Task.isCancelled else { return }
                guard let self else { return }
                AppPreferences.lastUpdateCheck = Date()
                self.updateTask = nil
                self.uiState.isCheckingForUpdates = false
                if let update {
                    let version = update.version.description
                    if manual || AppPreferences.lastNotifiedUpdateVersion != version {
                        AppPreferences.lastNotifiedUpdateVersion = version
                        self.present(update: update)
                    }
                } else if manual {
                    self.presentMessage(
                        title: L("已是最新版本", "Up to Date"),
                        message: L("当前安装的 Apple Music Lyrics 已是最新版本。", "You are running the latest version of Apple Music Lyrics.")
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                guard let self else { return }
                self.updateTask = nil
                self.uiState.isCheckingForUpdates = false
                self.logger.warning("Update check failed: \(error.localizedDescription)")
                if manual {
                    self.presentMessage(
                        title: L("无法检查更新", "Unable to Check for Updates"),
                        message: error.localizedDescription
                    )
                }
            }
        }
    }

    private func present(update: AppUpdate) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L("发现新版本 \(update.version)", "New Version \(update.version) Available")
        alert.informativeText = L(
            "可以从 GitHub 下载新版安装镜像，下载完成后会验证 SHA-256 校验值。",
            "You can download the latest disk image from GitHub. SHA-256 integrity will be verified after download."
        )
        alert.addButton(withTitle: L("下载更新", "Download Update"))
        alert.addButton(withTitle: L("查看发布页", "View Release"))
        alert.addButton(withTitle: L("稍后", "Later"))

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            download(update)
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(update.releasePageURL)
        default:
            break
        }
    }

    private func download(_ update: AppUpdate) {
        uiState.isCheckingForUpdates = true
        updateTask = Task { [weak self, updateService] in
            do {
                let fileURL = try await updateService.download(update)
                guard !Task.isCancelled else { return }
                guard let self else { return }
                self.updateTask = nil
                self.uiState.isCheckingForUpdates = false
                NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                self.presentMessage(
                    title: L("更新已下载", "Update Downloaded"),
                    message: L("安装镜像已通过完整性校验并保存到“下载”文件夹。", "The disk image passed integrity verification and was saved to Downloads.")
                )
            } catch {
                guard !Task.isCancelled else { return }
                guard let self else { return }
                self.updateTask = nil
                self.uiState.isCheckingForUpdates = false
                self.logger.warning("Update download failed: \(error.localizedDescription)")
                self.presentMessage(title: L("下载更新失败", "Download Failed"), message: error.localizedDescription)
            }
        }
    }

    private func presentMessage(title: String, message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L("好", "OK"))
        alert.runModal()
    }

    private func openMusic() {
        guard let applicationURL = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: "com.apple.Music"
        ) else {
            logger.warning("Unable to locate Music.app")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(
            at: applicationURL,
            configuration: configuration
        ) { [logger] _, error in
            if let error {
                logger.warning("Unable to open Music.app: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Playback updates

    private func handlePlaybackUpdate(_ result: PlaybackMonitor.Update) {
        switch result {
        case .failure(let error):
            let message = error.localizedDescription
            let isNewError = lastLoggedPlaybackState != "error"
            logPlaybackState("error")
            if isNewError {
                logger.error("Music AppleScript request failed: \(message)")
            }
            if message.localizedCaseInsensitiveContains("not allowed")
                || message.localizedCaseInsensitiveContains("(-1743)")
                || message.localizedCaseInsensitiveContains("authorization") {
                apply(.error("Grant Automation access for Music in System Settings → Privacy & Security → Automation"))
            } else {
                apply(.error(message))
            }

        case .track(let track):
            logPlaybackState("track available")
            latestTrack = track
            handle(track: track)

        case .stopped:
            logPlaybackState("playback stopped")
            latestTrack = nil
            currentTrackKey = nil
            currentLyrics = .empty
            apply(.stopped)

        case .musicNotRunning:
            logPlaybackState("Music.app not running")
            latestTrack = nil
            currentTrackKey = nil
            currentLyrics = .empty
            apply(.musicNotRunning)
        }
    }

    private func handle(track: TrackInfo) {
        let key = track.identityKey
        let trackChanged = currentTrackKey != key

        if trackChanged || forceRefresh {
            logger.info(
                "Lyrics lookup triggered; reason=\(trackChanged ? "track changed" : "manual refresh"); "
                    + "track=\(track.displayName); duration=\(Int(track.duration.rounded()))"
            )
            currentTrackKey = key
            currentLyrics = .empty
            forceRefresh = false
            trackChangedAt = Date()
            loadLyrics(for: track, showLoading: true)
            apply(.loadingLyrics(track))
            return
        }

        let inGracePeriod = Date().timeIntervalSince(trackChangedAt) < 3.5

        if isLoadingLyrics {
            apply((showsLoadingState || inGracePeriod) ? .loadingLyrics(track) : .noLyrics(track))
            return
        }

        if currentLyrics.isSynced, let line = currentLyrics.line(at: track.position) {
            let text = line.text.isEmpty ? track.displayName : line.text
            apply(.showing(track: track, lyrics: currentLyrics, currentLine: text))
        } else if currentLyrics.isSynced {
            apply(.showing(track: track, lyrics: currentLyrics, currentLine: track.displayName))
        } else if let plain = currentLyrics.plainText, !plain.isEmpty {
            apply(.showing(track: track, lyrics: currentLyrics, currentLine: track.displayName))
        } else {
            // Music may write the lyrics response shortly after the track-change
            // notification. Rescan quietly until the local cache catches up.
            let retryInterval: TimeInterval = inGracePeriod ? 1.0 : 2.0
            if Date().timeIntervalSince(lastLyricsAttempt) >= retryInterval {
                loadLyrics(for: track, showLoading: inGracePeriod)
            }
            apply(inGracePeriod ? .loadingLyrics(track) : .noLyrics(track))
        }
    }

    private func loadLyrics(for track: TrackInfo, showLoading: Bool) {
        isLoadingLyrics = true
        showsLoadingState = showLoading
        lastLyricsAttempt = Date()
        let key = track.identityKey

        Task { [lyricsService] in
            let document = await lyricsService.lyrics(for: track)
            await MainActor.run {
                guard self.currentTrackKey == key else { return }
                self.currentLyrics = document
                self.isLoadingLyrics = false
                self.showsLoadingState = false
                if let latestTrack = self.latestTrack,
                   latestTrack.identityKey == key {
                    self.handle(track: latestTrack)
                }
            }
        }
    }

    private func forceRefreshLyrics() {
        logger.info("Manual lyrics refresh requested")
        currentTrackKey = nil
        lastDisplayedLine = nil
        lastTrackKeyForUI = nil
        forceRefresh = true
        playbackMonitor.sampleNow()
    }

    private func logPlaybackState(_ state: String) {
        guard lastLoggedPlaybackState != state else { return }
        lastLoggedPlaybackState = state
        logger.info("Playback state: \(state)")
    }

    private func apply(_ status: AppStatus) {
        // Skip full menu rebuild when the visible lyric line is unchanged.
        if case .showing(let track, let lyrics, let currentLine) = status {
            if lastTrackKeyForUI == track.identityKey, lastDisplayedLine == currentLine {
                menuBar.updateKaraokeProgress(track: track, lyrics: lyrics)
                floating.updateHighlight(for: track, lyrics: lyrics)
                return
            }
            lastTrackKeyForUI = track.identityKey
            lastDisplayedLine = currentLine
        } else {
            lastDisplayedLine = nil
            lastTrackKeyForUI = nil
        }

        uiState.apply(status: status)
        menuBar.apply(status: status)
        floating.apply(status: status)
    }

    // MARK: - Lyrics export

    private func exportLyrics(format: LyricsExportFormat) {
        guard format.isAvailable(for: currentLyrics) else { return }
        let track = latestTrack
        let text = LyricsExporter.export(
            currentLyrics,
            track: track,
            format: format,
            options: AppPreferences.lyricsExportOptions
        )

        let panel = NSSavePanel()
        panel.title = L("导出歌词", "Export Lyrics")
        panel.nameFieldStringValue = LyricsExporter.suggestedFilename(track: track, format: format)
        panel.allowedContentTypes = [format.contentType]
        panel.isExtensionHidden = false
        panel.canCreateDirectories = true
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try text.write(to: url, atomically: true, encoding: .utf8)
                DiagnosticLogger.shared.info("Lyrics exported as \(format.fileExtension): \(url.path)")
            } catch {
                DiagnosticLogger.shared.warning("Lyrics export failed: \(error.localizedDescription)")
                let alert = NSAlert(error: error)
                alert.messageText = L("导出歌词失败", "Failed to Export Lyrics")
                alert.runModal()
            }
        }
    }

    private func copyLyrics() {
        guard LyricsExportFormat.plainText.isAvailable(for: currentLyrics) else { return }
        let text = LyricsExporter.export(
            currentLyrics,
            track: latestTrack,
            format: .plainText,
            options: AppPreferences.lyricsExportOptions
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        DiagnosticLogger.shared.info("Lyrics copied to pasteboard")
    }
}
