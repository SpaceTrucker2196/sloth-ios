import XCTest
@testable import SlothCore

// #14: wifi_assoc_req and ndp_ra. Lines written from the field lists
// in sloth's docs/wiki/jsonl-schema.md. Addresses are documentation
// ranges (RFC 7042, RFC 3849).

@MainActor
final class WiFiAssocNDPRecordTests: XCTestCase {

    private func decode(_ line: String) throws -> SlothRecord {
        try JSONDecoder().decode(SlothRecord.self, from: Data(line.utf8))
    }

    func testAssocReqDecodes() throws {
        // vendor_ie_hash is a uint32 on the wire: the top value must fit.
        let line = #"{"type":"wifi_assoc_req","ts":1800000000,"bssid":"02:00:5e:00:7b:01","sta_mac":"02:00:5e:00:7b:10","requested_ssid":"lab","is_reassoc":1,"listen_interval":10,"capability_info":4401,"akm_bits":4,"pairwise_bits":16,"requested_mfp":1,"supported_rates":4095,"phy":"Wi-Fi 6","vendor_ie_hash":4294967295,"downgrade_flags":3,"prev_akm_bits":260,"prev_mfp":2,"last_seen":1799999990}"#
        guard case .wifiAssocReq(let a) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(a.bssid, "02:00:5e:00:7b:01")
        XCTAssertEqual(a.staMAC, "02:00:5e:00:7b:10")
        XCTAssertEqual(a.id, "02:00:5e:00:7b:01|02:00:5e:00:7b:10")
        XCTAssertEqual(a.requestedSSID, "lab")
        XCTAssertEqual(a.isReassoc, 1)
        XCTAssertEqual(a.listenInterval, 10)
        XCTAssertEqual(a.capabilityInfo, 4401)
        XCTAssertEqual(a.akmBits, 4)
        XCTAssertEqual(a.pairwiseBits, 16)
        XCTAssertEqual(a.requestedMFP, 1)
        XCTAssertEqual(a.supportedRates, 4095)
        XCTAssertEqual(a.phy, "Wi-Fi 6")
        XCTAssertEqual(a.vendorIEHash, 4294967295)
        XCTAssertEqual(a.downgradeFlags, 3)
        XCTAssertEqual(a.prevAKMBits, 260)
        XCTAssertEqual(a.prevMFP, 2)
        XCTAssertEqual(a.lastSeen, 1799999990)
        XCTAssertTrue(a.isDowngrade)
        XCTAssertFalse(WiFiAssocReqEntry(ts: 1, bssid: "a", staMAC: "b", downgradeFlags: 0).isDowngrade)
        XCTAssertFalse(WiFiAssocReqEntry(ts: 1, bssid: "a", staMAC: "b").isDowngrade)
    }

    func testNDPRADecodesWithAndWithoutSourceMAC() throws {
        let full = #"{"type":"ndp_ra","ts":300,"src_ip":"fe80::1","src_mac":"02:00:5e:00:7b:20","cur_hop_limit":64,"flags":192,"router_lifetime":1800,"first_seen":100,"last_seen":299,"count":17,"prefixes":["2001:db8:1::/64","2001:db8:2::/56"]}"#
        guard case .ndpRA(let r) = try decode(full) else { return XCTFail() }
        XCTAssertEqual(r.srcIP, "fe80::1")
        XCTAssertEqual(r.srcMAC, "02:00:5e:00:7b:20")
        XCTAssertEqual(r.curHopLimit, 64)
        XCTAssertEqual(r.flags, 192)
        XCTAssertEqual(r.routerLifetime, 1800)
        XCTAssertEqual(r.firstSeen, 100)
        XCTAssertEqual(r.lastSeen, 299)
        XCTAssertEqual(r.count, 17)
        XCTAssertEqual(r.prefixes, ["2001:db8:1::/64", "2001:db8:2::/56"])
        XCTAssertTrue(r.isDefaultRouter)

        // No Source Link-Layer Address option: sloth leaves src_mac out.
        // Lifetime 0: it advertises prefixes but is not a default router.
        let bare = #"{"type":"ndp_ra","ts":301,"src_ip":"fe80::2","cur_hop_limit":0,"flags":0,"router_lifetime":0,"first_seen":300,"last_seen":300,"count":1,"prefixes":[]}"#
        guard case .ndpRA(let b) = try decode(bare) else { return XCTFail() }
        XCTAssertNil(b.srcMAC)
        XCTAssertEqual(b.prefixes, [])
        XCTAssertFalse(b.isDefaultRouter)
    }

