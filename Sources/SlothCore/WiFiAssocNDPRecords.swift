import Foundation

// Two tables of the sloth-wifi stream (sloth docs/wiki/jsonl-schema.md):
// `wifi_assoc_req`, what a client asked an AP for, and `ndp_ra`, the
// IPv6 Router Advertisements heard on the joined network.

// MARK: - wifi_assoc_req

/// One client's (re)association request to one AP. Keyed `bssid` +
/// `sta_mac`. The ask, not the grant: a row exists with no association.
public struct WiFiAssocReqEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let bssid: String
    public let staMAC: String
    public let requestedSSID: String?
    public let isReassoc: Int?
    public let listenInterval: Int?
    public let capabilityInfo: Int?
    /// 00-0F-AC suite-type bitmaps (sloth's `RSN_AKM_*`).
    public let akmBits: Int?
    public let pairwiseBits: Int?
    /// 0 none, 1 capable, 2 required.
    public let requestedMFP: Int?
    public let supportedRates: Int?
    public let phy: String?
    public let vendorIEHash: Int?
    /// sloth's `ASSOC_DG_*` bits; 0 means no downgrade seen.
    public let downgradeFlags: Int?
    public let prevAKMBits: Int?
    public let prevMFP: Int?
    public let lastSeen: Int?

    public var id: String { Self.key(bssid: bssid, sta: staMAC) }
    public var isDowngrade: Bool { (downgradeFlags ?? 0) != 0 }

    public static func key(bssid: String, sta: String) -> String { bssid + "|" + sta }

    enum CodingKeys: String, CodingKey {
        case type, ts, bssid, phy
        case staMAC         = "sta_mac"
        case requestedSSID  = "requested_ssid"
        case isReassoc      = "is_reassoc"
        case listenInterval = "listen_interval"
        case capabilityInfo = "capability_info"
        case akmBits        = "akm_bits"
        case pairwiseBits   = "pairwise_bits"
        case requestedMFP   = "requested_mfp"
        case supportedRates = "supported_rates"
        case vendorIEHash   = "vendor_ie_hash"
        case downgradeFlags = "downgrade_flags"
        case prevAKMBits    = "prev_akm_bits"
        case prevMFP        = "prev_mfp"
        case lastSeen       = "last_seen"
    }

    public init(ts: Int, bssid: String, staMAC: String, requestedSSID: String? = nil,
                isReassoc: Int? = nil, listenInterval: Int? = nil,
                capabilityInfo: Int? = nil, akmBits: Int? = nil,
                pairwiseBits: Int? = nil, requestedMFP: Int? = nil,
                supportedRates: Int? = nil, phy: String? = nil,
                vendorIEHash: Int? = nil, downgradeFlags: Int? = nil,
                prevAKMBits: Int? = nil, prevMFP: Int? = nil, lastSeen: Int? = nil) {
        self.type = "wifi_assoc_req"; self.ts = ts
        self.bssid = bssid; self.staMAC = staMAC
        self.requestedSSID = requestedSSID; self.isReassoc = isReassoc
        self.listenInterval = listenInterval; self.capabilityInfo = capabilityInfo
        self.akmBits = akmBits; self.pairwiseBits = pairwiseBits
        self.requestedMFP = requestedMFP; self.supportedRates = supportedRates
        self.phy = phy; self.vendorIEHash = vendorIEHash
        self.downgradeFlags = downgradeFlags
        self.prevAKMBits = prevAKMBits; self.prevMFP = prevMFP
        self.lastSeen = lastSeen
    }
}

// MARK: - ndp_ra

/// One router as its Router Advertisements describe it. Keyed `src_ip`.
public struct NDPRAEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    /// IPv6 source, usually link-local.
    public let srcIP: String
    /// Only when the RA carried a Source Link-Layer Address option.
    public let srcMAC: String?
    public let curHopLimit: Int?
    public let flags: Int?
    /// Seconds; 0 means "not a default router".
    public let routerLifetime: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?
    public let count: Int?
    /// Each `addr/len`.
    public let prefixes: [String]?

    public var id: String { srcIP }
    public var isDefaultRouter: Bool { (routerLifetime ?? 0) > 0 }

    enum CodingKeys: String, CodingKey {
        case type, ts, flags, count, prefixes
        case srcIP          = "src_ip"
        case srcMAC         = "src_mac"
        case curHopLimit    = "cur_hop_limit"
        case routerLifetime = "router_lifetime"
        case firstSeen      = "first_seen"
        case lastSeen       = "last_seen"
    }

    public init(ts: Int, srcIP: String, srcMAC: String? = nil, curHopLimit: Int? = nil,
                flags: Int? = nil, routerLifetime: Int? = nil, firstSeen: Int? = nil,
                lastSeen: Int? = nil, count: Int? = nil, prefixes: [String]? = nil) {
        self.type = "ndp_ra"; self.ts = ts; self.srcIP = srcIP; self.srcMAC = srcMAC
        self.curHopLimit = curHopLimit; self.flags = flags
        self.routerLifetime = routerLifetime
        self.firstSeen = firstSeen; self.lastSeen = lastSeen
        self.count = count; self.prefixes = prefixes
    }
}
