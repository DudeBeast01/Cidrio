import XCTest
@testable import JackdawKit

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
        XCTAssertEqual(lyrics?.currentLineIndex(at: 4), 1)
        XCTAssertNil(lyrics?.currentLineIndex(at: 0))
    }

    func testWordProgress() {
        let word = LyricWord(text: "Hi", begin: 10, end: 12)
        XCTAssertEqual(word.sungProgress(at: 9), 0)
        XCTAssertEqual(word.sungProgress(at: 11), 0.5, accuracy: 0.001)
        XCTAssertEqual(word.sungProgress(at: 12), 1)
        XCTAssertEqual(word.sungProgress(at: 30), 1)
        // Zero-length words are either not started or done, never NaN.
        XCTAssertEqual(LyricWord(text: "x", begin: 5, end: 5).sungProgress(at: 4.9), 0)
        XCTAssertEqual(LyricWord(text: "x", begin: 5, end: 5).sungProgress(at: 5), 1)
    }

    func testWordSyncedWithBackgroundVocalsSkipped() {
        let ttml = #"""
        <tt xmlns:ttm="x"><body><div><p begin="0:01.000" end="0:03.000"><span begin="0:01.000" end="0:01.500">Hello</span> <span begin="0:01.500" end="0:02.000">world</span><span ttm:role="x-bg"><span begin="0:02.000" end="0:02.500">(ooh)</span></span></p></div></body></tt>
        """#
        let lyrics = TTMLParser.parse(ttml)
        XCTAssertEqual(lyrics?.lines.first?.text, "Hello world")
        XCTAssertEqual(lyrics?.lines.first?.words.count, 2)
        XCTAssertEqual(lyrics?.isWordSynced, true)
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
