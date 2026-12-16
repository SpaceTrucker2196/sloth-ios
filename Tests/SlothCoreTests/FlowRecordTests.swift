import XCTest
@testable import SlothCore

// #14: the flow and session records. Each line is written from the
// field list in sloth's src/jsonl.c (jsonl_emit_smb_sessions and the
// seven writers after it), not from this decoder. Addresses are
// documentation ranges (RFC 5737, RFC 3849).

@MainActor
final class FlowRecordTests: XCTestCase {

    private func decode(_ line: String) throws -> SlothRecord {
        try JSONDecoder().decode(SlothRecord.self, from: Data(line.utf8))
    }

    func testSMBSession() throws {
        let line = #"{"type":"smb_session","ts":1800000000,"client_ip":"192.0.2.10","server_ip":"192.0.2.20","server_port":445,"dialect":"SMB1","first_seen":1799999000,"last_seen":1799999990,"count":7}"#
        guard case .smbSession(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.clientIP, "192.0.2.10")
        XCTAssertEqual(e.serverIP, "192.0.2.20")
        XCTAssertEqual(e.serverPort, 445)
        XCTAssertEqual(e.dialect, "SMB1")
        XCTAssertEqual(e.firstSeen, 1799999000)
        XCTAssertEqual(e.lastSeen, 1799999990)
        XCTAssertEqual(e.count, 7)
        XCTAssertEqual(e.id, "192.0.2.10|192.0.2.20|445")
    }

