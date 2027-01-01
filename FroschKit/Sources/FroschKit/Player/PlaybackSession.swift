import AVFoundation
import Foundation

@MainActor
public final class PlaybackSession: ObservableObject {
    @Published public private(set) var player = AVPlayer()
    @Published public private(set) var recovery = PlaybackRecoveryState()
    @Published public private(set) var currentTime: Double = 0
    @Published public private(set) var duration: Double = 0
    @Published public private(set) var rate: Float = 1

    public let policy: PlaybackRecoveryPolicy
    private var target: PlaybackTarget?
    private var resolver: PlaybackResolver?
    private var archive: PiArchiveClient?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var stallTask: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?
    private var failObserver: NSObjectProtocol?
    private var resourceLoader: ArchiveResourceLoader?
    private var preferredPeakBitRate: Double = 0

    public init(policy: PlaybackRecoveryPolicy = PlaybackRecoveryPolicy()) {
        self.policy = policy
        player.automaticallyWaitsToMinimizeStalling = true
    }

    public func configure(resolver: PlaybackResolver, archive: PiArchiveClient) {
        self.resolver = resolver
        self.archive = archive
    }

    public func start(_ target: PlaybackTarget, resumeAt: Double = 0) async {
        self.target = target
        recovery = PlaybackRecoveryState(health: .loading, retries: 0, showReloadControl: false, message: "Video wird geladen…")
        DiagnosticRingBuffer.shared.record(category: "player", message: "Wiedergabe gestartet")
        await load(target: target, resumeAt: resumeAt, fresh: true)
    }

    public func reload() async {
        guard let target else { return }
        DiagnosticRingBuffer.shared.record(category: "player", message: "Video neu laden")
        recovery.retries = 0
        recovery.showReloadControl = true
        recovery.health = .loading
        await load(target: target, resumeAt: currentTime, fresh: true)
    }

    public func play() {
        player.play()
        player.rate = rate
        recovery.health = .playing
    }

    public func pause() {
        player.pause()
        recovery.health = .paused
        DiagnosticRingBuffer.shared.record(category: "player", message: "Pause")
    }

    public func seek(to seconds: Double) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        DiagnosticRingBuffer.shared.record(category: "player", message: "Spulen")
    }

    public func setRate(_ value: Float) {
        rate = value
        if player.timeControlStatus == .playing {
            player.rate = value
        }
    }

    public func setQuality(maxHeight: Int) {
        switch maxHeight {
        case 360: preferredPeakBitRate = 800_000
        case 480: preferredPeakBitRate = 1_400_000
        case 720: preferredPeakBitRate = 2_800_000
        default: preferredPeakBitRate = 0
        }
        player.currentItem?.preferredPeakBitRate = preferredPeakBitRate
    }

    public func stop() {
        stallTask?.cancel()
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
            self.timeObserver = nil
        }
        statusObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        player.pause()
        player.replaceCurrentItem(with: nil)
        resourceLoader = nil
        recovery = PlaybackRecoveryState()
    }

    private func load(target: PlaybackTarget, resumeAt: Double, fresh: Bool) async {
        do {
            let item = try await makeItem(for: target)
            observe(item)
            player.replaceCurrentItem(with: item)
            item.preferredPeakBitRate = preferredPeakBitRate
            if resumeAt > 1 {
                await player.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600))
            }
            player.play()
            player.rate = rate
            recovery = PlaybackRecovery.afterSuccess(recovery)
            recovery.health = .playing
        } catch {
            await handleFailure(error.localizedDescription)
        }
        _ = fresh
    }

    private func makeItem(for target: PlaybackTarget) async throws -> AVPlayerItem {
        switch target {
        case .live, .vod:
            guard let resolver else { throw FroschError.playback("Player ist nicht bereit") }
            let source = try await resolver.resolve(target)
            return AVPlayerItem(url: source.url)
        case .archive(let jobID, let videoBytes):
            guard let archive else { throw FroschError.playback("Archiv ist nicht bereit") }
            let loader = ArchiveResourceLoader(jobID: jobID, videoBytes: videoBytes, archive: archive)
            resourceLoader = loader
            let asset = AVURLAsset(url: URL(string: "froschtv-archive://\(jobID)/video.mp4")!)
            asset.resourceLoader.setDelegate(loader, queue: DispatchQueue(label: "tv.frosch.archive-loader"))
            return AVPlayerItem(asset: asset)
        }
    }

    private func observe(_ item: AVPlayerItem) {
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                if item.status == .failed {
                    await self.handleFailure(item.error?.localizedDescription ?? "Wiedergabe fehlgeschlagen")
                } else if item.status == .readyToPlay {
                    self.duration = item.duration.seconds.isFinite ? item.duration.seconds : 0
                    self.recovery = PlaybackRecovery.afterSuccess(self.recovery)
                }
            }
        }
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                self?.currentTime = time.seconds.isFinite ? time.seconds : 0
                if let duration = self?.player.currentItem?.duration.seconds, duration.isFinite {
                    self?.duration = duration
                }
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.recovery.health = .paused
            }
        }
        failObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] note in
            let error = (note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription
            Task { @MainActor in
                await self?.handleFailure(error ?? "Wiedergabe abgebrochen")
            }
        }
        stallTask?.cancel()
        stallTask = Task { [weak self] in
            await self?.watchStalls()
        }
    }

    private func watchStalls() async {
        var stalledSince: Date?
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            let empty = player.currentItem?.isPlaybackBufferEmpty == true
            if waiting && empty && recovery.health == .playing {
                if stalledSince == nil { stalledSince = Date() }
                if let stalledSince, Date().timeIntervalSince(stalledSince) >= policy.stallTimeout {
                    await handleStall()
                    return
                }
            } else {
                stalledSince = nil
            }
        }
    }

    private func handleFailure(_ reason: String) async {
        DiagnosticRingBuffer.shared.record(category: "player", message: "Playerfehler")
        let (next, retry) = PlaybackRecovery.afterFailure(state: recovery, policy: policy, reason: reason)
        recovery = next
        if retry, let target {
            try? await Task.sleep(nanoseconds: UInt64(policy.retryDelay * 1_000_000_000))
            await load(target: target, resumeAt: currentTime, fresh: true)
        }
    }

    private func handleStall() async {
        DiagnosticRingBuffer.shared.record(category: "player", message: "Player hängt")
        let (next, retry) = PlaybackRecovery.afterStall(state: recovery, policy: policy)
        recovery = next
        if retry, let target {
            try? await Task.sleep(nanoseconds: UInt64(policy.retryDelay * 1_000_000_000))
            await load(target: target, resumeAt: currentTime, fresh: true)
        }
    }
}
