import XCTest
@testable import CidrioKit

final class SocketCodecTests: XCTestCase {
    func testOpenPacket() {
        let packet = SocketIOCodec.decode(#"0{"sid":"abc","upgrades":[],"pingInterval":25000,"pingTimeout":20000}"#)
        XCTAssertEqual(packet, .open(sid: "abc", pingInterval: 25000, pingTimeout: 20000))
    }

    func testConnectedAndPingPong() {
        XCTAssertEqual(SocketIOCodec.decode(#"40{"sid":"xyz"}"#), .connected(sid: "xyz"))
        XCTAssertEqual(SocketIOCodec.decode("2"), .ping)
        XCTAssertEqual(SocketIOCodec.decode("3"), .pong)
    }

    func testEventDecoding() throws {
        let frame = #"42["API:Playback",{"type":"playbackStatus.playbackStateDidChange","data":{"state":"playing"}}]"#
        guard case .event(let name, let args) = SocketIOCodec.decode(frame) else {
            return XCTFail("not an event")
        }
        XCTAssertEqual(name, "API:Playback")
        XCTAssertEqual(args.count, 1)
        XCTAssertEqual(
            PlaybackEventParser.parse(args[0]),
            .stateChanged(state: "playing", attributes: nil)
        )
    }

    func testEventWithNamespaceAndAckId() {
        guard case .event(let name, _) = SocketIOCodec.decode(#"42/admin,17["hello",1]"#) else {
            return XCTFail("not an event")
        }
        XCTAssertEqual(name, "hello")
    }

    func testConnectError() {
        XCTAssertEqual(SocketIOCodec.decode(#"44{"message":"nope"}"#), .connectError("nope"))
    }

    func testEncoding() {
        XCTAssertEqual(SocketIOCodec.connectFrame(), "40")
        XCTAssertEqual(SocketIOCodec.eventFrame(name: "ping"), #"42["ping"]"#)
    }
}

final class PlaybackEventTests: XCTestCase {
    func testTimeChanged() {
        let json = #"{"type":"playbackStatus.playbackTimeDidChange","data":{"currentPlaybackTime":12.5,"currentPlaybackDuration":200,"isPlaying":true}}"#
        XCTAssertEqual(
            PlaybackEventParser.parse(Data(json.utf8)),
            .timeChanged(current: 12.5, duration: 200, isPlaying: true)
        )
    }

    func testNowPlayingFlatAndNested() {
        let flat = #"{"type":"playbackStatus.nowPlayingItemDidChange","data":{"name":"Song","artistName":"Artist","durationInMillis":180000}}"#
        let nested = #"{"type":"playbackStatus.nowPlayingItemDidChange","data":{"attributes":{"name":"Song"}}}"#
        for json in [flat, nested] {
            guard case .nowPlayingChanged(let attrs)? = PlaybackEventParser.parse(Data(json.utf8)) else {
                return XCTFail("wrong event")
            }
            XCTAssertEqual(attrs?.name, "Song")
        }
    }

    func testNumericState() {
        let json = #"{"type":"playbackStatus.playbackStateDidChange","data":{"state":3}}"#
        XCTAssertEqual(
            PlaybackEventParser.parse(Data(json.utf8)),
            .stateChanged(state: "paused", attributes: nil)
        )
    }
}

final class ModelTests: XCTestCase {
    func testNowPlayingParsing() {
        let json = #"""
        {"status":"ok","info":{"name":"Song","artistName":"Artist","durationInMillis":201000,
         "currentPlaybackTime":10,"inFavorites":0,
         "playParams":{"id":12345,"kind":"song"},
         "artwork":{"url":"https://x/{w}x{h}bb.jpg","bgColor":"aa96c7","textColor1":"ffffff"}}}
        """#
        let info = NowPlayingParser.parse(Data(json.utf8))
        XCTAssertEqual(info?.name, "Song")
        XCTAssertEqual(info?.duration, 201)
        XCTAssertEqual(info?.inFavorites, false)
        XCTAssertEqual(info?.playParams?.id, "12345")
        XCTAssertEqual(info?.artwork?.imageURL(size: 600)?.absoluteString, "https://x/600x600bb.jpg")
        XCTAssertEqual(info?.artwork?.paletteHex, ["aa96c7", "ffffff"])
    }

    func testQueueParsingSkipsBadElements() {
        let json = #"[{"id":"1","type":"songs","attributes":{"name":"A"}},"junk",{"id":2,"attributes":{"name":"B"}}]"#
        let queue = QueueParser.parse(Data(json.utf8))
        XCTAssertEqual(queue.map(\.title), ["A", "B"])
    }

    func testEnvelopeUnwrapping() throws {
        let wrapped = #"{"status":"ok","data":{"data":[{"id":"1","type":"albums","attributes":{"name":"X"}}]}}"#
        let plain = #"{"data":[{"id":"1","type":"albums","attributes":{"name":"X"}}]}"#
        for json in [wrapped, plain] {
            let page = try AMAPIDecoding.page(from: Data(json.utf8))
            XCTAssertEqual(page.data.first?.kind, .album)
        }
    }

    func testRecommendationContents() throws {
        let json = #"""
        {"data":[{"id":"r1","type":"personal-recommendation",
          "attributes":{"title":{"stringForDisplay":"Made for You"}},
          "relationships":{"contents":{"data":[{"id":"p1","type":"playlists","attributes":{"name":"Mix"}}]}}}]}
        """#
        let page = try AMAPIDecoding.page(from: Data(json.utf8))
        XCTAssertEqual(page.data.first?.attributes?.displayName, "Made for You")
        XCTAssertEqual(page.data.first?.contents?.first?.title, "Mix")
    }

    func testSearchResults() throws {
        let json = #"{"results":{"songs":{"data":[{"id":"1","type":"songs","attributes":{"name":"S"}}]},"albums":{"data":[]}}}"#
        let page = try AMAPIDecoding.page(from: Data(json.utf8))
        XCTAssertEqual(page.results?.songs.count, 1)
        XCTAssertFalse(page.results?.isEmpty ?? true)
    }

    func testCatalogSongID() {
        XCTAssertNil(MediaAttributes(playParams: PlayParams(id: "i.abc")).catalogSongID)
        XCTAssertEqual(MediaAttributes(playParams: PlayParams(id: "i.abc", catalogId: "99")).catalogSongID, "99")
        XCTAssertEqual(MediaAttributes(playParams: PlayParams(id: "555")).catalogSongID, "555")
    }
}

final class EndpointAndPairingTests: XCTestCase {
    func testURLs() {
        let endpoint = CiderEndpoint(name: "PC", host: "192.168.1.20")
        XCTAssertEqual(endpoint.url(path: "/api/v1/playback/active")?.absoluteString,
                       "http://192.168.1.20:10767/api/v1/playback/active")
        XCTAssertEqual(endpoint.socketURL(eio: 4)?.absoluteString,
                       "ws://192.168.1.20:10767/socket.io/?EIO=4&transport=websocket")
        let tunnel = CiderEndpoint(name: "T", host: "x.loca.lt", port: 443, useTLS: true)
        XCTAssertEqual(tunnel.url(path: "/a?b=c")?.absoluteString, "https://x.loca.lt/a?b=c")
    }

    func testPairingParsing() {
        XCTAssertEqual(PairingPayloadParser.parse("192.168.1.20:10767"),
                       PairingPayload(host: "192.168.1.20", port: 10767))
        let url = PairingPayloadParser.parse("http://192.168.1.20:10767/?token=abc&name=PC")
        XCTAssertEqual(url?.token, "abc")
        XCTAssertEqual(url?.name, "PC")
        let json = PairingPayloadParser.parse(#"{"host":"10.0.0.5","port":10767,"token":"t"}"#)
        XCTAssertEqual(json, PairingPayload(host: "10.0.0.5", port: 10767, token: "t"))
        XCTAssertNil(PairingPayloadParser.parse("hello world"))
        XCTAssertNil(PairingPayloadParser.parse("WIFI:T:WPA;S:net;;"))
    }

    func testCandidateHosts() {
        let hosts = LANScanner.candidateHosts(address: "192.168.1.20", netmask: "255.255.255.0")
        XCTAssertEqual(hosts.count, 253)
        XCTAssertFalse(hosts.contains("192.168.1.20"))
        XCTAssertEqual(hosts.first, "192.168.1.1")
        XCTAssertEqual(hosts.last, "192.168.1.254")
        // Larger subnets are narrowed to the device's own /24.
        let wide = LANScanner.candidateHosts(address: "10.1.5.9", netmask: "255.0.0.0")
        XCTAssertEqual(wide.count, 253)
        XCTAssertEqual(wide.first, "10.1.5.1")
    }
}

final class LyricsTests: XCTestCase {
    func testTimeParsing() {
        XCTAssertEqual(TTMLParser.parseTime("1:23.5"), 83.5)
        XCTAssertEqual(TTMLParser.parseTime("01:00:01"), 3601)
        XCTAssertEqual(TTMLParser.parseTime("12.25s"), 12.25)
        XCTAssertEqual(TTMLParser.parseTime("500ms"), 0.5)
        XCTAssertNil(TTMLParser.parseTime("abc"))
    }

    func testLineSynced() {
        let ttml = #"<tt><body><div><p begin="0:01.000" end="0:03.000">Hello there</p><p begin="0:03.500" end="0:06.000">Second line</p></div></body></tt>"#
        let lyrics = TTMLParser.parse(ttml)
        XCTAssertEqual(lyrics?.lines.map(\.text), ["Hello there", "Second line"])
        XCTAssertEqual(lyrics?.isWordSynced, false)
        XCTAssertEqual(lyrics?.isTimed, true)
        XCTAssertEqual(lyrics?.currentLineIndex(at: 4), 1)
        XCTAssertNil(lyrics?.currentLineIndex(at: 0))
    }

    func testPlainTextHasNoTiming() {
        let ttml = "<tt><body><div><p>First</p><p>Second</p></div></body></tt>"
        let lyrics = TTMLParser.parse(ttml)
        XCTAssertEqual(lyrics?.lines.map(\.text), ["First", "Second"])
        XCTAssertEqual(lyrics?.isTimed, false)
        XCTAssertNil(lyrics?.currentLineIndex(at: 10))
    }

    func testSyllablesGroupIntoWordsAndBackgroundVocalsAreKept() throws {
        let ttml = #"""
        <tt xmlns:ttm="x"><body><div><p begin="1.0" end="4.0"><span begin="1.0" end="1.4">Hel</span><span begin="1.4" end="2.0">lo</span> <span begin="2.0" end="3.0">world</span><span ttm:role="x-bg"><span begin="3.0" end="3.5">(oh</span> <span begin="3.5" end="4.0">yeah)</span></span></p></div></body></tt>
        """#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        let line = try XCTUnwrap(lyrics.lines.first)
        XCTAssertEqual(lyrics.isWordSynced, true)
        XCTAssertEqual(line.text, "Hello world")
        XCTAssertEqual(line.words.map(\.text), ["Hello", "world"])
        XCTAssertEqual(line.words[0].syllables.map(\.text), ["Hel", "lo"])
        XCTAssertEqual(line.background.map(\.text), ["oh", "yeah"])
        XCTAssertEqual(line.backgroundText, "oh yeah")
        XCTAssertEqual(line.end, 4.0)
    }

    func testDuetSecondVoiceAndGroupVoice() throws {
        let ttml = #"""
        <tt xmlns:ttm="x"><body><div>
        <p begin="1.0" end="2.0" ttm:agent="v1">One</p>
        <p begin="2.0" end="3.0" ttm:agent="v2">Two</p>
        <p begin="3.0" end="4.0" ttm:agent="v1000">Together</p>
        <p begin="4.0" end="5.0" ttm:agent="v1">Three</p>
        </div></body></tt>
        """#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        XCTAssertEqual(lyrics.lines.map(\.isSecondVoice), [false, true, false, false])
    }

    func testTranslationSpansAreIgnored() throws {
        let ttml = #"<tt xmlns:ttm="x"><body><div><p begin="1.0" end="2.0"><span begin="1.0" end="2.0">Bonjour</span><span ttm:role="x-translation">Hello</span></p></div></body></tt>"#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        XCTAssertEqual(lyrics.lines.map(\.text), ["Bonjour"])
    }

    func testInterludesFillLongGaps() throws {
        let ttml = #"<tt><body><div><p begin="8.0" end="10.0">Late start</p><p begin="11.0" end="12.0">Close behind</p><p begin="30.0" end="32.0">After a break</p></div></body></tt>"#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        XCTAssertEqual(lyrics.lines.map(\.isInterlude), [true, false, false, true, false])
        XCTAssertEqual(lyrics.lines[0].begin, 0)
        XCTAssertEqual(lyrics.lines[0].end, 8)
        XCTAssertEqual(lyrics.lines[3].begin, 12)
        XCTAssertEqual(lyrics.lines[3].end, 30)
        XCTAssertEqual(lyrics.lines.map(\.id), [0, 1, 2, 3, 4])
        // During the break the interlude is the current line.
        XCTAssertEqual(lyrics.currentLineIndex(at: 20), 3)
    }

    func testUntimedLineInTimedSongStartsWhenThePreviousOneEnds() throws {
        let ttml = #"<tt><body><div><p begin="1.0" end="3.0">A</p><p>B</p><p begin="9.0" end="10.0">C</p></div></body></tt>"#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        XCTAssertEqual(lyrics.lines.map(\.text), ["A", "B", "C"])
        XCTAssertEqual(lyrics.lines.map(\.begin), [1, 3, 9])
    }

    func testOverlappingLinesAreBothActive() throws {
        let ttml = #"<tt><body><div><p begin="1.0" end="5.0">Long</p><p begin="3.0" end="4.0">Overlap</p></div></body></tt>"#
        let lyrics = try XCTUnwrap(TTMLParser.parse(ttml))
        XCTAssertEqual(lyrics.activeIndices(at: 3.5), [0, 1])
        XCTAssertEqual(lyrics.activeIndices(at: 5.5), [1])
    }

    func testSyllableProgress() {
        let syllable = LyricSyllable(text: "la", begin: 2, end: 4)
        XCTAssertEqual(syllable.progress(at: 1), 0)
        XCTAssertEqual(syllable.progress(at: 3), 0.5)
        XCTAssertEqual(syllable.progress(at: 9), 1)
        XCTAssertEqual(LyricSyllable(text: "x", begin: 2, end: 2).progress(at: 2.1), 1)
    }

    func testOnlyHeldNotesAreLong() {
        XCTAssertFalse(LyricSyllable(text: "a", begin: 0, end: 0.4).isLongNote)
        XCTAssertFalse(LyricSyllable(text: "a", begin: 0, end: 0.99).isLongNote)
        XCTAssertTrue(LyricSyllable(text: "a", begin: 0, end: 1).isLongNote)
        XCTAssertTrue(LyricSyllable(text: "a", begin: 3, end: 5.5).isLongNote)
    }
}

final class PagingTests: XCTestCase {
    func testNextLinkKeepsTheRequestedLimit() {
        let path = "/v1/me/library/recently-added?limit=25"
        XCTAssertEqual(
            AppleMusicService.carryingLimit("/v1/me/library/recently-added?offset=25", from: path),
            "/v1/me/library/recently-added?offset=25&limit=25"
        )
        XCTAssertEqual(
            AppleMusicService.carryingLimit("/v1/me/library/recently-added?offset=25&limit=25", from: path),
            "/v1/me/library/recently-added?offset=25&limit=25"
        )
        XCTAssertEqual(AppleMusicService.carryingLimit("/v1/x", from: "/v1/x"), "/v1/x")
        XCTAssertEqual(AppleMusicService.carryingLimit("/v1/x", from: "/v1/x?limit=10"), "/v1/x?limit=10")
    }
}

final class QualityBadgeTests: XCTestCase {
    func testBadgePrefersTheRichestFormat() {
        XCTAssertEqual(MediaAttributes(audioTraits: ["lossless", "atmos"]).qualityBadge, "Dolby Atmos")
        XCTAssertEqual(MediaAttributes(audioTraits: ["lossless", "hi-res-lossless"]).qualityBadge, "Hi-Res Lossless")
        XCTAssertEqual(MediaAttributes(audioTraits: ["Lossless"]).qualityBadge, "Lossless")
        XCTAssertNil(MediaAttributes(audioTraits: ["lossy-stereo"]).qualityBadge)
        XCTAssertNil(MediaAttributes().qualityBadge)
    }
}

final class ChartsTests: XCTestCase {
    func testChartShelves() {
        let json = #"""
        {"status":"ok","data":{"results":{
          "songs":[{"chart":"most-played","name":"Top Songs","data":[{"id":"1","type":"songs","attributes":{"name":"A"}}]}],
          "albums":[{"chart":"most-played","name":"Top Albums","data":[{"id":"2","type":"albums","attributes":{"name":"B"}}]}],
          "playlists":[]}}}
        """#
        let shelves = ChartsParser.shelves(from: Data(json.utf8))
        XCTAssertEqual(shelves.map(\.title), ["Top Songs", "Top Albums"])
        XCTAssertEqual(shelves.first?.items.first?.title, "A")
    }

    func testChartFallbackTitleAndGarbage() {
        XCTAssertTrue(ChartsParser.shelves(from: Data("not json".utf8)).isEmpty)
        let json = #"{"results":{"songs":[{"data":[{"id":"1"}]}]}}"#
        XCTAssertEqual(ChartsParser.shelves(from: Data(json.utf8)).first?.title, "Top Songs")
    }
}

final class PairingTests: XCTestCase {
    private func raw(_ text: String) -> Data { Data(text.utf8) }

    func testRequestIsAPostToTheAuthEndpoint() {
        let bytes = PairingRequest.http(host: "192.168.1.9", port: 10767, appName: "Cidrio Remote", scopes: [.playback, .queue])
        let text = String(decoding: bytes, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("POST /api/v2/auth/request HTTP/1.1\r\n"))
        XCTAssertTrue(text.contains("Host: 192.168.1.9:10767\r\n"))
        let body = text.components(separatedBy: "\r\n\r\n").last ?? ""
        XCTAssertTrue(text.contains("Content-Length: \(body.utf8.count)\r\n"))
        let object = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any]
        XCTAssertEqual(object?["app_name"] as? String, "Cidrio Remote")
        XCTAssertEqual(object?["scopes"] as? [String], ["playback", "queue"])
    }

    func testResponseWithContentLength() {
        let text = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 5\r\n\r\nhello"
        let response = HTTPResponseParser.parse(raw(text))
        XCTAssertEqual(response?.status, 200)
        XCTAssertEqual(response?.headers["content-type"], "application/json")
        XCTAssertEqual(response?.body, Data("hello".utf8))
    }

    func testResponseIsNilUntilTheBodyArrives() {
        XCTAssertNil(HTTPResponseParser.parse(raw("HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nhel")))
        XCTAssertNil(HTTPResponseParser.parse(raw("HTTP/1.1 200 OK\r\nContent-Len")))
    }

    func testChunkedResponse() {
        let text = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n"
        XCTAssertEqual(HTTPResponseParser.parse(raw(text))?.body, Data("hello world".utf8))
        let partial = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n"
        XCTAssertNil(HTTPResponseParser.parse(raw(partial)))
    }

    func testBodyWithoutLengthEndsWhenTheConnectionCloses() {
        let text = "HTTP/1.1 200 OK\r\n\r\n{\"a\":1}"
        XCTAssertNil(HTTPResponseParser.parse(raw(text)))
        XCTAssertEqual(HTTPResponseParser.parse(raw(text), connectionClosed: true)?.body, Data("{\"a\":1}".utf8))
    }

    private func response(_ status: Int, _ body: String, headers: [String: String] = [:]) -> RawHTTPResponse {
        RawHTTPResponse(status: status, headers: headers, body: Data(body.utf8))
    }

    func testApprovedReturnsTheToken() {
        let result = PairingInterpreter.interpret(response(200, #"{"data":{"token":"abc123","scopes":["playback","queue"]}}"#))
        XCTAssertEqual(result, .approved(token: "abc123", scopes: ["playback", "queue"]))
    }

    func testApprovedWithoutATokenFails() {
        guard case .failed = PairingInterpreter.interpret(response(200, #"{"data":{}}"#)) else {
            return XCTFail("expected a failure")
        }
    }

    func testDeniedAndTimedOut() {
        XCTAssertEqual(PairingInterpreter.interpret(response(403, #"{"error":{"code":"AUTH_REQUEST_DENIED"}}"#)), .denied)
        XCTAssertEqual(PairingInterpreter.interpret(response(408, #"{"code":"AUTH_REQUEST_TIMEOUT"}"#)), .timedOut)
    }

    func testBusyAndCoolingDownMeanTryLater() {
        XCTAssertEqual(
            PairingInterpreter.interpret(response(429, #"{"error":"RATE_LIMITED"}"#, headers: ["retry-after": "30"])),
            .tryLater(retryAfter: 30)
        )
        XCTAssertEqual(PairingInterpreter.interpret(response(409, "{}")), .tryLater(retryAfter: nil))
    }

    func testOtherErrorsAreReported() {
        XCTAssertEqual(
            PairingInterpreter.interpret(response(500, "not json")),
            .failed("Cider answered with status 500.")
        )
    }
}

final class ResponseCacheTests: XCTestCase {
    func testSavesInMemoryAndOnDisk() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("cidrio-cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let cache = ResponseCache(directory: directory)
        XCTAssertNil(cache.entry(for: "a"))
        cache.store(Data("hello".utf8), for: "a")
        XCTAssertEqual(cache.entry(for: "a")?.data, Data("hello".utf8))

        // A new cache over the same folder finds it once the write has landed.
        let deadline = Date().addingTimeInterval(2)
        var found: ResponseCache.Entry?
        while found == nil, Date() < deadline {
            found = ResponseCache(directory: directory).entry(for: "a")
            if found == nil { Thread.sleep(forTimeInterval: 0.05) }
        }
        XCTAssertEqual(found?.data, Data("hello".utf8))
    }
}

final class AITests: XCTestCase {
    func testSongsAreReadFromFencedAnswers() {
        let text = "Here you go:\n```json\n[{\"title\": \"Maneater\", \"artist\": \"Daryl Hall & John Oates\"}]\n```"
        XCTAssertEqual(AIClient.songs(in: text), [SongIdea(title: "Maneater", artist: "Daryl Hall & John Oates")])
        XCTAssertEqual(AIClient.songs(in: "Sorry, no."), [])
    }

    func testEachServiceAnswerShape() {
        let claude = #"{"content":[{"type":"thinking","thinking":"x"},{"type":"text","text":"A"}]}"#
        let openai = #"{"choices":[{"message":{"content":"B"}}]}"#
        let gemini = #"{"candidates":[{"content":{"parts":[{"text":"C"}]}}]}"#
        XCTAssertEqual(AIClient.text(in: Data(claude.utf8), from: .claude), "A")
        XCTAssertEqual(AIClient.text(in: Data(openai.utf8), from: .openai), "B")
        XCTAssertEqual(AIClient.text(in: Data(gemini.utf8), from: .gemini), "C")
    }

    func testMatcherNeedsTitleAndArtist() {
        let song = AMResource(id: "1", type: "songs", attributes: nil)
        XCTAssertNil(SongMatcher.best(for: SongIdea(title: "Beat It", artist: "Michael Jackson"), in: [song]))
        XCTAssertEqual(SongMatcher.plain("Beat It (Remastered) "), "beatit")
    }
}

final class CiderV2Tests: XCTestCase {
    func testNowPlayingCarriesThePosition() {
        let json = #"{"data":{"nowPlaying":{"name":"Song","artistName":"Artist"},"time":{"currentTime":45.5}}}"#
        let song = CiderV2.nowPlaying(Data(json.utf8))
        XCTAssertEqual(song?.name, "Song")
        XCTAssertEqual(song?.currentPlaybackTime, 45.5)
    }

    func testQueuePageUnwrapsTracks() {
        let json = #"{"data":{"items":[{"track":{"id":"1","type":"songs"}}],"position":0},"meta":{"total":3}}"#
        let page = CiderV2.queuePage(Data(json.utf8))
        XCTAssertEqual(page.items.map(\.id), ["1"])
        XCTAssertEqual(page.total, 3)
    }

    func testAppleMusicPathKeepsItsEncoding() {
        XCTAssertEqual(
            CiderV2.amapiPath("/v1/catalog/au/search?term=a%20b&limit=1"),
            "/api/v2/amapi/raw/v1/catalog/au/search?term=a%20b&limit=1"
        )
    }
}

final class QueueIndexTests: XCTestCase {
    func testKeepsCiderPositionsAndPicksTheNearestCopy() {
        let ids = QueueIndex.v1IDs(Data(#"[{"id":"a"},{"other":1},{"id":"b"},{"id":"a"}]"#.utf8))
        XCTAssertEqual(ids, ["a", "", "b", "a"])
        XCTAssertEqual(QueueIndex.find("a", in: ids, near: 2), 3)
        XCTAssertEqual(QueueIndex.find("zz", in: ids, near: 1), 1)
    }
}
