import XCTest
@testable import SlothCore

// #14: wifi_merged, df_radio, wifi_df. Lines written from the field
// lists in sloth's docs/wiki/jsonl-schema.md.

@MainActor
final class WiFiRadioRecordTests: XCTestCase {

    private func decode(_ line: String) throws -> SlothRecord {
        try JSONDecoder().decode(SlothRecord.self, from: Data(line.utf8))
    }

    func testWiFiMergedDecodes() throws {
        let line = #"{"type":"wifi_merged","ts":1800000000,"key":"02:00:5e:00:7b:01","seen_by":2,"sensor_mask":3,"best_rssi":-50,"best_sensor":1,"channel":6,"freq_mhz":2437,"observations":41,"first_seen":1799999000,"last_seen":1799999990}"#
        guard case .wifiMerged(let m) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(m.key, "02:00:5e:00:7b:01")
        XCTAssertEqual(m.seenBy, 2)
        XCTAssertEqual(m.sensorMask, 3)
        XCTAssertEqual(m.bestSensor, 1)
        XCTAssertEqual(m.freqMHz, 2437)
        XCTAssertEqual(m.observations, 41)
        XCTAssertEqual(m.rssi, -50)
        // 0 is sloth's "none sampled", not a level of 0 dBm.
        XCTAssertNil(WiFiMergedEntry(ts: 1, key: "02:00:5e:00:7b:02", bestRSSI: 0).rssi)
    }

    func testDFRadioDecodesBothPlacements() throws {
        // The sensor radio on a baseline: no bias, no aux counters.
        let r0 = #"{"type":"df_radio","ts":100,"radio":0,"iface":"mon0","role":"sensor","pos_m":0.0,"open":1,"running":1,"noted":900,"noise_dbm":-95}"#
        guard case .dfRadio(let a) = try decode(r0) else { return XCTFail() }
        XCTAssertEqual(a.role, "sensor")
        XCTAssertEqual(a.posM, 0.0)
        XCTAssertNil(a.xM)
        XCTAssertNil(a.biasDB)
        XCTAssertNil(a.frames)
        XCTAssertEqual(a.noiseDBm, -95)

        // A df radio placed in two dimensions, calibrated.
        let r1 = #"{"type":"df_radio","ts":100,"radio":1,"iface":"mon1","role":"df","x_m":1.5,"y_m":-0.5,"open":1,"running":1,"noted":850,"bias_db":2.5,"frames":870,"rejects":20,"retune_failures":1}"#
        guard case .dfRadio(let b) = try decode(r1) else { return XCTFail() }
        XCTAssertEqual(b.id, 1)
        XCTAssertNil(b.posM)
        XCTAssertEqual(b.xM, 1.5)
        XCTAssertEqual(b.yM, -0.5)
        XCTAssertEqual(b.biasDB, 2.5)
        XCTAssertEqual(b.rejects, 20)
        XCTAssertEqual(b.retuneFailures, 1)
    }

    func testWiFiDFDecodesNullLevelsAndOptionalBearing() throws {
        // Three radios, the middle one did not hear it: null in both arrays.
        let lean = #"{"type":"wifi_df","ts":200,"mac":"02:00:5e:00:7b:09","channel":11,"heard_by":2,"quality":"lean","best_radio":2,"best_iface":"mon2","margin_db":7.5,"bearing_deg":135,"bearing_err_deg":30,"rssi":[-61.0,null,-52.5],"level":[-61.0,null,-55.0],"last_seen":199}"#
        guard case .wifiDF(let d) = try decode(lean) else { return XCTFail() }
        XCTAssertEqual(d.quality, "lean")
        XCTAssertEqual(d.bestRadio, 2)
        XCTAssertEqual(d.marginDB, 7.5)
        XCTAssertEqual(d.bearingDeg, 135)
        XCTAssertEqual(d.bearingErrDeg, 30)
        XCTAssertNil(d.alongM)
        XCTAssertEqual(d.rssi, [-61.0, nil, -52.5])
        XCTAssertEqual(d.level, [-61.0, nil, -55.0])

        // On a baseline: along_m, never a bearing.
        let line = #"{"type":"wifi_df","ts":201,"mac":"02:00:5e:00:7b:0a","channel":0,"heard_by":2,"quality":"weak","best_radio":0,"best_iface":"mon0","margin_db":2.0,"along_m":0.75,"rssi":[-70.0,-72.0],"level":[-70.0,-72.0],"last_seen":200}"#
        guard case .wifiDF(let w) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(w.alongM, 0.75)
        XCTAssertNil(w.bearingDeg)
        XCTAssertEqual(w.channel, 0)
    }

