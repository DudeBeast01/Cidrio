import Foundation
import Observation
import PlasmaKit

/// Playback and browse state from a paired Cider computer, or playback-only
/// snapshots from a Cider Public API link.
@Observable
@MainActor
final class PlayerStore {
    enum Link: Equatable {
        case idle
        case connecting
        case polling   // reachable, but live events aren't flowing yet
        case live
        case failed(String)
    }

    enum LyricsState {
        case idle, loading, unavailable, ready
    }

    private(set) var device: CiderEndpoint?
    private(set) var isCiderPublicConnection = false
    private(set) var link: Link = .idle
    private(set) var nowPlaying: MediaAttributes?
    private(set) var isPlaying = false
    private(set) var duration: Double = 0
    private(set) var shuffleOn = false
    private(set) var repeatMode = 0
    private(set) var queue: [AMResource] = []
    private(set) var lyrics: Lyrics?
    private(set) var lyricsState: LyricsState = .idle
    private(set) var music: AppleMusicService?
    var volume: Double = 0.5
    var lastError: String?

    /// Called when the track, play state or position jumps, so the Lock
    /// Screen, Live Activity and widget can follow.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var client: CiderClient?
    @ObservationIgnored private var publicClient: CiderPublicAPIClient?
    @ObservationIgnored private var session: Task<Void, Never>?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var anchorTime = 0.0
    @ObservationIgnored private var anchorDate = Date()

    var isConnected: Bool {
        link == .live || link == .polling
    }

    var canControl: Bool {
        isConnected && client != nil
    }

    var canBrowse: Bool {
        isConnected && music != nil
    }

    var connectionName: String {
        if isCiderPublicConnection { return "Cider Connect" }
        return device?.name ?? "Not connected"
    }

    /// Changes when the app connects to a computer, or switches computers, so
    /// browse screens know to reload.
    var browseKey: UUID? {
        isConnected ? device?.id : nil
    }

    // MARK: - Connection

    func autoConnect(using devices: DeviceStore) {
        guard device == nil, !isCiderPublicConnection else { return }
        if let active = devices.activeDevice {
            connect(to: active)
        } else if let link = DeviceVault.ciderConnectURL {
            connectToCiderConnect(link: link)
        }
    }

    func connect(to endpoint: CiderEndpoint) {
        disconnect()
        device = endpoint
        link = .connecting
        lastError = nil

        let client = CiderClient(endpoint: endpoint, token: DeviceVault.token(for: endpoint.id))
        self.client = client
        music = AppleMusicService(client: client)
        DeviceVault.activeID = endpoint.id

        session = Task { [weak self] in
            await self?.runSession(client: client, endpoint: endpoint)
        }
    }

    func connectToCiderConnect(link: String) {
        disconnect()
        isCiderPublicConnection = true
        lastError = nil
        DeviceVault.activeID = nil

        guard let publicClient = CiderPublicAPIClient(link: link) else {
            self.link = .failed(CiderPublicAPIError.invalidLink.localizedDescription)
            lastError = CiderPublicAPIError.invalidLink.localizedDescription
            return
        }
        self.publicClient = publicClient
        self.link = .connecting
        session = Task { [weak self] in
            await self?.runPublicSession(client: publicClient)
        }
    }

    func disconnect() {
        session?.cancel()
        session = nil
        lyricsTask?.cancel()
        client = nil
        publicClient = nil
        music = nil
        device = nil
        isCiderPublicConnection = false
        link = .idle
        nowPlaying = nil
        isPlaying = false
        queue = []
        lyrics = nil
        lyricsState = .idle
        onChange?()
    }

    /// Called when the app returns to the foreground.
    func resumeIfNeeded() {
        if isCiderPublicConnection, let link = DeviceVault.ciderConnectURL {
            connectToCiderConnect(link: link)
            return
        }
        guard let device else { return }
        switch link {
        case .idle, .failed:
            connect(to: device)
        default:
            break
        }
    }

    private func runPublicSession(client: CiderPublicAPIClient) async {
        while !Task.isCancelled {
            do {
                let snapshot = try await client.fetch()
                guard !Task.isCancelled else { return }
                link = .polling
                lastError = nil
                adoptPublic(snapshot)
            } catch {
                guard !Task.isCancelled else { return }
                lastError = error.localizedDescription
                if !isConnected { link = .failed(error.localizedDescription) }
            }
            try? await Task.sleep(nanoseconds: 15_000_000_000)
        }
    }

    private func adoptPublic(_ snapshot: CiderPublicState) {
        let info = snapshot.currentTrack?.mediaAttributes
        let changed = key(info) != key(nowPlaying)
        nowPlaying = info
        isPlaying = snapshot.isPlaying

        if let trackDuration = info?.duration, trackDuration > 0 {
            duration = trackDuration
        } else if let playbackDuration = snapshot.playback?.durationMs, playbackDuration > 0 {
            duration = playbackDuration / 1000
        } else {
            duration = 0
        }

        let now = Date()
        reanchor(snapshot.position(at: now))
        if changed {
            queue = []
            lyricsTask?.cancel()
            lyrics = nil
            lyricsState = .unavailable
        }
        onChange?()
    }

