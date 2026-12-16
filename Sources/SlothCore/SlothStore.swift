// SlothStore — single source of truth for everything that came off
// the sloth `--data-socket` wire.
//
// Views observe `SlothStore` via `@Environment(SlothStore.self)`;
// they do not own data and never call back into `SlothClient`
// directly. The store owns:
//
//   * one fixed-size ring per known record type (caps in `RingSizes`)
//   * a derived `alerts` collection keyed by alert `key`, sorted
//     newest-first by `lastSeen`
//   * the cross-panel `AlertHotIndex` (promotion-only IP → severity)
//   * a connection lifecycle for the active client task
//
// Strict-concurrency: the store is `@MainActor` isolated. `ingest(_:)`
// is intended to be called from a `Task` consuming a
// `SlothClient.records(for:)` stream — see `ingest(stream:)`.

import Foundation
import Observation

@MainActor
@Observable
public final class SlothStore {

    public enum ConnectionState: Sendable, Equatable {
        case idle
        case connecting
        case connected
        case disconnected(reason: String?)
    }

    // Per-type rings. Newest record at the end; oldest at the front.
    // Views that want newest-first reverse on read.
    public private(set) var dns:  [DNSEntry]  = []
    public private(set) var tls:  [TLSEntry]  = []
    public private(set) var quic: [QUICEntry] = []
    public private(set) var http: [HTTPEntry] = []
    public private(set) var ntp:  [NTPEntry]  = []
    public private(set) var icmp: [ICMPEntry] = []

    /// Connections ring (M6). Sloth emits one record per active flow
    /// per emit-tick; the `ConnectionsAggregator` dedups by
    /// `(src, dst, proto)` and keeps a per-flow RTT sample series
    /// from the tail of this ring.
    public private(set) var connections: [ConnectionEntry] = []

    // Snapshot tables (M9). Sloth re-emits each entry every poll tick;
    // the iOS store replaces in place keyed by the natural identity
    // listed in `docs/wiki/jsonl-schema.md` § state-snapshot records.
    // No ring eviction: when an entry stops being emitted by sloth,
    // it stays in our table — staleness should be filtered by view
    // code via `lastSeen` if it matters.
    public private(set) var ifaces: [String: IFaceEntry]              = [:]
    public private(set) var devices: [String: DeviceEntry]            = [:]
    public private(set) var beacons: [String: BeaconEntry]            = [:]
    public private(set) var twinEpisodes: [String: TwinEpisodeEntry]  = [:]
    /// `top_host` snapshot table — keyed by IP. Replaces what the
    /// retired iOS `HostAggregator` used to reconstruct from the
    /// per-protocol log rings. Sloth's `src/top_hosts.c` is the
    /// authoritative source; the consumer just renders.
    public private(set) var topHosts: [String: TopHostEntry]          = [:]
    /// `process` snapshot table — keyed by PID. Per-process bandwidth
    /// attribution that sloth synthesises from the `connections`
    /// stream; no iOS-side aggregation.
    public private(set) var processes: [Int: ProcessEntry]            = [:]
    /// `deauth` snapshot table — keyed by `(bssid, dst)`. Each entry
    /// tracks a 802.11 deauth frame flow; `flood = 1` marks the pair
    /// as an active flood (same signal twin_episode chains off).
    public private(set) var deauths: [String: DeauthEntry]            = [:]
    /// `mdns_service` snapshot table — keyed by service instance.
    /// Sloth's passive Bonjour/Zeroconf observer is the source.
    public private(set) var mdnsServices: [String: MDNSServiceEntry]  = [:]
    /// `dhcp_lease` snapshot table — keyed by IP.
    public private(set) var dhcpLeases: [String: DHCPLeaseEntry]      = [:]
    /// `arp` snapshot table — keyed by (mac, ip).
    public private(set) var arpEntries: [String: ARPEntry]            = [:]
    /// `ssdp_device` snapshot table — keyed by USN.
    public private(set) var ssdpDevices: [String: SSDPDeviceEntry]    = [:]
    /// `nbns_name` snapshot table — keyed by (name, ip).
    public private(set) var nbnsNames: [String: NBNSNameEntry]        = [:]
    /// `probe_client` snapshot table — keyed by MAC.
    public private(set) var probeClients: [String: ProbeClientEntry]  = [:]
    /// `pnl_client` snapshot table — keyed by MAC.
    public private(set) var pnlClients: [String: PNLClientEntry]      = [:]
    /// `seqnum_client` snapshot table — keyed by MAC.
    public private(set) var seqnumClients: [String: SeqnumClientEntry] = [:]
    /// `seqnum_correlation` snapshot table — keyed by (mac_a, mac_b).
    public private(set) var seqnumCorrelations: [String: SeqnumCorrelationEntry] = [:]
    /// `channel_summary` snapshot table — keyed by channel number.
    public private(set) var channelSummaries: [Int: ChannelSummaryEntry] = [:]
    /// `assoc` snapshot table — keyed by (bssid, sta_mac).
    public private(set) var assocs: [String: AssocEntry]              = [:]
    /// `eapol` snapshot table — keyed by (bssid, sta_mac). Sloth's
    /// (bssid, sta_mac) tuple covers one PMKID/handshake exchange.
    public private(set) var eapols: [String: EAPOLEntry]              = [:]
    /// `scan_entry` snapshot table — keyed by IP.
    public private(set) var scans: [String: ScanEntry]                = [:]
    /// `wifi_ap` snapshot table — keyed by BSSID. Smaller and active-
    /// scan-derived; complements the passive `beacons` table.
    public private(set) var wifiAPs: [String: WiFiAPEntry]            = [:]
    /// `wifi_sta` snapshot table — keyed by station MAC. Per-station
    /// kernel-derived throughput; the only place on the wire that
    /// carries real WiFi link rates per client.
    public private(set) var wifiSTAs: [String: WiFiSTAEntry]          = [:]

