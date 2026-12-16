import Foundation

// The flow and session tables of the sloth-wifi stream (sloth
// docs/wiki/jsonl-schema.md, src/jsonl.c): what the IP capture saw of
// SMB, Kerberos, LDAP, BGP, SSH, RDP, SNMP and MQTT. Each table writes
// its whole contents on its cadence; no `gone` line exists for any of
// them, so the store keeps each by key under a cap.

/// A row the store keeps by `id` and puts out oldest `ts` first.
public protocol TimedRow: Identifiable where ID == String {
    var ts: Int { get }
}

// MARK: - smb_session

/// One SMB conversation, keyed client, server and port (445 or 139). `dialect` is `SMB1` or `SMB2`, sticky to `SMB1` once seen (the `SMB1_USE` alert).
public struct SMBSessionEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let clientIP: String
    public let serverIP: String
    public let serverPort: Int
    public let dialect: String?
    public let firstSeen: Int?
    public let lastSeen: Int?
    public let count: Int?

    public var id: String { clientIP + "|" + serverIP + "|" + String(serverPort) }

    enum CodingKeys: String, CodingKey {
        case type, ts, dialect, count
        case clientIP   = "client_ip"
        case serverIP   = "server_ip"
        case serverPort = "server_port"
        case firstSeen  = "first_seen"
        case lastSeen   = "last_seen"
    }

    public init(ts: Int, clientIP: String, serverIP: String, serverPort: Int, dialect: String? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil, count: Int? = nil) {
        self.type = "smb_session"; self.ts = ts
        self.clientIP = clientIP
        self.serverIP = serverIP
        self.serverPort = serverPort
        self.dialect = dialect
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.count = count
    }
}

// MARK: - kerb_event