    func testStoreKeysTheTables() throws {
        let store = SlothStore()
        let ap = "02:00:5e:00:7b:01"
        store.ingest(.wifiAssocReq(WiFiAssocReqEntry(ts: 1, bssid: ap, staMAC: "02:00:5e:00:7b:10", requestedMFP: 2)))
        store.ingest(.wifiAssocReq(WiFiAssocReqEntry(ts: 2, bssid: ap, staMAC: "02:00:5e:00:7b:10", requestedMFP: 0)))
        // The same station at another AP is another row.
        store.ingest(.wifiAssocReq(WiFiAssocReqEntry(ts: 2, bssid: "02:00:5e:00:7b:02", staMAC: "02:00:5e:00:7b:10")))
        store.ingest(.ndpRA(NDPRAEntry(ts: 1, srcIP: "fe80::1", count: 1)))
        store.ingest(.ndpRA(NDPRAEntry(ts: 2, srcIP: "fe80::1", count: 5)))
        store.ingest(.ndpRA(NDPRAEntry(ts: 2, srcIP: "fe80::2", count: 1)))
        XCTAssertEqual(store.wifiAssocReqs.count, 2)
        XCTAssertEqual(store.wifiAssocReqs[WiFiAssocReqEntry.key(bssid: ap, sta: "02:00:5e:00:7b:10")]?.requestedMFP, 0)
        XCTAssertEqual(store.ndpRAs.count, 2)
        XCTAssertEqual(store.ndpRAs["fe80::1"]?.count, 5)
        XCTAssertEqual(store.unknownCount, 0)
    }

    /// No `gone` line exists for these tables, so the store is bounded:
    /// one row over the cap puts the oldest out and keeps the newest.
    func testTablesAreBounded() {
        let store = SlothStore()
        func mac(_ i: Int) -> String { String(format: "02:00:5e:00:%02x:%02x", (i >> 8) & 0xff, i & 0xff) }
        let ap = "02:00:5e:ff:00:01"
        for i in 0...SlothStore.wifiAssocReqCap {
            store.ingest(.wifiAssocReq(WiFiAssocReqEntry(ts: 1000 + i, bssid: ap, staMAC: mac(i))))
        }
        XCTAssertEqual(store.wifiAssocReqs.count, SlothStore.wifiAssocReqCap)
        XCTAssertNil(store.wifiAssocReqs[WiFiAssocReqEntry.key(bssid: ap, sta: mac(0))])
        XCTAssertNotNil(store.wifiAssocReqs[WiFiAssocReqEntry.key(bssid: ap, sta: mac(1))])
        XCTAssertNotNil(store.wifiAssocReqs[WiFiAssocReqEntry.key(bssid: ap, sta: mac(SlothStore.wifiAssocReqCap))])

        for i in 0...SlothStore.ndpRACap {
            store.ingest(.ndpRA(NDPRAEntry(ts: 1000 + i, srcIP: "fe80::\(String(i + 1, radix: 16))")))
        }
        XCTAssertEqual(store.ndpRAs.count, SlothStore.ndpRACap)
        XCTAssertNil(store.ndpRAs["fe80::1"])
        XCTAssertNotNil(store.ndpRAs["fe80::2"])
        XCTAssertNotNil(store.ndpRAs["fe80::\(String(SlothStore.ndpRACap + 1, radix: 16))"])
    }

    func testRoundTrip() throws {
        let lines = [
            #"{"type":"wifi_assoc_req","ts":5,"bssid":"02:00:5e:00:7b:01","sta_mac":"02:00:5e:00:7b:10","requested_ssid":"lab","akm_bits":4,"downgrade_flags":0,"last_seen":4}"#,
            #"{"type":"ndp_ra","ts":6,"src_ip":"fe80::1","router_lifetime":1800,"count":2,"prefixes":["2001:db8:1::/64"]}"#,
        ]
        for (line, tag) in zip(lines, ["wifi_assoc_req", "ndp_ra"]) {
            let rec = try decode(line)
            let back = try decode(String(decoding: JSONEncoder().encode(rec), as: UTF8.self))
            XCTAssertEqual(rec, back)
            XCTAssertEqual(rec.typeTag, tag)
        }
    }
}