    /// `packet` event ring. Unlike the snapshot tables, sloth's
    /// `(ts_sec, ts_usec, src, dst)` natural identity is essentially
    /// unique per packet, so the iOS store appends + caps like the
    /// per-protocol log rings rather than replacing on key.
    public private(set) var packets: [PacketEntry] = []

    /// Per-iface rate sample series — appended on each `iface` snapshot
    /// so InterfacesView can draw a 60-sample sparkline of rx + tx.
    /// Index 0 is oldest. Cap is `RingSizes.ifaceSamples`.
    public private(set) var ifaceRxSamples: [String: [Double]] = [:]
    public private(set) var ifaceTxSamples: [String: [Double]] = [:]

    /// Per-IP rate sample tails for the top hosts. Sloth's `top_host`
    /// record only carries the *current* rx/tx rate — we append it on
    /// each tick so TopHostsView / HomeView can still paint a
    /// sparkline. Cap is `RingSizes.topHostSamples`.
    public private(set) var topHostRxSamples: [String: [Double]] = [:]
    public private(set) var topHostTxSamples: [String: [Double]] = [:]

    /// Per-PID rate sample tails for ProcessesView. Same cadence
    /// (1 sample/sec) and cap as the top-host tails. Keyed by PID.
    public private(set) var processRxSamples: [Int: [Double]] = [:]
    public private(set) var processTxSamples: [Int: [Double]] = [:]

    /// Alerts ring. Keyed by `entry.key ?? entry.title` so successive
    /// hits for the same alert replace (and refresh) the prior row —
    /// the TUI shows one row per key with a hit count, not one row
    /// per occurrence. Sorted newest-first by `lastSeen`.
    public private(set) var alerts: [AlertEntry] = []

    /// Count of records whose `type` we didn't recognise. Surfaced
    /// in diagnostics so a sloth-side schema bump is visible to the
    /// operator without breaking ingest.
    public private(set) var unknownCount: Int = 0

    /// Records of a known type whose body failed to decode. Non-zero
    /// means sloth changed a record this app reads (#16).
    public private(set) var malformedCount: Int = 0