/// Kerberos counts per client, keyed `src_ip`. `preauth_failed_count` (KRB-ERROR 24) is the spray signal behind `KERB_PREAUTH_BURST`.
public struct KerbEventEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let asReqCount: Int?
    public let asRepCount: Int?
    public let tgsReqCount: Int?
    public let tgsRepCount: Int?
    public let preauthRequiredCount: Int?
    public let preauthFailedCount: Int?
    public let principalUnknownCount: Int?
    public let errorOtherCount: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case srcIP                 = "src_ip"
        case asReqCount            = "as_req_count"
        case asRepCount            = "as_rep_count"
        case tgsReqCount           = "tgs_req_count"
        case tgsRepCount           = "tgs_rep_count"
        case preauthRequiredCount  = "preauth_required_count"
        case preauthFailedCount    = "preauth_failed_count"
        case principalUnknownCount = "principal_unknown_count"
        case errorOtherCount       = "error_other_count"
        case firstSeen             = "first_seen"
        case lastSeen              = "last_seen"
    }

    public init(ts: Int, srcIP: String, asReqCount: Int? = nil, asRepCount: Int? = nil, tgsReqCount: Int? = nil, tgsRepCount: Int? = nil, preauthRequiredCount: Int? = nil, preauthFailedCount: Int? = nil, principalUnknownCount: Int? = nil, errorOtherCount: Int? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "kerb_event"; self.ts = ts
        self.srcIP = srcIP
        self.asReqCount = asReqCount
        self.asRepCount = asRepCount
        self.tgsReqCount = tgsReqCount
        self.tgsRepCount = tgsRepCount
        self.preauthRequiredCount = preauthRequiredCount
        self.preauthFailedCount = preauthFailedCount
        self.principalUnknownCount = principalUnknownCount
        self.errorOtherCount = errorOtherCount
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - ldap_event

/// LDAP counts per client, keyed `src_ip` (`LDAP_SEARCH_FLOOD`).
public struct LDAPEventEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let bindCount: Int?
    public let bindAnonCount: Int?
    public let searchCount: Int?
    public let searchRefCount: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case srcIP          = "src_ip"
        case bindCount      = "bind_count"
        case bindAnonCount  = "bind_anon_count"
        case searchCount    = "search_count"
        case searchRefCount = "search_ref_count"
        case firstSeen      = "first_seen"
        case lastSeen       = "last_seen"
    }

    public init(ts: Int, srcIP: String, bindCount: Int? = nil, bindAnonCount: Int? = nil, searchCount: Int? = nil, searchRefCount: Int? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "ldap_event"; self.ts = ts
        self.srcIP = srcIP
        self.bindCount = bindCount
        self.bindAnonCount = bindAnonCount
        self.searchCount = searchCount
        self.searchRefCount = searchRefCount
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - bgp_session

/// One BGP peering, keyed by its two ends, which sloth sorts so both directions fold to one row (`BGP_NOTIFICATION_BURST`).
public struct BGPSessionEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let peerA: String
    public let peerB: String
    public let openCount: Int?
    public let updateCount: Int?
    public let notificationCount: Int?
    public let keepaliveCount: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { peerA + "|" + peerB }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case peerA             = "peer_a"
        case peerB             = "peer_b"
        case openCount         = "open_count"
        case updateCount       = "update_count"
        case notificationCount = "notification_count"
        case keepaliveCount    = "keepalive_count"
        case firstSeen         = "first_seen"
        case lastSeen          = "last_seen"
    }

    public init(ts: Int, peerA: String, peerB: String, openCount: Int? = nil, updateCount: Int? = nil, notificationCount: Int? = nil, keepaliveCount: Int? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "bgp_session"; self.ts = ts
        self.peerA = peerA
        self.peerB = peerB
        self.openCount = openCount
        self.updateCount = updateCount
        self.notificationCount = notificationCount
        self.keepaliveCount = keepaliveCount
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - ssh_flow

/// SSH client to server, keyed by both addresses. `banner_count` is one per connection that reached the handshake (`SSH_BRUTE_FORCE`).
public struct SSHFlowEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let dstIP: String
    public let bannerCount: Int?
    public let serverBanner: String?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP + "|" + dstIP }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case srcIP        = "src_ip"
        case dstIP        = "dst_ip"
        case bannerCount  = "banner_count"
        case serverBanner = "server_banner"
        case firstSeen    = "first_seen"
        case lastSeen     = "last_seen"
    }

    public init(ts: Int, srcIP: String, dstIP: String, bannerCount: Int? = nil, serverBanner: String? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "ssh_flow"; self.ts = ts
        self.srcIP = srcIP
        self.dstIP = dstIP
        self.bannerCount = bannerCount
        self.serverBanner = serverBanner
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - rdp_flow

/// RDP client to server, keyed by both addresses. `proto_mask` ORs the requested protocols: 0x01 RDP, 0x02 SSL, 0x04 NLA, 0x08 HYBRID_EX (`RDP_BRUTE_FORCE`).
public struct RDPFlowEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let dstIP: String
    public let connectReqCount: Int?
    public let lastCookie: String?
    public let protoMask: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP + "|" + dstIP }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case srcIP           = "src_ip"
        case dstIP           = "dst_ip"
        case connectReqCount = "connect_req_count"
        case lastCookie      = "last_cookie"
        case protoMask       = "proto_mask"
        case firstSeen       = "first_seen"
        case lastSeen        = "last_seen"
    }

    public init(ts: Int, srcIP: String, dstIP: String, connectReqCount: Int? = nil, lastCookie: String? = nil, protoMask: Int? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "rdp_flow"; self.ts = ts
        self.srcIP = srcIP
        self.dstIP = dstIP
        self.connectReqCount = connectReqCount
        self.lastCookie = lastCookie
        self.protoMask = protoMask
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - snmp_flow

/// SNMP querier to agent, keyed by both addresses. `version` 0 v1, 1 v2c, 3 v3 (`SNMP_COMMUNITY_BRUTE`).
public struct SNMPFlowEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let dstIP: String
    public let version: Int?
    public let getCount: Int?
    public let getnextCount: Int?
    public let getbulkCount: Int?
    public let setCount: Int?
    public let responseCount: Int?
    public let trapCount: Int?
    public let communityCount: Int?
    public let lastCommunity: String?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP + "|" + dstIP }

    enum CodingKeys: String, CodingKey {
        case type, ts, version
        case srcIP          = "src_ip"
        case dstIP          = "dst_ip"
        case getCount       = "get_count"
        case getnextCount   = "getnext_count"
        case getbulkCount   = "getbulk_count"
        case setCount       = "set_count"
        case responseCount  = "response_count"
        case trapCount      = "trap_count"
        case communityCount = "community_count"
        case lastCommunity  = "last_community"
        case firstSeen      = "first_seen"
        case lastSeen       = "last_seen"
    }

    public init(ts: Int, srcIP: String, dstIP: String, version: Int? = nil, getCount: Int? = nil, getnextCount: Int? = nil, getbulkCount: Int? = nil, setCount: Int? = nil, responseCount: Int? = nil, trapCount: Int? = nil, communityCount: Int? = nil, lastCommunity: String? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "snmp_flow"; self.ts = ts
        self.srcIP = srcIP
        self.dstIP = dstIP
        self.version = version
        self.getCount = getCount
        self.getnextCount = getnextCount
        self.getbulkCount = getbulkCount
        self.setCount = setCount
        self.responseCount = responseCount
        self.trapCount = trapCount
        self.communityCount = communityCount
        self.lastCommunity = lastCommunity
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}

// MARK: - mqtt_flow

/// MQTT client to broker, keyed by both addresses (`MQTT_BROKER_BRUTE`).
public struct MQTTFlowEntry: Sendable, Codable, Equatable, TimedRow {
    public let type: String
    public let ts: Int
    public let srcIP: String
    public let dstIP: String
    public let connectCount: Int?
    public let connackFailCount: Int?
    public let subscribeCount: Int?
    public let publishCount: Int?
    public let protoLevel: Int?
    public let lastUsername: String?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { srcIP + "|" + dstIP }

    enum CodingKeys: String, CodingKey {
        case type, ts
        case srcIP            = "src_ip"
        case dstIP            = "dst_ip"
        case connectCount     = "connect_count"
        case connackFailCount = "connack_fail_count"
        case subscribeCount   = "subscribe_count"
        case publishCount     = "publish_count"
        case protoLevel       = "proto_level"
        case lastUsername     = "last_username"
        case firstSeen        = "first_seen"
        case lastSeen         = "last_seen"
    }

    public init(ts: Int, srcIP: String, dstIP: String, connectCount: Int? = nil, connackFailCount: Int? = nil, subscribeCount: Int? = nil, publishCount: Int? = nil, protoLevel: Int? = nil, lastUsername: String? = nil, firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "mqtt_flow"; self.ts = ts
        self.srcIP = srcIP
        self.dstIP = dstIP
        self.connectCount = connectCount
        self.connackFailCount = connackFailCount
        self.subscribeCount = subscribeCount
        self.publishCount = publishCount
        self.protoLevel = protoLevel
        self.lastUsername = lastUsername
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
    }
}
