import AppKit
import QuartzCore

final class KaraokeStatusTitleView: NSView {
    private struct TimedGlyph {
        let start: TimeInterval
        let end: TimeInterval
        let offset: CGFloat
        let width: CGFloat
    }

    private struct Segment {
        let range: NSRange
        let start: TimeInterval
        let end: TimeInterval
        let offset: CGFloat
        let width: CGFloat
        let glyphs: [TimedGlyph]
    }

    private struct PreviousLine {
        let text: String
        let segments: [Segment]
        let prefixLength: Int
        let prefixWidth: CGFloat
        let originX: CGFloat
        let startedAt: CFTimeInterval
    }

    private static let lineTransitionDuration: CFTimeInterval = 0.33
    private let font = NSFont.menuBarFont(ofSize: 13)
    private var displayText = ""
    private var segments: [Segment] = []
    private var prefixLength = 0
    private var basePosition: TimeInterval = 0
    private var sampledAt: CFTimeInterval = 0
    private var isPlaying = false
    private var displayTimer: Timer?
    private var currentLineID: String?
    private var renderedOriginX: CGFloat?
    private var lastDrawTime: CFTimeInterval = 0
    private var prefixWidth: CGFloat = 0
    private var previousLine: PreviousLine?
    private var activeColor = AppPreferences.menuBarLyricsActiveColor
    private var inactiveColor = AppPreferences.menuBarLyricsInactiveColor
    private var hasWordTiming = true

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    deinit {
        displayTimer?.invalidate()
    }

    func update(line: LyricLine, track: TrackInfo, limit: Int, hasWordTiming: Bool = true) -> String {
        self.hasWordTiming = hasWordTiming
        let now = CACurrentMediaTime()
        let estimated = interpolatedPosition(at: now)
        if currentLineID != line.id {
            if currentLineID != nil,
               !displayText.isEmpty,
               !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let textWidth = measuredWidth(of: displayText)
                previousLine = PreviousLine(
                    text: displayText,
                    segments: segments,
                    prefixLength: prefixLength,
                    prefixWidth: prefixWidth,
                    originX: renderedOriginX ?? horizontalOrigin(
                        textWidth: textWidth,
                        position: estimated,
                        segments: segments,
                        prefixWidth: prefixWidth
                    ),
                    startedAt: now
                )
            } else {
                previousLine = nil
            }
            currentLineID = line.id
            renderedOriginX = nil
            lastDrawTime = now
        }
        let error = track.position - estimated
        if isPlaying, abs(error) < 0.75 {
            basePosition = estimated + error * 0.06
        } else {
            basePosition = track.position
        }
        sampledAt = now
        isPlaying = track.state == .playing