    /// `alert.*` lifecycle events, oldest first, capped like `alerts`.
    public private(set) var alertEvents: [AlertEventEntry] = []

    /// Dedup keys whose current incident has an `alert.resolve`. A row
    /// stays in `alerts` (MISSION §2: alerts are never cleared on the
    /// client); views dim it. A later `alert.create` reopens it.
    public private(set) var resolvedAlertKeys: Set<String> = []

    /// Latest `sensor_health` per daemon (`wifi` / `rf`).
    public private(set) var sensorHealth: [String: SensorHealthEntry] = [:]

    // RF tables (sloth-rf stream). Keyed on each record's natural key;
    // a `gone` record removes the row, mirroring sloth's own table.
    public private(set) var gnssFix: GNSSFixEntry?
    public private(set) var aircraft: [String: ADSBAircraftEntry]       = [:]
    public private(set) var aprsStations: [String: APRSStationEntry]    = [:]
    public private(set) var rtl433Devices: [String: RTL433DeviceEntry]  = [:]
    public private(set) var victronDevices: [String: VictronDeviceEntry] = [:]
    public private(set) var gnssSky: GNSSSkyEntry?
    /// Satellites in view, keyed `gnssid/prn`. A set satellite writes
    /// nothing, so a row quiet for `satQuietDrop` is dropped (slothweb's
    /// rule: two 300 s heartbeats and a margin).
    public private(set) var gnssSats: [String: GNSSSatEntry] = [:]
    public static let satQuietDrop = 660
    /// Newest APRS packets, oldest first. An in-memory tail only.
    public private(set) var aprsPackets: [APRSPacketEntry] = []
    public static let aprsPacketCap = 200
    /// sloth's KARMA and handshake-harvest tables, each keyed as sloth
    /// keys it. A `gone` line removes its row.
    public private(set) var karmaSuspects: [String: KarmaSuspectEntry]     = [:]
    public private(set) var harvestStations: [String: HarvestStationEntry] = [:]
    public private(set) var harvestChains: [String: HarvestChainEntry]     = [:]
    /// The multi-radio merge, keyed by BSSID or station MAC. sloth sends
    /// no `gone` line for it, so the oldest row leaves at the cap.
    public private(set) var wifiMerged: [String: WiFiMergedEntry] = [:]
    public static let wifiMergedCap = 2048
    /// The direction-finding table: its radios by index, and the
    /// transmitters by MAC (same cap rule).
    public private(set) var dfRadios: [Int: DFRadioEntry] = [:]
    public private(set) var wifiDF: [String: WiFiDFEntry] = [:]
    public static let wifiDFCap = 512
    /// What clients asked APs for, keyed `WiFiAssocReqEntry.key`, and
    /// the routers heard advertising, keyed by source address. sloth
    /// sends no `gone` line for either (same cap rule).
    public private(set) var wifiAssocReqs: [String: WiFiAssocReqEntry] = [:]
    public static let wifiAssocReqCap = 1024
    public private(set) var ndpRAs: [String: NDPRAEntry] = [:]
    public static let ndpRACap = 128
    /// The flow and session tables (FlowRecords.swift), each keyed by
    /// its record's `id`. sloth sends no `gone` line for any of them
    /// (same cap rule, one cap for all eight).
    public static let flowCap = 512
    public private(set) var smbSessions: [String: SMBSessionEntry] = [:]
    public private(set) var kerbEvents: [String: KerbEventEntry] = [:]
    public private(set) var ldapEvents: [String: LDAPEventEntry] = [:]
    public private(set) var bgpSessions: [String: BGPSessionEntry] = [:]
    public private(set) var sshFlows: [String: SSHFlowEntry] = [:]
    public private(set) var rdpFlows: [String: RDPFlowEntry] = [:]
    public private(set) var snmpFlows: [String: SNMPFlowEntry] = [:]
    public private(set) var mqttFlows: [String: MQTTFlowEntry] = [:]

