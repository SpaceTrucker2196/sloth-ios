import XCTest
@testable import SlothCore

// #14: karma_suspect, harvest_station, harvest_chain. The lines are the
// examples in sloth's docs/wiki/jsonl-schema.md, written out here.

@MainActor
final class WiFiThreatRecordTests: XCTestCase {

    private func decode(_ line: String) throws -> SlothRecord {
        try JSONDecoder().decode(SlothRecord.self, from: Data(line.utf8))
    }

    private let karma = #"{"type":"karma_suspect","ts":1800000000,"bssid":"02:11:22:33:44:55","state":"live","ssids":1,"ie_postures":1,"ie_collapsed":0,"forged":3,"forge_stations":2,"pnl_best":2,"lure_chain":1,"score":4,"top_ssid":"Cafe","tool":"airbase-ng","last_seen":1799999990}"#
    private let station = #"{"type":"harvest_station","ts":1800000000,"sta":"02:aa:00:00:00:01","state":"live","asked":5,"m1_bssids":4,"unanswered":4,"unanswered_kde":3,"answered":0,"dropped":0,"first_seen":1799999000,"last_seen":1799999900,"cluster_id":7,"qevict":1}"#
    private let chain = #"{"type":"harvest_chain","ts":1800000000,"bssid":"0a:bb:00:00:00:09","state":"live","victims":2,"disconnects":6,"dropped":0,"first_seen":1799999500,"last_seen":1799999800,"cluster_id":9,"qevict":1}"#

    func testKarmaSuspectDecodes() throws {
        guard case .karmaSuspect(let k) = try decode(karma) else { return XCTFail() }
        XCTAssertEqual(k.bssid, "02:11:22:33:44:55")
        XCTAssertEqual(k.forged, 3)
        XCTAssertEqual(k.forgeStations, 2)
        XCTAssertEqual(k.iePostures, 1)
        XCTAssertEqual(k.ieCollapsed, 0)
        XCTAssertEqual(k.pnlBest, 2)
        XCTAssertEqual(k.lureChain, 1)
        XCTAssertEqual(k.score, 4)
        XCTAssertEqual(k.topSSID, "Cafe")
        XCTAssertEqual(k.tool, "airbase-ng")
        XCTAssertEqual(k.lastSeen, 1799999990)
        XCTAssertFalse(k.isGone)
    }

    func testHarvestRecordsDecode() throws {
        guard case .harvestStation(let s) = try decode(station) else { return XCTFail() }
        XCTAssertEqual(s.sta, "02:aa:00:00:00:01")
        XCTAssertEqual(s.asked, 5)
        XCTAssertEqual(s.m1BSSIDs, 4)
        XCTAssertEqual(s.unanswered, 4)
        XCTAssertEqual(s.unansweredKDE, 3)
        XCTAssertEqual(s.answered, 0)
        XCTAssertEqual(s.firstSeen, 1799999000)
        XCTAssertEqual(s.clusterID, 7)
        XCTAssertEqual(s.qevict, 1)

        guard case .harvestChain(let c) = try decode(chain) else { return XCTFail() }
        XCTAssertEqual(c.bssid, "0a:bb:00:00:00:09")
        XCTAssertEqual(c.victims, 2)
        XCTAssertEqual(c.disconnects, 6)
        XCTAssertEqual(c.lastSeen, 1799999800)
        XCTAssertEqual(c.clusterID, 9)
    }

    /// A `gone` line carries the key and nothing else. It must decode
    /// (not `.malformed`) and take the row out of the store.
    func testGoneLineDecodesAndRemovesTheRow() throws {
        let store = SlothStore()
        store.ingest(try decode(karma))
        store.ingest(try decode(station))
        store.ingest(try decode(chain))
        XCTAssertEqual(store.karmaSuspects["02:11:22:33:44:55"]?.score, 4)
        XCTAssertEqual(store.harvestStations["02:aa:00:00:00:01"]?.unanswered, 4)
        XCTAssertEqual(store.harvestChains["0a:bb:00:00:00:09"]?.victims, 2)
        XCTAssertEqual(store.unknownCount, 0)

        let gone = try decode(#"{"type":"karma_suspect","ts":1800000060,"bssid":"02:11:22:33:44:55","state":"gone"}"#)
        guard case .karmaSuspect(let g) = gone else { return XCTFail() }
        XCTAssertTrue(g.isGone)
        XCTAssertNil(g.score)
        store.ingest(gone)
        store.ingest(try decode(#"{"type":"harvest_station","ts":1800000060,"sta":"02:aa:00:00:00:01","state":"gone"}"#))
        store.ingest(try decode(#"{"type":"harvest_chain","ts":1800000060,"bssid":"0a:bb:00:00:00:09","state":"gone"}"#))
        XCTAssertTrue(store.karmaSuspects.isEmpty)
        XCTAssertTrue(store.harvestStations.isEmpty)
        XCTAssertTrue(store.harvestChains.isEmpty)
        XCTAssertEqual(store.malformedCount, 0)
    }

    /// A newer line for the same key replaces the row; another key adds one.
    func testRowsAreKeyed() throws {
        let store = SlothStore()
        store.ingest(.karmaSuspect(KarmaSuspectEntry(ts: 1, bssid: "02:00:00:00:53:01", score: 2)))
        store.ingest(.karmaSuspect(KarmaSuspectEntry(ts: 2, bssid: "02:00:00:00:53:01", score: 5)))
        store.ingest(.karmaSuspect(KarmaSuspectEntry(ts: 2, bssid: "02:00:00:00:53:02", score: 1)))
        XCTAssertEqual(store.karmaSuspects.count, 2)
        XCTAssertEqual(store.karmaSuspects["02:00:00:00:53:01"]?.score, 5)
    }

    func testRoundTripKeepsTheWireNames() throws {
        let rec = try decode(station)
        let back = try decode(String(decoding: JSONEncoder().encode(rec), as: UTF8.self))
        XCTAssertEqual(rec, back)
        XCTAssertEqual(rec.typeTag, "harvest_station")
    }
}