        rebuildDisplay(line: line, paused: track.state == .paused, limit: limit)
        if isPlaying || previousLine != nil {
            activateTimer()
        } else {
            stopTimer()
        }
        needsDisplay = true
        return displayText
    }

    func deactivate() {
        stopTimer()
        displayText = ""
        segments = []
        currentLineID = nil
        renderedOriginX = nil
        previousLine = nil
    }

    func reloadColors() {
        activeColor = AppPreferences.menuBarLyricsActiveColor
        inactiveColor = AppPreferences.menuBarLyricsInactiveColor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !displayText.isEmpty else { return }

        let textSize = NSSize(
            width: measuredWidth(of: displayText),
            height: measuredHeight(of: displayText)
        )
        let now = CACurrentMediaTime()
        let position = interpolatedPosition(at: now)
        let targetOriginX = horizontalOrigin(
            textWidth: textSize.width,
            position: position,
            segments: segments,
            prefixWidth: prefixWidth
        )
        let origin = NSPoint(
            x: smoothedOrigin(target: targetOriginX, at: now),
            y: floor((bounds.height - textSize.height) / 2)
        )

        if let previousLine {
            let elapsed = now - previousLine.startedAt
            let linearProgress = min(1, max(0, elapsed / Self.lineTransitionDuration))
            let progress = linearProgress * linearProgress * (3 - 2 * linearProgress)
            drawLine(
                text: previousLine.text,
                segments: previousLine.segments,
                prefixLength: previousLine.prefixLength,
                prefixWidth: previousLine.prefixWidth,
                position: position,
                origin: NSPoint(
                    x: previousLine.originX,
                    y: floor((bounds.height - measuredHeight(of: previousLine.text)) / 2)
                ),
                alpha: 1 - progress
            )
            drawLine(
                text: displayText,
                segments: segments,
                prefixLength: prefixLength,
                prefixWidth: prefixWidth,
                position: position,
                origin: origin,
                alpha: progress
            )
            if linearProgress >= 1 {
                self.previousLine = nil
                if !isPlaying {
                    stopTimer()
                }
            }
        } else {
            drawLine(
                text: displayText,
                segments: segments,
                prefixLength: prefixLength,
                prefixWidth: prefixWidth,
                position: position,
                origin: origin,
                alpha: 1
            )
        }
    }

    private func drawLine(
        text: String,
        segments: [Segment],
        prefixLength: Int,
        prefixWidth: CGFloat,
        position: TimeInterval,
        origin: NSPoint,
        alpha: CGFloat
    ) {
        guard alpha > 0 else { return }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byClipping
        let upcoming = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: inactiveColor,
                .paragraphStyle: paragraph
            ]
        )
        let sung = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: activeColor,
                .paragraphStyle: paragraph
            ]
        )

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        let shouldSweep = hasWordTiming || AppPreferences.floatingLyricsSimulateWordTiming
        if !shouldSweep {
            sung.draw(at: origin)
            NSGraphicsContext.restoreGraphicsState()
            return
        }
        let timedGlyphs = segments.flatMap(\.glyphs)
        guard !timedGlyphs.isEmpty else {
            upcoming.draw(at: origin)
            NSGraphicsContext.restoreGraphicsState()
            return
        }

        if prefixLength > 0 {
            draw(attributed: upcoming, offset: 0, width: prefixWidth, fraction: 1, at: origin)
            draw(attributed: sung, offset: 0, width: prefixWidth, fraction: 1, at: origin)
        }
        for segment in segments {
            if segment.glyphs.isEmpty {
                let duration = max(0.01, segment.end - segment.start)
                let fraction = min(1, max(0, (position - segment.start) / duration))
                draw(
                    attributed: upcoming,
                    offset: segment.offset,
                    width: segment.width,
                    fraction: 1,
                    at: origin
                )
                guard fraction > 0 else { continue }
                draw(
                    attributed: sung,
                    offset: segment.offset,
                    width: segment.width,
                    fraction: fraction,
                    at: origin
                )
                continue
            }

            for glyph in segment.glyphs {
                let duration = max(0.01, glyph.end - glyph.start)
                let fraction = min(1, max(0, (position - glyph.start) / duration))
                draw(
                    attributed: upcoming,
                    offset: glyph.offset,
                    width: glyph.width,
                    fraction: 1,
                    at: origin
                )
                guard fraction > 0 else { continue }
                draw(
                    attributed: sung,
                    offset: glyph.offset,
                    width: glyph.width,
                    fraction: fraction,
                    at: origin
                )
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private func draw(
        attributed: NSAttributedString,
        offset: CGFloat,
        width: CGFloat,
        fraction: Double,
        at origin: NSPoint
    ) {
        guard width > 0 else { return }

        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(
            rect: NSRect(
                x: origin.x + offset,
                y: origin.y,
                width: width * fraction,
                height: bounds.height
            )
        ).addClip()
        attributed.draw(at: origin)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func horizontalOrigin(
        textWidth: CGFloat,
        position: TimeInterval,
        segments: [Segment],
        prefixWidth: CGFloat
    ) -> CGFloat {
        let padding: CGFloat = 7
        guard textWidth > bounds.width - padding * 2 else {
            return floor((bounds.width - textWidth) / 2)
        }

        var cursor = prefixWidth
        for segment in segments {
            if position < segment.start {
                cursor = segment.offset
                break
            }
            if position < segment.end {
                let fraction = (position - segment.start) / max(0.01, segment.end - segment.start)
                cursor = segment.offset + segment.width * fraction
                break
            }
            cursor = segment.offset + segment.width
        }

        let desired = bounds.width * 0.56 - cursor
        let minimum = bounds.width - padding - textWidth
        return floor(min(padding, max(minimum, desired)))
    }

    private func measuredWidth(of text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private func measuredHeight(of text: String) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).height
    }

    private func smoothedOrigin(target: CGFloat, at now: CFTimeInterval) -> CGFloat {
        guard let renderedOriginX else {
            self.renderedOriginX = target
            lastDrawTime = now
            return target
        }
        let elapsed = min(0.05, max(1.0 / 240.0, now - lastDrawTime))
        let blend = 1 - exp(-elapsed / 0.09)
        let next = renderedOriginX + (target - renderedOriginX) * blend
        self.renderedOriginX = next
        lastDrawTime = now
        return next
    }

    private func rebuildDisplay(line: LyricLine, paused: Bool, limit: Int) {
        let prefix = paused ? "⏸ " : ""
        let result = NSMutableString(string: prefix)
        var rebuilt: [Segment] = []
        var remaining = max(1, limit - prefix.count)
        var truncated = false

        for word in line.words {
            guard remaining > 0 else {
                truncated = true
                break
            }
            let characters = Array(word.text)
            let take = min(remaining, characters.count)
            let text = String(characters.prefix(take))
            let location = result.length
            result.append(text)
            let consumedFraction = characters.isEmpty ? 1 : Double(take) / Double(characters.count)
            rebuilt.append(
                Segment(
                    range: NSRange(location: location, length: (text as NSString).length),
                    start: word.start,
                    end: word.start + (word.end - word.start) * consumedFraction,
                    offset: 0,
                    width: 0,
                    glyphs: []
                )
            )
            remaining -= take
            if take < characters.count {
                truncated = true
                break
            }
        }

        if line.words.isEmpty {
            let characters = Array(line.text)
            let take = min(remaining, characters.count)
            result.append(String(characters.prefix(take)))
            truncated = take < characters.count
        }
        if truncated, result.length > 0 {
            let lastRange = result.rangeOfComposedCharacterSequence(at: result.length - 1)
            result.replaceCharacters(in: lastRange, with: "…")
            rebuilt = rebuilt.compactMap { segment in
                guard NSMaxRange(segment.range) <= result.length else { return nil }
                return segment
            }
        }

        displayText = result as String
        let metrics = NSAttributedString(
            string: displayText,
            attributes: [.font: font]
        )
        segments = rebuilt.map { segment in
            let prefixRange = NSRange(location: 0, length: segment.range.location)
            let offset = metrics.attributedSubstring(from: prefixRange).size().width
            let width = metrics.attributedSubstring(from: segment.range).size().width
            return Segment(
                range: segment.range,
                start: segment.start,
                end: segment.end,
                offset: offset,
                width: width,
                glyphs: timedGlyphs(
                    in: segment.range,
                    metrics: metrics,
                    start: segment.start,
                    end: segment.end,
                    totalWidth: width
                )
            )
        }
        prefixLength = (prefix as NSString).length
        prefixWidth = prefixLength > 0
            ? metrics.attributedSubstring(
                from: NSRange(location: 0, length: prefixLength)
            ).size().width
            : 0
    }

    private func timedGlyphs(
        in range: NSRange,
        metrics: NSAttributedString,
        start: TimeInterval,
        end: TimeInterval,
        totalWidth: CGFloat
    ) -> [TimedGlyph] {
        guard totalWidth > 0,
              let stringRange = Range(range, in: displayText) else { return [] }

        var ranges: [NSRange] = []
        displayText.enumerateSubstrings(
            in: stringRange,
            options: .byComposedCharacterSequences
        ) { _, substringRange, _, _ in
            ranges.append(NSRange(substringRange, in: self.displayText))
        }

        let duration = max(0.01, end - start)
        var consumedWidth: CGFloat = 0
        return ranges.compactMap { glyphRange in
            let width = metrics.attributedSubstring(from: glyphRange).size().width
            guard width > 0 else { return nil }
            let prefixRange = NSRange(location: 0, length: glyphRange.location)
            let offset = metrics.attributedSubstring(from: prefixRange).size().width
            let glyphStart = start + duration * TimeInterval(consumedWidth / totalWidth)
            consumedWidth += width
            let glyphEnd = start + duration * TimeInterval(consumedWidth / totalWidth)
            return TimedGlyph(
                start: glyphStart,
                end: glyphEnd,
                offset: offset,
                width: width
            )
        }
    }

    private func activateTimer() {
        guard displayTimer == nil, isPlaying || previousLine != nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.needsDisplay = true
        }
        displayTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func stopTimer() {
        displayTimer?.invalidate()
        displayTimer = nil
    }

    private func interpolatedPosition(at now: CFTimeInterval) -> TimeInterval {
        basePosition + (isPlaying ? max(0, now - sampledAt) : 0)
    }
}
