import AppKit
import CoreText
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

    private struct PreparedLine {
        let source: LyricLine
        let paused: Bool
        let limit: Int
        let text: String
        let size: NSSize
        let layout: CTLine
        let segments: [Segment]
        let prefixWidth: CGFloat

        func matches(_ line: LyricLine, paused: Bool, limit: Int) -> Bool {
            source == line && self.paused == paused && self.limit == limit
        }
    }

    private struct PreviousLine {
        let prepared: PreparedLine
        let originX: CGFloat
        let startedAt: CFTimeInterval
    }

    private static let lineTransitionDuration: CFTimeInterval = 0.33
    private let font = NSFont.menuBarFont(ofSize: 13)
    private var currentLine: PreparedLine?
    private var nextPreparedLine: PreparedLine?
    private var basePosition: TimeInterval = 0
    private var sampledAt: CFTimeInterval = 0
    private var isPlaying = false
    private var displayTimer: Timer?
    private var currentLineID: String?
    private var renderedOriginX: CGFloat?
    private var lastDrawTime: CFTimeInterval = 0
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

    func update(
        line: LyricLine,
        nextLine: LyricLine?,
        track: TrackInfo,
        limit: Int,
        hasWordTiming: Bool = true
    ) -> String {
        self.hasWordTiming = hasWordTiming
        let now = CACurrentMediaTime()
        let estimated = interpolatedPosition(at: now)
        if currentLineID != line.id {
            if let currentLine, !currentLine.text.isEmpty,
               !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                previousLine = PreviousLine(
                    prepared: currentLine,
                    originX: renderedOriginX ?? horizontalOrigin(
                        textWidth: currentLine.size.width,
                        position: estimated,
                        segments: currentLine.segments,
                        prefixWidth: currentLine.prefixWidth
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

        let paused = track.state == .paused
        let layoutChanged = currentLine?.matches(line, paused: paused, limit: limit) != true
        if layoutChanged {
            if let nextPreparedLine, nextPreparedLine.matches(line, paused: paused, limit: limit) {
                currentLine = nextPreparedLine
            } else {
                currentLine = prepare(line: line, paused: paused, limit: limit)
            }
        }
        // Lay out the upcoming line off the hot path so the line change does not stall a frame.
        if let nextLine, isPlaying {
            if nextPreparedLine?.matches(nextLine, paused: false, limit: limit) != true {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isPlaying,
                          self.currentLine?.matches(line, paused: paused, limit: limit) == true,
                          self.nextPreparedLine?.matches(nextLine, paused: false, limit: limit) != true
                    else { return }
                    self.nextPreparedLine = self.prepare(line: nextLine, paused: false, limit: limit)
                }
            }
        } else {
            nextPreparedLine = nil
        }
        if isPlaying || previousLine != nil {
            activateTimer()
        } else {
            stopTimer()
        }
        if layoutChanged || displayTimer == nil {
            needsDisplay = true
        }
        return currentLine?.text ?? ""
    }

    func deactivate() {
        stopTimer()
        currentLine = nil
        nextPreparedLine = nil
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
        guard let currentLine, !currentLine.text.isEmpty else { return }

        let textSize = currentLine.size
        let now = CACurrentMediaTime()
        let position = interpolatedPosition(at: now)
        let targetOriginX = horizontalOrigin(
            textWidth: textSize.width,
            position: position,
            segments: currentLine.segments,
            prefixWidth: currentLine.prefixWidth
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
                line: previousLine.prepared,
                position: position,
                origin: NSPoint(
                    x: previousLine.originX,
                    y: floor((bounds.height - previousLine.prepared.size.height) / 2)
                ),
                alpha: 1 - progress
            )
            drawLine(
                line: currentLine,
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
                line: currentLine,
                position: position,
                origin: origin,
                alpha: 1
            )
        }
    }

    private func drawLine(
        line: PreparedLine,
        position: TimeInterval,
        origin: NSPoint,
        alpha: CGFloat
    ) {
        guard alpha > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setAlpha(alpha)
        let layout = line.layout
        let segments = line.segments
        let prefixWidth = line.prefixWidth

        // CoreText lays out in unflipped space; the view is flipped, so the baseline sits at the ascender.
        let baseline = NSPoint(x: origin.x, y: origin.y + font.ascender)
        let shouldSweep = hasWordTiming || AppPreferences.floatingLyricsSimulateWordTiming
        guard shouldSweep else {
            draw(layout, color: activeColor, at: baseline, in: context)
            return
        }
        guard segments.contains(where: { !$0.glyphs.isEmpty }) else {
            draw(layout, color: inactiveColor, at: baseline, in: context)
            return
        }

        let upcomingClip = CGMutablePath()
        let sungClip = CGMutablePath()

        func addHighlight(offset: CGFloat, width: CGFloat, fraction: Double) {
            guard width > 0 else { return }
            let rect = CGRect(
                x: origin.x + offset, y: origin.y,
                width: width, height: bounds.height
            )
            upcomingClip.addRect(rect)
            if fraction > 0 {
                sungClip.addRect(CGRect(
                    x: rect.minX, y: rect.minY,
                    width: width * fraction, height: rect.height
                ))
            }
        }

        addHighlight(offset: 0, width: prefixWidth, fraction: 1)
        for segment in segments {
            if segment.glyphs.isEmpty {
                let duration = max(0.01, segment.end - segment.start)
                let fraction = min(1, max(0, (position - segment.start) / duration))
                addHighlight(offset: segment.offset, width: segment.width, fraction: fraction)
                continue
            }

            for glyph in segment.glyphs {
                let duration = max(0.01, glyph.end - glyph.start)
                let fraction = min(1, max(0, (position - glyph.start) / duration))
                addHighlight(offset: glyph.offset, width: glyph.width, fraction: fraction)
            }
        }
        draw(layout, color: inactiveColor, at: baseline, in: context, clippedTo: upcomingClip)
        draw(layout, color: activeColor, at: baseline, in: context, clippedTo: sungClip)
    }

    private func draw(
        _ line: CTLine,
        color: NSColor,
        at baseline: NSPoint,
        in context: CGContext,
        clippedTo path: CGPath? = nil
    ) {
        if path?.isEmpty == true { return }
        context.saveGState()
        if let path {
            context.addPath(path)
            context.clip()
        }
        context.setFillColor(color.cgColor)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = baseline
        CTLineDraw(line, context)
        context.restoreGState()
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

    private func prepare(line: LyricLine, paused: Bool, limit: Int) -> PreparedLine {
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

        let displayText = result as String
        let metrics = NSAttributedString(
            string: displayText,
            attributes: [.font: font]
        )
        let segments = rebuilt.map { segment in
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
                    text: displayText,
                    metrics: metrics,
                    start: segment.start,
                    end: segment.end,
                    totalWidth: width
                )
            )
        }
        let prefixLength = (prefix as NSString).length
        let prefixWidth = prefixLength > 0
            ? metrics.attributedSubstring(
                from: NSRange(location: 0, length: prefixLength)
            ).size().width
            : 0
        // Foreground color comes from the context so each pass can pick its own color.
        let attributed = NSAttributedString(
            string: displayText,
            attributes: [
                .font: font,
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
            ]
        )
        return PreparedLine(
            source: line,
            paused: paused,
            limit: limit,
            text: displayText,
            size: metrics.size(),
            layout: CTLineCreateWithAttributedString(attributed),
            segments: segments,
            prefixWidth: prefixWidth
        )
    }

    private func timedGlyphs(
        in range: NSRange,
        text: String,
        metrics: NSAttributedString,
        start: TimeInterval,
        end: TimeInterval,
        totalWidth: CGFloat
    ) -> [TimedGlyph] {
        guard totalWidth > 0,
              let stringRange = Range(range, in: text) else { return [] }

        var ranges: [NSRange] = []
        text.enumerateSubstrings(
            in: stringRange,
            options: .byComposedCharacterSequences
        ) { _, substringRange, _, _ in
            ranges.append(NSRange(substringRange, in: text))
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