    /// Host status and source inventory per daemon (`wifi` / `rf`),
    /// keyed on the stream the batch came in on: the records carry no
    /// `daemon` field.
    public private(set) var hostReports: [String: HostReport] = [:]

    /// Records sloth dropped for this connection, from `socket_gap`.
    public private(set) var socketDroppedTotal: Int = 0

    public private(set) var recordsReceived: Int = 0
    public private(set) var connectionState: ConnectionState = .idle
    public private(set) var lastError: String?

    /// The optional `sloth-rf` stream (#15). Its records land in the
    /// same rings; only its connection state is kept apart, so an RF
    /// outage never reads as the Wi-Fi sensor going down.
    public private(set) var rfConnectionState: ConnectionState = .idle
    public private(set) var rfRecordsReceived: Int = 0
    public private(set) var rfLastError: String?

    public let sizes:    RingSizes
    public let alertHot: AlertHotIndex

    public init(
        sizes:    RingSizes     = .default,
        alertHot: AlertHotIndex? = nil
    ) {
        // Defaulting `alertHot` to `AlertHotIndex()` directly at the
        // parameter site trips a Swift 5.10 IRGen crash (signal 11)
        // when SlothStore is `@MainActor @Observable`. Constructing
        // inside the body sidesteps it and is otherwise identical.
        self.sizes    = sizes
        self.alertHot = alertHot ?? AlertHotIndex()
    }

    // MARK: - Ingest

    /// Keep `e` under its key; one over `flowCap`, the oldest goes.
    private static func keep<E: TimedRow>(_ t: inout [String: E], _ e: E) {
        t[e.id] = e
        if t.count > flowCap,
           let old = t.min(by: { ($0.value.ts, $0.key) < ($1.value.ts, $1.key) }) {
            t[old.key] = nil
        }
    }

    public func ingest(_ record: SlothRecord) {
        route(record, daemon: "wifi")
        recordsReceived += 1
        if connectionState != .connected { connectionState = .connected }
    }

    /// One record off the `sloth-rf` stream.
    public func ingestRF(_ record: SlothRecord) {
        route(record, daemon: "rf")
        rfRecordsReceived += 1
        if rfConnectionState != .connected { rfConnectionState = .connected }
    }

