import ActivityKit
import AVFoundation
import MediaPlayer
import UIKit
import WidgetKit
import PlasmaKit

/// Puts what Cider is playing on the phone's Lock Screen, in the Dynamic
/// Island and in the Home Screen widget.
///
/// Cider plays on the computer, so the phone has no audio of its own, and iOS
/// would suspend Plasma as soon as it left the screen. To stay alive (and to
/// own the Lock Screen's Now Playing card) Plasma plays a silent track while
/// something is playing. Both pieces can be switched off in Settings.
@MainActor
final class NowPlayingCoordinator {
    static let shared = NowPlayingCoordinator()

    private weak var player: PlayerStore?
    private var silence: AVAudioPlayer?
    private var activity: Activity<PlasmaActivityAttributes>?
    private var stopTask: Task<Void, Never>?
    private var commandTokens: [(MPRemoteCommand, Any)] = []
    private var artworkKey = ""
    private var artwork: UIImage?
    private var artworkVersion = 0
    private var lastWidgetKey = ""

    func attach(_ player: PlayerStore) {
        self.player = player
        player.onChange = { [weak self] in self?.refresh() }
        NowPlayingBridge.handler = { [weak self] action in self?.perform(action) }
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.ended.rawValue {
                Task { @MainActor in self?.refresh() }
            }
        }
        activity = Activity<PlasmaActivityAttributes>.activities.first
        refresh()
    }

    // MARK: - Refresh

    func refresh() {
        guard let player else { return }
        let settings = AppSettings.shared
        guard let info = player.nowPlaying, player.isConnected else {
            tearDown()
            SharedStore.write(nil)
            SharedStore.writeArtwork(nil)
            reloadWidgets(key: "none")
            return
        }

        loadArtworkIfNeeded(for: info)
        let position = player.position(at: Date())

        // Home Screen widget.
        SharedStore.write(NowPlayingSnapshot(
            title: info.displayName,
            artist: info.artistName ?? "",
            album: info.albumName ?? "",
            isPlaying: player.isPlaying,
            duration: player.duration,
            position: position,
            updated: Date()
        ))
        reloadWidgets(key: "\(artworkKey)|\(player.isPlaying)")

        // Lock Screen controls: silent audio plus the Now Playing card.
        if settings.lockScreenControls {
            if player.isPlaying {
                stopTask?.cancel()
                stopTask = nil
                startSilence()
            } else {
                scheduleSilenceStop()
            }
            if player.canControl {
                installCommands()
            } else {
                removeCommands()
            }
            updateInfoCenter(info, player: player, position: position)
        } else {
            stopSilence()
            removeCommands()
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        }

        // Live Activity.
        if settings.liveActivity {
            updateActivity(info, player: player, position: position)
        } else {
            endActivity()
        }
    }

    private func tearDown() {
        stopSilence()
        removeCommands()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        endActivity()
    }

    private func reloadWidgets(key: String) {
        guard key != lastWidgetKey else { return }
        lastWidgetKey = key
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Artwork

    private func loadArtworkIfNeeded(for info: MediaAttributes) {
        let key = info.playParams?.id ?? "\(info.displayName)|\(info.artistName ?? "")"
        guard key != artworkKey else { return }
        artworkKey = key
        artwork = nil
        guard let url = info.artwork?.imageURL(size: 600) else {
            SharedStore.writeArtwork(nil)
            return
        }
        Task { [weak self] in
            guard let image = await ArtworkLoader.shared.image(for: url) else { return }
            guard let self, self.artworkKey == key else { return }
            self.artwork = image
            self.artworkVersion += 1
            SharedStore.writeArtwork(image.jpegData(compressionQuality: 0.8))
            self.lastWidgetKey = ""
            self.refresh()
        }
    }

    // MARK: - Silent audio

    private func startSilence() {
        if let silence, silence.isPlaying { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            if silence == nil {
                let item = try AVAudioPlayer(data: Self.silentWAV, fileTypeHint: AVFileType.wav.rawValue)
                item.numberOfLoops = -1
                item.prepareToPlay()
                silence = item
            }
            silence?.play()
        } catch {
            // Without it the card still works while Plasma is open.
        }
    }

    /// Keeps the card for a few minutes after a pause so it can be resumed
    /// from the Lock Screen, then lets iOS suspend the app.
    private func scheduleSilenceStop() {
        guard stopTask == nil, silence?.isPlaying == true else { return }
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            self?.stopSilence()
        }
    }

    private func stopSilence() {
        stopTask?.cancel()
        stopTask = nil
        silence?.stop()
        silence = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// A second of 8 kHz mono silence as a WAV file, built in memory.
    private static let silentWAV: Data = {
        let sampleRate: UInt32 = 8000
        let samples = Int(sampleRate)
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8)); put(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(sampleRate); put(sampleRate * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }()

    // MARK: - Lock Screen card

    private func updateInfoCenter(_ info: MediaAttributes, player: PlayerStore, position: Double) {
        var values: [String: Any] = [
            MPMediaItemPropertyTitle: info.displayName,
            MPMediaItemPropertyArtist: info.artistName ?? "",
            MPMediaItemPropertyAlbumTitle: info.albumName ?? "",
            MPMediaItemPropertyPlaybackDuration: player.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        ]
        if let artwork {
            values[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork }
        }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = values
        center.playbackState = player.isPlaying ? .playing : .paused
    }

    private func installCommands() {
        guard commandTokens.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        func add(_ command: MPRemoteCommand, _ action: @escaping @MainActor () -> Void) {
            command.isEnabled = true
            let token = command.addTarget { _ in
                Task { @MainActor in action() }
                return .success
            }
            commandTokens.append((command, token))
        }
        add(center.playCommand) { [weak self] in
            if self?.player?.isPlaying == false { self?.perform(.playPause) }
        }
        add(center.pauseCommand) { [weak self] in
            if self?.player?.isPlaying == true { self?.perform(.playPause) }
        }
        add(center.togglePlayPauseCommand) { [weak self] in self?.perform(.playPause) }
        add(center.nextTrackCommand) { [weak self] in self?.perform(.next) }
        add(center.previousTrackCommand) { [weak self] in self?.perform(.previous) }

        center.changePlaybackPositionCommand.isEnabled = true
        let seek = center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.player?.seek(to: event.positionTime) }
            return .success
        }
        commandTokens.append((center.changePlaybackPositionCommand, seek))
    }

    private func removeCommands() {
        for (command, token) in commandTokens { command.removeTarget(token) }
        commandTokens.removeAll()
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = false
        center.pauseCommand.isEnabled = false
        center.togglePlayPauseCommand.isEnabled = false
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
    }

    private func perform(_ action: NowPlayingAction) {
        switch action {
        case .playPause: player?.togglePlay()
        case .next: player?.next()
        case .previous: player?.previous()
        }
    }

    // MARK: - Live Activity

    private func updateActivity(_ info: MediaAttributes, player: PlayerStore, position: Double) {
        let state = PlasmaActivityAttributes.ContentState(
            title: info.displayName,
            artist: info.artistName ?? "",
            isPlaying: player.isPlaying,
            duration: player.duration,
            position: position,
            updated: Date(),
            artworkVersion: artworkVersion
        )
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            Task { await activity.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            activity = try? Activity.request(attributes: PlasmaActivityAttributes(), content: content, pushType: nil)
        }
    }

    private func endActivity() {
        let running = Activity<PlasmaActivityAttributes>.activities
        activity = nil
        for item in running {
            Task { await item.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