    private func runSession(client: CiderClient, endpoint: CiderEndpoint) async {
        var failures = 0
        while !Task.isCancelled {
            switch await client.probe() {
            case .needsToken:
                link = .failed("Cider needs an access token. Add it under Devices.")
                return
            case .unreachable:
                failures += 1
                link = .failed("Can't reach \(endpoint.address). Is Cider open with its API enabled?")
            case .ready:
                failures = 0
                link = .polling
                await refreshAll()
                await listen(endpoint: endpoint)
            }
            let delay = UInt64(min(15, 2 + failures * 2))
            try? await Task.sleep(nanoseconds: delay * 1_000_000_000)
        }
    }

    private func listen(endpoint: CiderEndpoint) async {
        let socket = SocketIOClient(endpoint: endpoint)
        await socket.connect()
        let poller = Task { [weak self] in
            await self?.pollLoop()
        }
        for await update in socket.updates {
            handle(update)
        }
        poller.cancel()
        await socket.disconnect()
        if link == .live { link = .polling }
    }

    private func pollLoop() async {
        var tick = 0
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            tick += 1
            if link != .live || tick % 10 == 0 {
                await refreshNowPlaying()
            }
        }
    }

    // MARK: - Live events

    private func handle(_ update: SocketIOClient.Update) {
        switch update {
        case .state(let state, _):
            if state == .connected { link = .live }
            if state == .disconnected, link == .live { link = .polling }
        case .event(let name, let args):
            guard name == "API:Playback", let payload = args.first,
                  let event = PlaybackEventParser.parse(payload)
            else { return }
            apply(event)
        }
    }

    private func apply(_ event: PlaybackEvent) {
        switch event {
        case .nowPlayingChanged(let info):
            if let info { adopt(info) }
        case .stateChanged(let state, let info):
            setPlaying(state == "playing")
            if let info { adopt(info) }
        case .timeChanged(let current, let total, let playing):
            if let total, total > 0 { duration = total }
            let drift = abs(current - position(at: Date()))
            let flipped = playing != nil && playing != isPlaying
            if let playing { isPlaying = playing }
            reanchor(current)
            if drift > 1.5 || flipped { onChange?() }
        case .other(let type):
            if type.lowercased().contains("queue") {
                Task { await refreshQueue() }
            }
        }
    }

    private func key(_ info: MediaAttributes?) -> String {
        guard let info else { return "" }
        return info.playParams?.id ?? "\(info.name ?? "")|\(info.artistName ?? "")"
    }

    private func adopt(_ info: MediaAttributes) {
        let changed = key(info) != key(nowPlaying)
        var merged = info
        if !changed, let old = nowPlaying {
            if merged.artwork == nil { merged.artwork = old.artwork }
            if merged.durationInMillis == nil { merged.durationInMillis = old.durationInMillis }
            if merged.inFavorites == nil { merged.inFavorites = old.inFavorites }
            if merged.inLibrary == nil { merged.inLibrary = old.inLibrary }
        }
        nowPlaying = merged
        if let total = merged.duration, total > 0 { duration = total }
        if let time = merged.currentPlaybackTime { reanchor(time) }
        defer { onChange?() }
        if changed {
            reanchor(merged.currentPlaybackTime ?? 0)
            loadLyrics(for: merged)
            Task {
                await refreshNowPlaying()
                await refreshQueue()
            }
        }
    }

    // MARK: - Time

    private func reanchor(_ time: Double) {
        anchorTime = time
        anchorDate = Date()
    }

    private func setPlaying(_ playing: Bool) {
        reanchor(position(at: Date()))
        isPlaying = playing
        onChange?()
    }

    /// The playback position at `date`, extrapolated from the last update.
    func position(at date: Date) -> Double {
        guard isPlaying else { return anchorTime }
        let value = anchorTime + date.timeIntervalSince(anchorDate)
        return duration > 0 ? min(value, duration) : value
    }

    // MARK: - Refreshing

    func refreshAll() async {
        await refreshNowPlaying()
        await refreshQueue()
        await refreshModes()
        if let client, let level = try? await client.volume() { volume = level }
    }

    func refreshNowPlaying() async {
        guard let client, let info = try? await client.nowPlaying() else { return }
        adopt(info)
    }

    func refreshQueue() async {
        guard let client, let items = try? await client.queue() else { return }
        queue = items
    }

    private func refreshModes() async {
        guard let client else { return }
        if let shuffle = try? await client.shuffleMode() { shuffleOn = shuffle != 0 }
        if let repeating = try? await client.repeatMode() { repeatMode = repeating }
    }

    private func loadLyrics(for info: MediaAttributes) {
        lyricsTask?.cancel()
        lyrics = nil
        guard let id = info.catalogSongID, let music else {
            lyricsState = .unavailable
            return
        }
        lyricsState = .loading
        lyricsTask = Task { [weak self] in
            let result = await music.lyrics(forSongID: id)
            guard !Task.isCancelled else { return }
            self?.lyrics = result
            self?.lyricsState = result == nil ? .unavailable : .ready
        }
    }

    // MARK: - Queue

    /// Index of the playing item inside `queue`.
    var currentQueueIndex: Int? {
        guard let nowPlaying else { return nil }
        let id = nowPlaying.playParams?.id
        if let id, let index = queue.firstIndex(where: {
            $0.attributes?.playParams?.id == id || $0.id == id
        }) {
            return index
        }
        return queue.firstIndex {
            $0.attributes?.name == nowPlaying.name && $0.attributes?.artistName == nowPlaying.artistName
        }
    }

    /// Whether `resource` is the song that is playing.
    func isCurrent(_ resource: AMResource) -> Bool {
        guard let playing = nowPlaying?.playParams else { return false }
        let playingIDs = [playing.id, playing.catalogId].compactMap { $0 }
        let params = resource.attributes?.playParams
        let ids = [resource.id, params?.id, params?.catalogId].compactMap { $0 }
        return ids.contains { playingIDs.contains($0) }
    }

    /// The items after the playing one.
    var upNext: [AMResource] {
        let start = (currentQueueIndex ?? -1) + 1
        guard start < queue.count else { return [] }
        return Array(queue[start...])
    }

    private var upNextOffset: Int {
        (currentQueueIndex ?? -1) + 1
    }

    func moveUpNext(from source: Int, to destination: Int) {
        let offset = upNextOffset
        let from = offset + source
        let to = offset + destination
        guard queue.indices.contains(from), queue.indices.contains(to), from != to else { return }
        let item = queue.remove(at: from)
        queue.insert(item, at: to)
        run { try await $0.moveQueueItem(from: from, to: to) }
    }

    func removeUpNext(at index: Int) {
        let position = upNextOffset + index
        guard queue.indices.contains(position) else { return }
        queue.remove(at: position)
        run { try await $0.removeQueueItem(at: position) }
    }

    // MARK: - Commands

    private func run(_ operation: @escaping (CiderClient) async throws -> Void) {
        guard let client else { return }
        Task {
            do {
                try await operation(client)
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    func togglePlay() {
        guard canControl else { return }
        AppSettings.shared.tap()
        setPlaying(!isPlaying)
        run { try await $0.playPause() }
    }

    func next() { guard canControl else { return }; AppSettings.shared.tap(); run { try await $0.next() } }
    func previous() { guard canControl else { return }; AppSettings.shared.tap(); run { try await $0.previous() } }

    func seek(to seconds: Double) {
        guard canControl else { return }
        defer { onChange?() }
        reanchor(seconds)
        run { try await $0.seek(to: seconds) }
    }

    func commitVolume() {
        guard canControl else { return }
        let level = volume
        run { try await $0.setVolume(level) }
    }

    func toggleShuffle() {
        guard canControl else { return }
        shuffleOn.toggle()
        run { client in
            try await client.toggleShuffle()
        }
    }

    func cycleRepeat() {
        guard canControl else { return }
        repeatMode = (repeatMode + 1) % 3
        run { client in
            try await client.toggleRepeat()
        }
        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            await refreshModes()
        }
    }

    func toggleFavorite() {
        guard canControl else { return }
        let newValue = !(nowPlaying?.inFavorites ?? false)
        nowPlaying?.inFavorites = newValue
        run { try await $0.setRating(newValue ? 1 : 0) }
    }

    func suggestLess() {
        guard canControl else { return }
        nowPlaying?.inFavorites = false
        run { try await $0.setRating(-1) }
    }

    func addToLibrary() {
        guard canControl else { return }
        nowPlaying?.inLibrary = true
        run { try await $0.addToLibrary() }
    }

    func play(_ resource: AMResource) {
        guard canControl else { return }
        run { client in
            if let href = resource.href, !href.isEmpty {
                try await client.playItem(href: href)
            } else if let type = resource.type {
                try await client.playItem(type: type, id: resource.id)
            }
        }
    }

    func playShuffled(_ resource: AMResource) {
        guard canControl else { return }
        play(resource)
        if !shuffleOn { toggleShuffle() }
    }

    func playNext(_ resource: AMResource) {
        guard canControl else { return }
        run { try await $0.playNext(type: resource.type ?? "songs", id: resource.id) }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            await refreshQueue()
        }
    }

    func playLater(_ resource: AMResource) {
        guard canControl else { return }
        run { try await $0.playLater(type: resource.type ?? "songs", id: resource.id) }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            await refreshQueue()
        }
    }
}