    private func route(_ record: SlothRecord, daemon: String) {
        switch record {
        case .dns  (let e): append(e, into: \.dns,  cap: sizes.dns)
        case .tls  (let e): append(e, into: \.tls,  cap: sizes.tls)
        case .quic (let e): append(e, into: \.quic, cap: sizes.quic)
        case .http (let e): append(e, into: \.http, cap: sizes.http)
        case .ntp  (let e): append(e, into: \.ntp,  cap: sizes.ntp)
        case .icmp        (let e): append(e, into: \.icmp,        cap: sizes.icmp)
        case .alert       (let e): ingestAlert(e)
        case .connections (let e): append(e, into: \.connections, cap: sizes.connections)
        case .iface       (let e): ingestIFace(e)
        case .device      (let e): devices[e.mac] = e
        case .beacon      (let e): beacons[e.bssid] = e
        case .twinEpisode (let e): twinEpisodes[e.id] = e
        case .topHost     (let e): ingestTopHost(e)
        case .process     (let e): ingestProcess(e)
        case .deauth      (let e): deauths[e.id] = e
        case .mdnsService (let e): mdnsServices[e.instance] = e
        case .dhcpLease   (let e): dhcpLeases[e.ip] = e
        case .arp         (let e): arpEntries[e.id] = e
        case .ssdpDevice  (let e): ssdpDevices[e.usn] = e
        case .nbnsName    (let e): nbnsNames[e.id] = e
        case .probeClient (let e): probeClients[e.mac] = e
        case .pnlClient   (let e): pnlClients[e.mac] = e
        case .seqnumClient      (let e): seqnumClients[e.mac] = e
        case .seqnumCorrelation (let e): seqnumCorrelations[e.id] = e
        case .channelSummary    (let e): channelSummaries[e.channel] = e
        case .assoc       (let e): assocs[e.id] = e
        case .eapol       (let e): eapols[e.id] = e
        case .scanEntry   (let e): scans[e.ip] = e
        case .packet      (let e): append(e, into: \.packets, cap: sizes.packets)
        case .wifiAP      (let e): wifiAPs[e.bssid] = e
        case .wifiSTA     (let e): wifiSTAs[e.mac] = e
        case .alertEvent  (let e): ingestAlertEvent(e)
        case .sensorHealth(let e): sensorHealth[e.daemonName] = e
        case .socketGap   (let e): socketDroppedTotal = max(socketDroppedTotal, e.droppedTotal)
        case .gnssFix      (let e): gnssFix = e
        case .adsbAircraft (let e): aircraft[e.hex] = e.isGone ? nil : e
        case .aprsStation  (let e): aprsStations[e.call] = e.isGone ? nil : e
        case .rtl433Device (let e): rtl433Devices[e.id] = e
        case .victronDevice(let e): victronDevices[e.mac] = e
        case .sysStatus    (let e): hostReports[daemon, default: HostReport()].apply(e)
        case .sysSensor    (let e): hostReports[daemon, default: HostReport()].apply(e)
        case .sourceStatus (let e): hostReports[daemon, default: HostReport()].apply(e)
        case .receiverHW   (let e): hostReports[daemon, default: HostReport()].apply(e)
        case .sensor       (let e): hostReports[daemon, default: HostReport()].apply(e)
        case .gnssSky      (let e): gnssSky = e; dropSetSatellites(now: e.ts)
        case .gnssSat      (let e): gnssSats[e.id] = e; dropSetSatellites(now: e.ts)
        case .aprsPacket   (let e): appendAPRSPacket(e)
        case .karmaSuspect (let e): karmaSuspects[e.bssid] = e.isGone ? nil : e
        case .harvestStation(let e): harvestStations[e.sta] = e.isGone ? nil : e
        case .harvestChain (let e): harvestChains[e.bssid] = e.isGone ? nil : e
        case .wifiMerged   (let e):
            wifiMerged[e.key] = e
            if wifiMerged.count > Self.wifiMergedCap,
               let old = wifiMerged.min(by: { ($0.value.ts, $0.key) < ($1.value.ts, $1.key) }) {
                wifiMerged[old.key] = nil
            }
        case .dfRadio      (let e): dfRadios[e.radio] = e
        case .wifiDF       (let e):
            wifiDF[e.mac] = e
            if wifiDF.count > Self.wifiDFCap,
               let old = wifiDF.min(by: { ($0.value.ts, $0.key) < ($1.value.ts, $1.key) }) {
                wifiDF[old.key] = nil
            }
        case .wifiAssocReq (let e):
            wifiAssocReqs[e.id] = e
            if wifiAssocReqs.count > Self.wifiAssocReqCap,
               let old = wifiAssocReqs.min(by: { ($0.value.ts, $0.key) < ($1.value.ts, $1.key) }) {
                wifiAssocReqs[old.key] = nil
            }
        case .ndpRA        (let e):
            ndpRAs[e.srcIP] = e
            if ndpRAs.count > Self.ndpRACap,
               let old = ndpRAs.min(by: { ($0.value.ts, $0.key) < ($1.value.ts, $1.key) }) {
                ndpRAs[old.key] = nil
            }
        case .smbSession   (let e): Self.keep(&smbSessions, e)
        case .kerbEvent    (let e): Self.keep(&kerbEvents, e)
        case .ldapEvent    (let e): Self.keep(&ldapEvents, e)
        case .bgpSession   (let e): Self.keep(&bgpSessions, e)
        case .sshFlow      (let e): Self.keep(&sshFlows, e)
        case .rdpFlow      (let e): Self.keep(&rdpFlows, e)
        case .snmpFlow     (let e): Self.keep(&snmpFlows, e)
        case .mqttFlow     (let e): Self.keep(&mqttFlows, e)
        case .unknown:             unknownCount += 1
        case .malformed:           malformedCount += 1
        }
    }

