import Foundation

// The multi-radio records of the sloth-wifi stream (sloth
// docs/wiki/jsonl-schema.md): `wifi_merged`, the entity-keyed merge of
// several monitor radios, and the direction-finding table, `df_radio`
// and `wifi_df` (only with `--df-iface`).

// MARK: - wifi_merged

/// One AP or station as several monitor radios heard it. Keyed `key`.
public struct WiFiMergedEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    /// AP BSSID or station MAC.
    public let key: String
    /// Distinct radios that heard it.
    public let seenBy: Int?
    /// Bit *i* is sensor id *i*.
    public let sensorMask: Int?
    /// dBm; 0 means none sampled.
    public let bestRSSI: Int?
    /// Radio id that heard it strongest; -1 none.
    public let bestSensor: Int?
    public let channel: Int?
    public let freqMHz: Int?
    public let observations: Int?
    public let firstSeen: Int?
    public let lastSeen: Int?

    public var id: String { key }
    /// sloth writes 0 for "no signal sampled", which is not a level.
    public var rssi: Int? { (bestRSSI ?? 0) == 0 ? nil : bestRSSI }

    enum CodingKeys: String, CodingKey {
        case type, ts, key, channel, observations
        case seenBy     = "seen_by"
        case sensorMask = "sensor_mask"
        case bestRSSI   = "best_rssi"
        case bestSensor = "best_sensor"
        case freqMHz    = "freq_mhz"
        case firstSeen  = "first_seen"
        case lastSeen   = "last_seen"
    }

    public init(ts: Int, key: String, seenBy: Int? = nil, sensorMask: Int? = nil,
                bestRSSI: Int? = nil, bestSensor: Int? = nil, channel: Int? = nil,
                freqMHz: Int? = nil, observations: Int? = nil,
                firstSeen: Int? = nil, lastSeen: Int? = nil) {
        self.type = "wifi_merged"; self.ts = ts; self.key = key
        self.seenBy = seenBy; self.sensorMask = sensorMask
        self.bestRSSI = bestRSSI; self.bestSensor = bestSensor
        self.channel = channel; self.freqMHz = freqMHz
        self.observations = observations
        self.firstSeen = firstSeen; self.lastSeen = lastSeen
    }
}

// MARK: - df_radio

/// One radio of the direction-finding table. Keyed `radio`; 0 is the
/// sensor radio.
public struct DFRadioEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let radio: Int
    public let iface: String?
    /// `sensor` or `df`.
    public let role: String?
    /// Metres along the baseline; never with `xM` / `yM`.
    public let posM: Double?
    /// Metres east and north.
    public let xM: Double?
    public let yM: Double?
    public let open: Int?
    public let running: Int?
    /// Frames that reached the table.
    public let noted: Int?
    /// dB it reads above radio 0, once measured.
    public let biasDB: Double?
    public let frames: Int?
    public let rejects: Int?
    public let retuneFailures: Int?
    public let noiseDBm: Int?

    public var id: Int { radio }

    enum CodingKeys: String, CodingKey {
        case type, ts, radio, iface, role, open, running, noted, frames, rejects
        case posM           = "pos_m"
        case xM             = "x_m"
        case yM             = "y_m"
        case biasDB         = "bias_db"
        case retuneFailures = "retune_failures"
        case noiseDBm       = "noise_dbm"
    }

    public init(ts: Int, radio: Int, iface: String? = nil, role: String? = nil,
                posM: Double? = nil, xM: Double? = nil, yM: Double? = nil,
                open: Int? = nil, running: Int? = nil, noted: Int? = nil,
                biasDB: Double? = nil, frames: Int? = nil, rejects: Int? = nil,
                retuneFailures: Int? = nil, noiseDBm: Int? = nil) {
        self.type = "df_radio"; self.ts = ts; self.radio = radio
        self.iface = iface; self.role = role
        self.posM = posM; self.xM = xM; self.yM = yM
        self.open = open; self.running = running; self.noted = noted
        self.biasDB = biasDB; self.frames = frames; self.rejects = rejects
        self.retuneFailures = retuneFailures; self.noiseDBm = noiseDBm
    }
}

// MARK: - wifi_df

/// One transmitter two or more radios hold a fresh level for. Keyed
/// `mac`. Not a fix: the levels say nothing of range, and the bearing
/// is a lean in 45 degree steps.
public struct WiFiDFEntry: Sendable, Codable, Equatable, Identifiable {
    public let type: String
    public let ts: Int
    public let mac: String
    /// Of its newest frame; 0 unknown.
    public let channel: Int?
    public let heardBy: Int?
    /// `lean` or `weak`. Free text so a new word never fails the decode.
    public let quality: String?
    /// Index into the `df_radio` lines.
    public let bestRadio: Int?
    public let bestIface: String?
    public let marginDB: Double?
    public let alongM: Double?
    public let bearingDeg: Int?
    public let bearingErrDeg: Int?
    /// In `df_radio` order; nil where the radio did not hear it.
    public let rssi: [Double?]?
    /// `rssi` less each radio's bias.
    public let level: [Double?]?
    public let lastSeen: Int?

    public var id: String { mac }

    enum CodingKeys: String, CodingKey {
        case type, ts, mac, channel, quality, rssi, level
        case heardBy       = "heard_by"
        case bestRadio     = "best_radio"
        case bestIface     = "best_iface"
        case marginDB      = "margin_db"
        case alongM        = "along_m"
        case bearingDeg    = "bearing_deg"
        case bearingErrDeg = "bearing_err_deg"
        case lastSeen      = "last_seen"
    }

    public init(ts: Int, mac: String, channel: Int? = nil, heardBy: Int? = nil,
                quality: String? = nil, bestRadio: Int? = nil, bestIface: String? = nil,
                marginDB: Double? = nil, alongM: Double? = nil,
                bearingDeg: Int? = nil, bearingErrDeg: Int? = nil,
                rssi: [Double?]? = nil, level: [Double?]? = nil, lastSeen: Int? = nil) {
        self.type = "wifi_df"; self.ts = ts; self.mac = mac
        self.channel = channel; self.heardBy = heardBy; self.quality = quality
        self.bestRadio = bestRadio; self.bestIface = bestIface
        self.marginDB = marginDB; self.alongM = alongM
        self.bearingDeg = bearingDeg; self.bearingErrDeg = bearingErrDeg
        self.rssi = rssi; self.level = level; self.lastSeen = lastSeen
    }
}
