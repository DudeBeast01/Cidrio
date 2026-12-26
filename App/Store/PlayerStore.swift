import Foundation
import Observation
import CidrioKit

/// Everything the player screens show, kept in sync with Cider over its
/// Socket.IO events (with REST polling as a safety net).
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

    // MARK: Sleep timer

    /// When the sleep timer will pause the music, if one is running.
    private(set) var sleepEnd: Date?
    /// Pause when the current song finishes.
    private(set) var sleepAtEndOfSong = false
    var sleepTimerActive: Bool { sleepEnd != nil || sleepAtEndOfSong }
    @ObservationIgnored private var sleepTask: Task<Void, Never>?

    /// Called when the track, play state or position jumps, so the Lock
    /// Screen and widget can follow.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var client: CiderClient?
    @ObservationIgnored private var session: Task<Void, Never>?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var warmedKey: UUID?
    @ObservationIgnored private var anchorTime = 0.0
    @ObservationIgnored private var anchorDate = Date()

    /// The connection the Diagnostics page runs its checks on.
    var diagnosticClient: CiderClient? { client }

    var isConnected: Bool {
        link == .live || link == .polling
    }

    /// Changes when the app connects to a computer, or switches computers, so
    /// browse screens know to reload.
    var browseKey: UUID? {
        isConnected ? device?.id : nil
    }

    // MARK: - Connection

    func autoConnect(using devices: DeviceStore) {
        guard device == nil, let active = devices.activeDevice else { return }
        connect(to: active)
    }

    /// Picks up a new name for the connected computer without reconnecting.
    func renamed(_ endpoint: CiderEndpoint) {
        if device?.id == endpoint.id { device = endpoint }
    }

    func connect(to endpoint: CiderEndpoint) {
        disconnect()
        device = endpoint
        link = .connecting
        lastError = nil

        let client = CiderClient(endpoint: endpoint, token: DeviceVault.token(for: endpoint.id), cache: .shared)
        self.client = client
        music = AppleMusicService(client: client)
        DeviceVault.activeID = endpoint.id

        session = Task { [weak self] in
            await self?.runSession(client: client, endpoint: endpoint)
        }
    }

    func disconnect() {
        session?.cancel()
        session = nil
        lyricsTask?.cancel()
        warmedKey = nil
        client = nil
        music = nil
        device = nil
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
        guard let device else { return }
        switch link {
        case .idle, .failed:
            connect(to: device)
        default:
            break
        }
    }

    private func runSession(client: CiderClient, endpoint: CiderEndpoint) async {
        var failures = 0
        while !Task.isCancelled {
            switch await client.probe() {
            case .needsToken:
                DiagnosticLog.shared.add("Connection failed: needs an access token")
                link = .failed("Cider needs an access token. Add it under Devices.")
                return
            case .unreachable:
                failures += 1
                DiagnosticLog.shared.add("Connection failed: can't reach \(endpoint.address)")
                link = .failed("Can't reach \(endpoint.address). Is Cider open with its API enabled?")
            case .ready:
                failures = 0
                link = .polling
                warmUp()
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
            if link != .live || tick % 2 == 0 {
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
            // Loading, seeking, waiting and stalled are in-between states: they
            // must not freeze the clock, or the bar sticks at 0:00 while a song starts.
            switch state {
            case "playing": setPlaying(true)
            case "paused", "stopped", "ended", "completed": setPlaying(false)
            default: break
            }
            if let info { adopt(info) }
        case .timeChanged(let current, let total, let playing):
            if let total, total > 0 { duration = total }
            let drift = abs(current - position(at: Date()))
            let flipped = playing != nil && playing != isPlaying
            if let playing { isPlaying = playing }
            if acceptsTime(current) { reanchor(current) }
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
        let nowPlayingBeforeAdopt = nowPlaying != nil
        var merged = info
        if !changed, let old = nowPlaying {
            if merged.artwork == nil { merged.artwork = old.artwork }
            if merged.durationInMillis == nil { merged.durationInMillis = old.durationInMillis }
            if merged.inFavorites == nil { merged.inFavorites = old.inFavorites }
            if merged.inLibrary == nil { merged.inLibrary = old.inLibrary }
        }
        nowPlaying = merged
        if let total = merged.duration, total > 0 { duration = total }
        if let time = merged.currentPlaybackTime, changed || acceptsTime(time) { reanchor(time) }
        defer { onChange?() }
        if changed {
            if sleepAtEndOfSong, nowPlayingBeforeAdopt {
                sleepFired()
            }
            seekHold = nil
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

    /// A seek the person just made. Until Cider reports a time near it, older
    /// times it still has in flight are ignored so the bar doesn't snap back.
    @ObservationIgnored private var seekHold: (target: Double, date: Date)?
    @ObservationIgnored private var lastLocalToggle = Date.distantPast

    private func acceptsTime(_ time: Double) -> Bool {
        guard let hold = seekHold else { return true }
        let age = Date().timeIntervalSince(hold.date)
        if age > 2.5 { seekHold = nil; return true }
        let expected = hold.target + (isPlaying ? age : 0)
        if abs(time - expected) < 3 { seekHold = nil; return true }
        return false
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
        // All at once: they are independent, and each is a round trip.
        async let playing: Void = refreshNowPlaying()
        async let queued: Void = refreshQueue()
        async let modes: Void = refreshModes()
        async let level = currentVolume()
        await playing
        await queued
        await modes
        if let level = await level { volume = level }
    }

    private func currentVolume() async -> Double? {
        guard let client else { return nil }
        return try? await client.volume()
    }

    /// Loads every tab in the background so each opens already filled in.
    private func warmUp() {
        guard let music, warmedKey != device?.id else { return }
        warmedKey = device?.id
        Task.detached(priority: .utility) {
            // Let the first screen and the playback state go first.
            try? await Task.sleep(for: .seconds(3))
            await music.prewarm { shelves in
                let artworks = shelves.flatMap { $0.items.prefix(10).map { $0.attributes?.artwork } }
                Task { @MainActor in ArtworkLoader.shared.prefetch(artworks, pixelSize: 480) }
            }
        }
    }

    func refreshNowPlaying() async {
        guard let client else { return }
        if let info = try? await client.nowPlaying() { adopt(info) }
        // Ask Cider whether it is really playing, so the clock and the play
        // button can't drift away from it (events don't always arrive).
        if Date().timeIntervalSince(lastLocalToggle) > 2,
           let playing = try? await client.isPlaying(), playing != isPlaying {
            setPlaying(playing)
        }
    }

    /// After starting something, makes sure Cider actually plays it. If it
    /// loaded the song but is sitting paused, this presses play.
    private func ensurePlaying() {
        Task { [weak self] in
            for _ in 0..<2 {
                try? await Task.sleep(nanoseconds: 1_300_000_000)
                guard let self, let client = self.client else { return }
                if let playing = try? await client.isPlaying() {
                    if playing { self.setPlaying(true); return }
                    try? await client.play()
                } else {
                    return
                }
            }
            await self?.refreshNowPlaying()
        }
    }

    /// If Cider ignored a seek (it can while a song is still starting), starts
    /// playback and asks again once.
    private func verifySeek(_ target: Double) async {
        try? await Task.sleep(nanoseconds: 1_300_000_000)
        guard let client, let hold = seekHold, hold.target == target,
              let info = try? await client.nowPlaying(), let time = info.currentPlaybackTime else { return }
        let expected = target + (isPlaying ? Date().timeIntervalSince(hold.date) : 0)
        guard abs(time - expected) > 3 else { return }
        if (try? await client.isPlaying()) == false { try? await client.play() }
        try? await Task.sleep(nanoseconds: 500_000_000)
        try? await client.seek(to: expected)
        seekHold = (expected, Date())
    }

    func refreshQueue() async {
        // Don't overwrite a reorder that Cider hasn't applied yet.
        guard pendingQueueEdits == 0, let client, let items = try? await client.queue() else { return }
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

    private var pendingQueueEdits = 0

    private var upNextOffset: Int {
        (currentQueueIndex ?? -1) + 1
    }

    func moveUpNext(from source: Int, to destination: Int) {
        let offset = upNextOffset
        let from = offset + source
        let to = offset + destination
        guard queue.indices.contains(from), queue.indices.contains(to), from != to else { return }
        let target = queue[to].id
        let item = queue.remove(at: from)
        queue.insert(item, at: to)
        pendingQueueEdits += 1
        guard let client else { return }
        Task {
            do {
                let moved = try await client.moveQueueItem(from: from, to: to, moving: item.id, target: target)
                if !moved { showToast("Cider Didn't Move That Song") }
            } catch {
                lastError = error.localizedDescription
                showToast("Couldn't Move That Song")
            }
            // Trust Cider's own order so the list matches what will really play.
            pendingQueueEdits -= 1
            await refreshQueue()
        }
    }

    func removeUpNext(at index: Int) {
        let position = upNextOffset + index
        guard queue.indices.contains(position) else { return }
        queue.remove(at: position)
        pendingQueueEdits += 1
        guard let client else { return }
        Task {
            do {
                try await client.removeQueueItem(at: position)
            } catch {
                lastError = error.localizedDescription
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
            pendingQueueEdits -= 1
            await refreshQueue()
        }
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

    /// Pauses after `minutes`, or when the song ends (`nil`).
    func startSleepTimer(minutes: Int?) {
        cancelSleepTimer()
        AppSettings.shared.tap()
        guard let minutes else {
            sleepAtEndOfSong = true
            return
        }
        let end = Date().addingTimeInterval(Double(minutes) * 60)
        sleepEnd = end
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Double(minutes) * 60))
            guard !Task.isCancelled else { return }
            self?.sleepFired()
        }
    }

    func cancelSleepTimer() {
        sleepTask?.cancel()
        sleepTask = nil
        sleepEnd = nil
        sleepAtEndOfSong = false
    }

    private func sleepFired() {
        cancelSleepTimer()
        if isPlaying { togglePlay() }
    }

    func togglePlay() {
        AppSettings.shared.tap()
        lastLocalToggle = Date()
        setPlaying(!isPlaying)
        run { try await $0.playPause() }
    }

    func next() { skip { try await $0.next() } }
    func previous() { skip { try await $0.previous() } }

    /// Skips, then asks Cider what is playing a few times in quick succession
    /// instead of waiting for its live event, which can arrive late or not at all.
    private func skip(_ operation: @escaping (CiderClient) async throws -> Void) {
        AppSettings.shared.tap()
        guard let client else { return }
        let before = key(nowPlaying)
        Task { [weak self] in
            do {
                try await operation(client)
            } catch {
                self?.lastError = error.localizedDescription
                return
            }
            for delay in [0.2, 0.4, 0.7, 1.0, 1.5, 2.5] {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard let self else { return }
                await self.refreshNowPlaying()
                if self.key(self.nowPlaying) != before { return }
            }
        }
    }

    func seek(to seconds: Double) {
        defer { onChange?() }
        reanchor(seconds)
        seekHold = (seconds, Date())
        run { try await $0.seek(to: seconds) }
        Task { await verifySeek(seconds) }
    }

    func commitVolume() {
        let level = volume
        run { try await $0.setVolume(level) }
    }

    func toggleShuffle() {
        shuffleOn.toggle()
        run { client in
            try await client.toggleShuffle()
        }
    }

    func cycleRepeat() {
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
        let newValue = !(nowPlaying?.inFavorites ?? false)
        nowPlaying?.inFavorites = newValue
        run { try await $0.setRating(newValue ? 1 : 0) }
    }

    func suggestLess() {
        nowPlaying?.inFavorites = false
        run { try await $0.setRating(-1) }
    }

    func addToLibrary() {
        nowPlaying?.inLibrary = true
        run { try await $0.addToLibrary() }
    }

    func play(_ resource: AMResource, fromDJ: Bool = false) {
        note([resource], fromDJ: fromDJ)
        run { client in
            if let href = resource.href, !href.isEmpty {
                try await client.playItem(href: href)
            } else if let type = resource.type {
                try await client.playItem(type: type, id: resource.id)
            }
        }
        ensurePlaying()
    }

    func playShuffled(_ resource: AMResource) {
        play(resource)
        if !shuffleOn { toggleShuffle() }
    }

    /// Plays a list of songs from the first one, lining up the next ones behind
    /// it. Cider takes one song per request, so this stops at `limit` songs
    /// rather than queueing a whole library.
    /// Marks songs as the DJ's, or clears the mark when you chose them.
    private func note(_ songs: [AMResource], fromDJ: Bool) {
        if fromDJ { AIPicks.shared.mark(songs) } else { AIPicks.shared.unmark(songs) }
    }

    func playList(_ items: [AMResource], shuffled: Bool, limit: Int = 50, fromDJ: Bool = false) {
        var songs = items.filter { $0.kind == .song }
        guard !songs.isEmpty else { return }
        if shuffled { songs.shuffle() }
        let batch = Array(songs.prefix(limit))
        note(batch, fromDJ: fromDJ)
        AppSettings.shared.tap()
        run { client in
            let first = batch[0]
            if let href = first.href, !href.isEmpty {
                try await client.playItem(href: href)
            } else if let type = first.type {
                try await client.playItem(type: type, id: first.id)
            }
            for song in batch.dropFirst() {
                try await client.playLater(type: song.type ?? "songs", id: song.id)
            }
        }
        if shuffled, !shuffleOn { toggleShuffle() }
        ensurePlaying()
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await refreshQueue()
        }
    }

    /// Adds several songs to the end of the queue, in order.
    func queueSongs(_ songs: [AMResource], fromDJ: Bool = false) {
        note(songs, fromDJ: fromDJ)
        showToast("Added \(songs.count) Songs to Queue")
        run { client in
            for song in songs {
                try await client.playLater(type: song.type ?? "songs", id: song.id)
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await refreshQueue()
        }
    }

    /// A short message shown over the app ("Playing Next"), cleared by itself.
    private(set) var toast: String?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func showToast(_ text: String) {
        AppSettings.shared.tap()
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func playNext(_ resource: AMResource) {
        // Cider 4.1 queues every track of an album or playlist.
        showToast(resource.kind == .song ? "Playing Next" : "\(resource.pinNoun) Playing Next")
        run { try await $0.playNext(type: resource.type ?? "songs", id: resource.id) }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            await refreshQueue()
        }
    }

    func playLater(_ resource: AMResource) {
        showToast(resource.kind == .song ? "Added to Queue" : "\(resource.pinNoun) Added to Queue")
        run { try await $0.playLater(type: resource.type ?? "songs", id: resource.id) }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            await refreshQueue()
        }
    }
}