    /// Drive the store from a `SlothClient` stream. Returns when the
    /// stream finishes (cleanly or with error). Cancellation of the
    /// owning task terminates the loop.
    public func ingest(
        stream: AsyncThrowingStream<SlothRecord, any Error>
    ) async {
        lastError = nil
        connectionState = .connecting
        do {
            for try await record in stream {
                ingest(record)
            }
            connectionState = .disconnected(reason: nil)
        } catch is CancellationError {
            connectionState = .idle
        } catch {
            let reason = ConnectionHint.describe(error)
            lastError = reason
            connectionState = .disconnected(reason: reason)
        }
    }

    /// Drive the RF side from a second `SlothClient` stream.
    public func ingest(
        rfStream stream: AsyncThrowingStream<SlothRecord, any Error>
    ) async {
        rfLastError = nil
        rfConnectionState = .connecting
        do {
            for try await record in stream {
                ingestRF(record)
            }
            rfConnectionState = .disconnected(reason: nil)
        } catch is CancellationError {
            rfConnectionState = .idle
        } catch {
            let reason = ConnectionHint.describe(error)
            rfLastError = reason
            rfConnectionState = .disconnected(reason: reason)
        }
    }

    /// The RF stream was turned off or the profile has none.
    public func markRFIdle() {
        rfConnectionState = .idle
        rfLastError = nil
    }

    /// Reset all rings and counters. Used by tests and (eventually)
    /// by an operator-facing "clear log" gesture if one is ever
    /// added — MISSION §2 forbids a "clear alerts" button, but a
    /// hard reset on profile-switch is fine.
    public func reset() {
        dns.removeAll()
        tls.removeAll()
        quic.removeAll()
        http.removeAll()
        ntp.removeAll()
        icmp.removeAll()
        alerts.removeAll()
        connections.removeAll()
        ifaces.removeAll()
        devices.removeAll()
        beacons.removeAll()
        twinEpisodes.removeAll()
        topHosts.removeAll()
        processes.removeAll()
        deauths.removeAll()
        mdnsServices.removeAll()
        dhcpLeases.removeAll()
        arpEntries.removeAll()
        ssdpDevices.removeAll()
        nbnsNames.removeAll()
        probeClients.removeAll()
        pnlClients.removeAll()
        seqnumClients.removeAll()
        seqnumCorrelations.removeAll()
        channelSummaries.removeAll()
        assocs.removeAll()
        eapols.removeAll()
        scans.removeAll()
        wifiAPs.removeAll()
        wifiSTAs.removeAll()
        packets.removeAll()
        ifaceRxSamples.removeAll()
        ifaceTxSamples.removeAll()
        topHostRxSamples.removeAll()
        topHostTxSamples.removeAll()
        processRxSamples.removeAll()
        processTxSamples.removeAll()
        unknownCount = 0
        malformedCount = 0
        alertEvents.removeAll()
        resolvedAlertKeys.removeAll()
        sensorHealth.removeAll()
        socketDroppedTotal = 0
        hostReports.removeAll()
        gnssFix = nil
        aircraft.removeAll()
        aprsStations.removeAll()
        rtl433Devices.removeAll()
        victronDevices.removeAll()
        gnssSky = nil
        gnssSats.removeAll()
        aprsPackets.removeAll()
        karmaSuspects.removeAll()
        harvestStations.removeAll()
        harvestChains.removeAll()
        wifiMerged.removeAll()
        dfRadios.removeAll()
        wifiDF.removeAll()
        wifiAssocReqs.removeAll()
        ndpRAs.removeAll()
        smbSessions.removeAll()
        kerbEvents.removeAll()
        ldapEvents.removeAll()
        bgpSessions.removeAll()
        sshFlows.removeAll()
        rdpFlows.removeAll()
        snmpFlows.removeAll()
        mqttFlows.removeAll()
        recordsReceived = 0
        rfRecordsReceived = 0
        rfConnectionState = .idle
        rfLastError = nil
        connectionState = .idle
        lastError = nil
        alertHot.clear()
    }

