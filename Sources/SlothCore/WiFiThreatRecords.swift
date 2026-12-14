import Foundation

// The KARMA and handshake-harvest tables of the sloth-wifi stream
// (sloth docs/wiki/jsonl-schema.md, "karma_suspect", "harvest_station",
// "harvest_chain"). Each row is keyed and ends with a `"state":"gone"`
// line that carries the key alone, so every count is optional. Whether
// a row crossed its rule's threshold is the alert's to say, never these
// records': they carry the counts.

// MARK: - karma_suspect

/// One AP on sloth's KARMA table. Keyed `bssid`.
public struct KarmaSuspectEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let bssid: String
    /// `live` or `gone`. Free text so a new state never fails the decode.
    public let state: String
    /// Distinct SSIDs it has beaconed.
    public let ssids: Int?
    public let iePostures: Int?
    public let ieCollapsed: Int?
    /// SSIDs it answered a directed probe for and never beaconed.
    public let forged: Int?
    public let forgeStations: Int?
    public let pnlBest: Int?
    public let lureChain: Int?
    public let score: Int?
    /// Attacker-controlled text: show it as text, never interpret it.
    public let topSSID: String?
    /// sloth's tool attribution, `""` for none.
    public let tool: String?
    public let lastSeen: Int?

    public var id: String { bssid }
    public var isGone: Bool { state == "gone" }

    enum CodingKeys: String, CodingKey {
        case type, ts, bssid, state, ssids, forged, score, tool
        case iePostures    = "ie_postures"
        case ieCollapsed   = "ie_collapsed"
        case forgeStations = "forge_stations"
        case pnlBest       = "pnl_best"
        case lureChain     = "lure_chain"
        case topSSID       = "top_ssid"
        case lastSeen      = "last_seen"
    }

    public init(ts: Int, bssid: String, state: String = "live", ssids: Int? = nil,
                iePostures: Int? = nil, ieCollapsed: Int? = nil, forged: Int? = nil,
                forgeStations: Int? = nil, pnlBest: Int? = nil, lureChain: Int? = nil,
                score: Int? = nil, topSSID: String? = nil, tool: String? = nil,
                lastSeen: Int? = nil) {
        self.type = "karma_suspect"; self.ts = ts
        self.bssid = bssid; self.state = state; self.ssids = ssids
        self.iePostures = iePostures; self.ieCollapsed = ieCollapsed
        self.forged = forged; self.forgeStations = forgeStations
        self.pnlBest = pnlBest; self.lureChain = lureChain; self.score = score
        self.topSSID = topSSID; self.tool = tool; self.lastSeen = lastSeen
    }
}

// MARK: - harvest_station

/// One station that solicited M1s and left them unanswered. Keyed `sta`.
public struct HarvestStationEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let sta: String
    public let state: String
    /// Distinct BSSIDs it sent a (re)association request to.
    public let asked: Int?
    public let m1BSSIDs: Int?
    /// M1s it sent no M2 for.
    public let unanswered: Int?
    public let unansweredKDE: Int?
    public let answered: Int?
    public let dropped: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?
    public let clusterID: Int?
    public let qevict: Int?

    public var id: String { sta }
    public var isGone: Bool { state == "gone" }

    enum CodingKeys: String, CodingKey {
        case type, ts, sta, state, asked, unanswered, answered, dropped, qevict
        case m1BSSIDs      = "m1_bssids"
        case unansweredKDE = "unanswered_kde"
        case firstSeen     = "first_seen"
        case lastSeen      = "last_seen"
        case clusterID     = "cluster_id"
    }

    public init(ts: Int, sta: String, state: String = "live", asked: Int? = nil,
                m1BSSIDs: Int? = nil, unanswered: Int? = nil, unansweredKDE: Int? = nil,
                answered: Int? = nil, dropped: Int? = nil, firstSeen: Int? = nil,
                lastSeen: Int? = nil, clusterID: Int? = nil, qevict: Int? = nil) {
        self.type = "harvest_station"; self.ts = ts
        self.sta = sta; self.state = state; self.asked = asked
        self.m1BSSIDs = m1BSSIDs; self.unanswered = unanswered
        self.unansweredKDE = unansweredKDE; self.answered = answered
        self.dropped = dropped; self.firstSeen = firstSeen; self.lastSeen = lastSeen
        self.clusterID = clusterID; self.qevict = qevict
    }
}

// MARK: - harvest_chain

/// One BSSID whose claimed deauthentications were followed by a
/// victim's fresh handshake. Keyed `bssid`.
public struct HarvestChainEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let bssid: String
    public let state: String
    /// Distinct stations knocked off and captured reconnecting.
    public let victims: Int?
    public let disconnects: Int?
    public let dropped: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?
    public let clusterID: Int?
    public let qevict: Int?

    public var id: String { bssid }
    public var isGone: Bool { state == "gone" }

    enum CodingKeys: String, CodingKey {
        case type, ts, bssid, state, victims, disconnects, dropped, qevict
        case firstSeen = "first_seen"
        case lastSeen  = "last_seen"
        case clusterID = "cluster_id"
    }

    public init(ts: Int, bssid: String, state: String = "live", victims: Int? = nil,
                disconnects: Int? = nil, dropped: Int? = nil, firstSeen: Int? = nil,
                lastSeen: Int? = nil, clusterID: Int? = nil, qevict: Int? = nil) {
        self.type = "harvest_chain"; self.ts = ts
        self.bssid = bssid; self.state = state; self.victims = victims
        self.disconnects = disconnects; self.dropped = dropped
        self.firstSeen = firstSeen; self.lastSeen = lastSeen
        self.clusterID = clusterID; self.qevict = qevict
    }
}
