import AppKit
import CoreMedia
import SetbeamCore

@MainActor final class DirectScreenPlayback {
    let feed: DirectScreenPreview
    let fallbackURL: String
    var updates: Task<Void, Never>?
    var epoch: UInt64?
    var lastSequence: UInt64?
    var lastSubmission: ContinuousClock.Instant?
    var nextRelayAttempt: ContinuousClock.Instant?
    var usingRelay = false
    var stats = PreviewPlaybackStats(hasAudio: false)

    init(feed: DirectScreenPreview, fallbackURL: String) {
        self.feed = feed
        self.fallbackURL = fallbackURL
    }

    func hasFreshSubmission(at now: ContinuousClock.Instant = .now) -> Bool {
        guard let lastSubmission else { return false }
        return now - lastSubmission < .seconds(PreviewPlaybackTiming.freshnessInterval(sourceFPS: stats.sourceFPS))
    }
}

extension NativePreview {
    func start(screenPreview feed: DirectScreenPreview, fallbackURL: String) {
        stop(retireInBackground: true)
        let screen = DirectScreenPlayback(feed: feed, fallbackURL: fallbackURL)
        directScreen = screen
        let updates = feed.updates()
        screen.updates = Task { [weak self, weak screen] in
            for await _ in updates {
                guard !Task.isCancelled, let self, let screen, self.directScreen === screen else { return }
                self.receiveScreenPicture(screen.feed.snapshot, for: screen)
            }
        }
        receiveScreenPicture(feed.snapshot, for: screen)
        startWatchdog()
    }

    func hasFreshScreenPicture(for generation: UUID) -> Bool {
        guard let screen = directScreen else { return false }
        let snapshot = screen.feed.snapshot
        guard snapshot.generation == generation, snapshot.epoch == screen.epoch else { return false }
        if screen.usingRelay { return decoderGeneration.flatMap(freshPicture(for:)) != nil }
        return picture != nil && screen.hasFreshSubmission()
    }

    private func receiveScreenPicture(_ snapshot: DirectScreenPreview.Snapshot, for screen: DirectScreenPlayback) {
        if screen.epoch != snapshot.epoch {
            screen.epoch = snapshot.epoch
            screen.lastSequence = nil
            screen.lastSubmission = nil
            screen.nextRelayAttempt = nil
            screen.stats = PreviewPlaybackStats(hasAudio: false)
            if screen.usingRelay { stopRelay(retireInBackground: true); screen.usingRelay = false }
            if picture != nil {
                setPicture(nil)
                onPlaybackState?(false, nil)
            }
        }
        guard !screen.usingRelay, let frame = snapshot.frame, frame.sequence != screen.lastSequence else { return }
        screen.lastSequence = frame.sequence
        let fps = Double(frame.frameRate)
        guard ContinuousClock.now - frame.submittedAt < .seconds(PreviewPlaybackTiming.freshnessInterval(sourceFPS: fps)) else { return }
        let width = CVPixelBufferGetWidth(frame.pixelBuffer), height = CVPixelBufferGetHeight(frame.pixelBuffer)
        let pts = frame.capturePTS.isNumeric ? frame.capturePTS : .zero
        let next = PreviewPicture(pixelBuffer: frame.pixelBuffer, size: NSSize(width: width, height: height),
                                  pts: pts, duration: frame.duration)
        guard next.displaySample != nil else { return }
        // A clear can race the wrapper creation. Never re-offer a retired picture.
        guard screen.feed.snapshot.epoch == snapshot.epoch else { return }
        screen.lastSubmission = frame.submittedAt
        screen.stats.publishedFrames += 1
        screen.stats.width = width; screen.stats.height = height
        screen.stats.sourceFPS = fps
        screen.stats.presentedPTS = pts.seconds
        let firstPicture = picture == nil
        setPicture(next)
        if firstPicture { onPlaybackState?(true, nil) }
    }

    /// Private publisher readiness permits a reader fallback. Direct pictures
    /// cannot start a decoder retry, a capture retry, or a publisher restart.
    func observeDirectScreenHealth() -> Bool {
        guard let screen = directScreen else { return false }
        let snapshot = screen.feed.snapshot
        receiveScreenPicture(snapshot, for: screen)
        guard !screen.usingRelay else { return false }
        let now = ContinuousClock.now
        let playing = picture != nil && screen.hasFreshSubmission(at: now)
        if !playing, picture != nil { setPicture(nil) }
        onPlaybackState?(playing, nil)
        writeTelemetry(stats: screen.stats, playing: playing)
        if !playing, let generation = snapshot.generation, generation == readyScreenPreviewGeneration,
           now - (screen.lastSubmission ?? snapshot.changedAt) > .seconds(8),
           screen.nextRelayAttempt.map({ now >= $0 }) ?? true {
            screen.nextRelayAttempt = now + .seconds(3)
            do {
                try startRelay(url: screen.fallbackURL)
                screen.usingRelay = true
                SessionLog.shared.record("screen.preview.relay-fallback")
            } catch {
                SessionLog.shared.record("screen.preview.relay-fallback.failed", ["error": error.localizedDescription])
            }
        }
        return true
    }
}