    // MARK: - Internals

    private func dropSetSatellites(now: Int) {
        let cutoff = now - Self.satQuietDrop
        if gnssSats.values.contains(where: { $0.ts < cutoff }) {
            gnssSats = gnssSats.filter { $0.value.ts >= cutoff }
        }
    }

    private func appendAPRSPacket(_ p: APRSPacketEntry) {
        aprsPackets.append(p)
        let overflow = aprsPackets.count - Self.aprsPacketCap
        if overflow > 0 { aprsPackets.removeFirst(overflow) }
    }

    private func append<T>(_ value: T, into keyPath: ReferenceWritableKeyPath<SlothStore, [T]>, cap: Int) {
        self[keyPath: keyPath].append(value)
        let overflow = self[keyPath: keyPath].count - cap
        if overflow > 0 {
            self[keyPath: keyPath].removeFirst(overflow)
        }
    }

    private func ingestIFace(_ entry: IFaceEntry) {
        ifaces[entry.name] = entry
        // Sample series — appendKeepLast keeps the tail bounded at
        // `sizes.ifaceSamples`. We do this even when the rate is zero
        // so the sparkline shows real gaps.
        appendSample(entry.rxRate, key: entry.name,
                     into: \.ifaceRxSamples, cap: sizes.ifaceSamples)
        appendSample(entry.txRate, key: entry.name,
                     into: \.ifaceTxSamples, cap: sizes.ifaceSamples)
    }

    private func ingestTopHost(_ entry: TopHostEntry) {
        topHosts[entry.ip] = entry
        appendSample(entry.rxRate, key: entry.ip,
                     into: \.topHostRxSamples, cap: sizes.topHostSamples)
        appendSample(entry.txRate, key: entry.ip,
                     into: \.topHostTxSamples, cap: sizes.topHostSamples)
    }

    private func ingestProcess(_ entry: ProcessEntry) {
        processes[entry.pid] = entry
        appendSample(entry.rxRate, key: entry.pid,
                     into: \.processRxSamples, cap: sizes.topHostSamples)
        appendSample(entry.txRate, key: entry.pid,
                     into: \.processTxSamples, cap: sizes.topHostSamples)
    }

    private func appendSample(
        _ value: Double,
        key: String,
        into keyPath: ReferenceWritableKeyPath<SlothStore, [String: [Double]]>,
        cap: Int
    ) {
        var series = self[keyPath: keyPath][key] ?? []
        series.append(value)
        let overflow = series.count - cap
        if overflow > 0 { series.removeFirst(overflow) }
        self[keyPath: keyPath][key] = series
    }

    private func appendSample(
        _ value: Double,
        key: Int,
        into keyPath: ReferenceWritableKeyPath<SlothStore, [Int: [Double]]>,
        cap: Int
    ) {
        var series = self[keyPath: keyPath][key] ?? []
        series.append(value)
        let overflow = series.count - cap
        if overflow > 0 { series.removeFirst(overflow) }
        self[keyPath: keyPath][key] = series
    }

    private func ingestAlertEvent(_ event: AlertEventEntry) {
        append(event, into: \.alertEvents, cap: sizes.alerts)
        switch event.kind {
        case .resolve?:
            resolvedAlertKeys.insert(event.key)
        case .create?, .update?, .escalate?:
            resolvedAlertKeys.remove(event.key)
            ingestAlert(event.asAlert)
        case nil:
            break
        }
    }

    private func ingestAlert(_ entry: AlertEntry) {
        alertHot.note(entry)
        let key = entry.key ?? entry.title
        if let i = alerts.firstIndex(where: { ($0.key ?? $0.title) == key }) {
            alerts.remove(at: i)
        }
        alerts.append(entry)
        alerts.sort { $0.lastSeen > $1.lastSeen }
        let overflow = alerts.count - sizes.alerts
        if overflow > 0 {
            alerts.removeLast(overflow)
        }
    }
}