    func testStoreKeysTheTables() throws {
        let store = SlothStore()
        store.ingest(.wifiMerged(WiFiMergedEntry(ts: 1, key: "02:00:5e:00:7b:01", observations: 1)))
        store.ingest(.wifiMerged(WiFiMergedEntry(ts: 2, key: "02:00:5e:00:7b:01", observations: 9)))
        store.ingest(.dfRadio(DFRadioEntry(ts: 1, radio: 0, iface: "mon0")))
        store.ingest(.dfRadio(DFRadioEntry(ts: 1, radio: 1, iface: "mon1")))
        store.ingest(.dfRadio(DFRadioEntry(ts: 2, radio: 1, iface: "mon1", biasDB: 3)))
        store.ingest(.wifiDF(WiFiDFEntry(ts: 1, mac: "02:00:5e:00:7b:09", quality: "weak")))
        store.ingest(.wifiDF(WiFiDFEntry(ts: 2, mac: "02:00:5e:00:7b:09", quality: "lean")))
        XCTAssertEqual(store.wifiMerged.count, 1)
        XCTAssertEqual(store.wifiMerged["02:00:5e:00:7b:01"]?.observations, 9)
        XCTAssertEqual(store.dfRadios.count, 2)
        XCTAssertEqual(store.dfRadios[1]?.biasDB, 3)
        XCTAssertEqual(store.wifiDF["02:00:5e:00:7b:09"]?.quality, "lean")
        XCTAssertEqual(store.unknownCount, 0)
    }

    /// No `gone` line exists for these tables, so the store is bounded:
    /// one row over the cap puts the oldest out and keeps the newest.
    func testMergedTableIsBounded() {
        let store = SlothStore()
        for i in 0...SlothStore.wifiMergedCap {
            let key = String(format: "02:00:5e:%02x:%02x:%02x", (i >> 16) & 0xff, (i >> 8) & 0xff, i & 0xff)
            store.ingest(.wifiMerged(WiFiMergedEntry(ts: 1000 + i, key: key)))
        }
        XCTAssertEqual(store.wifiMerged.count, SlothStore.wifiMergedCap)
        XCTAssertNil(store.wifiMerged["02:00:5e:00:00:00"])        // the oldest
        XCTAssertNotNil(store.wifiMerged["02:00:5e:00:00:01"])
        let last = String(format: "02:00:5e:%02x:%02x:%02x", 0, (SlothStore.wifiMergedCap >> 8) & 0xff, SlothStore.wifiMergedCap & 0xff)
        XCTAssertNotNil(store.wifiMerged[last])
    }

    func testRoundTrip() throws {
        let line = #"{"type":"wifi_df","ts":200,"mac":"02:00:5e:00:7b:09","heard_by":2,"quality":"lean","best_radio":1,"margin_db":6.0,"rssi":[-61.0,null,-52.5],"level":[-61.0,null,-55.0],"last_seen":199}"#
        let rec = try decode(line)
        let back = try decode(String(decoding: JSONEncoder().encode(rec), as: UTF8.self))
        XCTAssertEqual(rec, back)
        XCTAssertEqual(rec.typeTag, "wifi_df")
    }
}