    func testKerbEvent() throws {
        let line = #"{"type":"kerb_event","ts":10,"src_ip":"2001:db8::5","as_req_count":1,"as_rep_count":2,"tgs_req_count":3,"tgs_rep_count":4,"preauth_required_count":5,"preauth_failed_count":6,"principal_unknown_count":7,"error_other_count":8,"first_seen":9,"last_seen":10}"#
        guard case .kerbEvent(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.srcIP, "2001:db8::5")
        XCTAssertEqual([e.asReqCount, e.asRepCount, e.tgsReqCount, e.tgsRepCount,
                        e.preauthRequiredCount, e.preauthFailedCount,
                        e.principalUnknownCount, e.errorOtherCount, e.firstSeen, e.lastSeen],
                       [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
        XCTAssertEqual(e.id, "2001:db8::5")
    }

    func testLDAPEvent() throws {
        let line = #"{"type":"ldap_event","ts":10,"src_ip":"192.0.2.11","bind_count":4,"bind_anon_count":1,"search_count":900,"search_ref_count":3,"first_seen":5,"last_seen":9}"#
        guard case .ldapEvent(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.srcIP, "192.0.2.11")
        XCTAssertEqual([e.bindCount, e.bindAnonCount, e.searchCount, e.searchRefCount, e.firstSeen, e.lastSeen],
                       [4, 1, 900, 3, 5, 9])
    }

    func testBGPSession() throws {
        let line = #"{"type":"bgp_session","ts":10,"peer_a":"192.0.2.1","peer_b":"198.51.100.1","open_count":2,"update_count":40,"notification_count":6,"keepalive_count":300,"first_seen":1,"last_seen":9}"#
        guard case .bgpSession(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.peerA, "192.0.2.1")
        XCTAssertEqual(e.peerB, "198.51.100.1")
        XCTAssertEqual([e.openCount, e.updateCount, e.notificationCount, e.keepaliveCount, e.firstSeen, e.lastSeen],
                       [2, 40, 6, 300, 1, 9])
        XCTAssertEqual(e.id, "192.0.2.1|198.51.100.1")
    }

    func testSSHFlow() throws {
        let line = #"{"type":"ssh_flow","ts":10,"src_ip":"192.0.2.30","dst_ip":"192.0.2.40","banner_count":31,"server_banner":"SSH-2.0-OpenSSH_9.6","first_seen":2,"last_seen":8}"#
        guard case .sshFlow(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.srcIP, "192.0.2.30")
        XCTAssertEqual(e.dstIP, "192.0.2.40")
        XCTAssertEqual(e.bannerCount, 31)
        XCTAssertEqual(e.serverBanner, "SSH-2.0-OpenSSH_9.6")
        XCTAssertEqual(e.firstSeen, 2)
        XCTAssertEqual(e.lastSeen, 8)
        XCTAssertEqual(e.id, "192.0.2.30|192.0.2.40")
    }

    func testRDPFlow() throws {
        let line = #"{"type":"rdp_flow","ts":10,"src_ip":"192.0.2.30","dst_ip":"192.0.2.41","connect_req_count":12,"last_cookie":"admin","proto_mask":11,"first_seen":2,"last_seen":8}"#
        guard case .rdpFlow(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.dstIP, "192.0.2.41")
        XCTAssertEqual(e.connectReqCount, 12)
        XCTAssertEqual(e.lastCookie, "admin")
        XCTAssertEqual(e.protoMask, 11)
    }

    func testSNMPFlow() throws {
        let line = #"{"type":"snmp_flow","ts":10,"src_ip":"192.0.2.30","dst_ip":"192.0.2.42","version":1,"get_count":1,"getnext_count":2,"getbulk_count":3,"set_count":4,"response_count":5,"trap_count":6,"community_count":8,"last_community":"public","first_seen":7,"last_seen":9}"#
        guard case .snmpFlow(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual([e.version, e.getCount, e.getnextCount, e.getbulkCount, e.setCount,
                        e.responseCount, e.trapCount, e.communityCount, e.firstSeen, e.lastSeen],
                       [1, 1, 2, 3, 4, 5, 6, 8, 7, 9])
        XCTAssertEqual(e.lastCommunity, "public")
    }

    func testMQTTFlow() throws {
        let line = #"{"type":"mqtt_flow","ts":10,"src_ip":"192.0.2.30","dst_ip":"192.0.2.43","connect_count":10,"connack_fail_count":5,"subscribe_count":1,"publish_count":2,"proto_level":5,"last_username":"sensor","first_seen":3,"last_seen":9}"#
        guard case .mqttFlow(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual([e.connectCount, e.connackFailCount, e.subscribeCount, e.publishCount,
                        e.protoLevel, e.firstSeen, e.lastSeen],
                       [10, 5, 1, 2, 5, 3, 9])
        XCTAssertEqual(e.lastUsername, "sensor")
    }

    /// sloth writes an empty string for a banner, cookie, community or
    /// user name it did not see; the field is still there.
    func testEmptyStringsDecode() throws {
        let line = #"{"type":"ssh_flow","ts":10,"src_ip":"192.0.2.30","dst_ip":"192.0.2.40","banner_count":0,"server_banner":"","first_seen":2,"last_seen":2}"#
        guard case .sshFlow(let e) = try decode(line) else { return XCTFail() }
        XCTAssertEqual(e.serverBanner, "")
    }

    func testStoreKeysTheTables() {
        let store = SlothStore()
        store.ingest(.sshFlow(SSHFlowEntry(ts: 1, srcIP: "192.0.2.30", dstIP: "192.0.2.40", bannerCount: 1)))
        store.ingest(.sshFlow(SSHFlowEntry(ts: 2, srcIP: "192.0.2.30", dstIP: "192.0.2.40", bannerCount: 9)))
        store.ingest(.sshFlow(SSHFlowEntry(ts: 2, srcIP: "192.0.2.31", dstIP: "192.0.2.40")))
        store.ingest(.smbSession(SMBSessionEntry(ts: 1, clientIP: "192.0.2.10", serverIP: "192.0.2.20", serverPort: 445)))
        store.ingest(.smbSession(SMBSessionEntry(ts: 1, clientIP: "192.0.2.10", serverIP: "192.0.2.20", serverPort: 139)))
        store.ingest(.kerbEvent(KerbEventEntry(ts: 1, srcIP: "192.0.2.10")))
        store.ingest(.ldapEvent(LDAPEventEntry(ts: 1, srcIP: "192.0.2.10")))
        store.ingest(.bgpSession(BGPSessionEntry(ts: 1, peerA: "192.0.2.1", peerB: "192.0.2.2")))
        store.ingest(.rdpFlow(RDPFlowEntry(ts: 1, srcIP: "192.0.2.30", dstIP: "192.0.2.41")))
        store.ingest(.snmpFlow(SNMPFlowEntry(ts: 1, srcIP: "192.0.2.30", dstIP: "192.0.2.42")))
        store.ingest(.mqttFlow(MQTTFlowEntry(ts: 1, srcIP: "192.0.2.30", dstIP: "192.0.2.43")))
        XCTAssertEqual(store.sshFlows.count, 2)
        XCTAssertEqual(store.sshFlows["192.0.2.30|192.0.2.40"]?.bannerCount, 9)
        XCTAssertEqual(store.smbSessions.count, 2)
        XCTAssertEqual(store.kerbEvents.count, 1)
        XCTAssertEqual(store.ldapEvents.count, 1)
        XCTAssertEqual(store.bgpSessions.count, 1)
        XCTAssertEqual(store.rdpFlows.count, 1)
        XCTAssertEqual(store.snmpFlows.count, 1)
        XCTAssertEqual(store.mqttFlows.count, 1)
        XCTAssertEqual(store.unknownCount, 0)
    }

    /// One row over the cap puts the oldest out and keeps the newest.
    func testTablesAreBounded() {
        let store = SlothStore()
        func ip(_ i: Int) -> String { "2001:db8::\(String(i + 1, radix: 16))" }
        for i in 0...SlothStore.flowCap {
            store.ingest(.mqttFlow(MQTTFlowEntry(ts: 1000 + i, srcIP: ip(i), dstIP: "192.0.2.43")))
        }
        XCTAssertEqual(store.mqttFlows.count, SlothStore.flowCap)
        XCTAssertNil(store.mqttFlows[ip(0) + "|192.0.2.43"])
        XCTAssertNotNil(store.mqttFlows[ip(1) + "|192.0.2.43"])
        XCTAssertNotNil(store.mqttFlows[ip(SlothStore.flowCap) + "|192.0.2.43"])
    }

    func testRoundTrip() throws {
        let lines = [
            (#"{"type":"smb_session","ts":5,"client_ip":"192.0.2.10","server_ip":"192.0.2.20","server_port":139,"dialect":"SMB2","first_seen":1,"last_seen":4,"count":2}"#, "smb_session"),
            (#"{"type":"kerb_event","ts":5,"src_ip":"192.0.2.10","preauth_failed_count":3}"#, "kerb_event"),
            (#"{"type":"ldap_event","ts":5,"src_ip":"192.0.2.10","search_count":1}"#, "ldap_event"),
            (#"{"type":"bgp_session","ts":5,"peer_a":"192.0.2.1","peer_b":"192.0.2.2","open_count":1}"#, "bgp_session"),
            (#"{"type":"ssh_flow","ts":5,"src_ip":"192.0.2.30","dst_ip":"192.0.2.40","banner_count":1}"#, "ssh_flow"),
            (#"{"type":"rdp_flow","ts":5,"src_ip":"192.0.2.30","dst_ip":"192.0.2.41","proto_mask":4}"#, "rdp_flow"),
            (#"{"type":"snmp_flow","ts":5,"src_ip":"192.0.2.30","dst_ip":"192.0.2.42","version":3}"#, "snmp_flow"),
            (#"{"type":"mqtt_flow","ts":5,"src_ip":"192.0.2.30","dst_ip":"192.0.2.43","proto_level":4}"#, "mqtt_flow"),
        ]
        for (line, tag) in lines {
            let rec = try decode(line)
            let back = try decode(String(decoding: JSONEncoder().encode(rec), as: UTF8.self))
            XCTAssertEqual(rec, back)
            XCTAssertEqual(rec.typeTag, tag)
        }
    }
}
