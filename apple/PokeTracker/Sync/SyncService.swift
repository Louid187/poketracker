import Foundation
import Network
import SwiftData

@MainActor @Observable
final class SyncService {
    struct Prompt {
        let code: String
        let name: String
        let incoming: Bool
    }
    /// Test mode uses a channel of its own, so test and real devices never find or reach each other.
    let service: String
    let port: NWEndpoint.Port
    let test: Bool
    let defaults: UserDefaults
    init(defaults: UserDefaults = .standard, test: Bool = false) {
        self.defaults = defaults
        self.test = test
        service = test ? "_poketest._tcp" : "_poketracker._tcp"
        port = test ? 47653 : 47652
        finding = defaults.bool(forKey: "sync.find")
    }

    var finding: Bool {
        didSet {
            defaults.set(finding, forKey: "sync.find")
            restart()
        }
    }
    var group: SyncGroup?
    var identity: SyncIdentity?
    var prompt: Prompt?
    var settingsVisible = false
    var pairing: SyncPeer?
    var problem: String?
    var updateNotice: String?
    @ObservationIgnored private var warned = Set<String>()

    func warnVersion(_ name: String) {
        let message = LinkError.version(name).localizedDescription
        problem = message
        if warned.insert(message).inserted { updateNotice = message }
    }
    var online = Set<UUID>()
    var nearby: [String: NWEndpoint] = [:]
    var active = false
    var store: SyncStore?
    var name: String { Platform.deviceName + (test ? " (Test)" : "") }
    var others: [SyncMember] {
        group?.members.filter { $0.id != identity?.id && $0.removed == nil } ?? []
    }
    @ObservationIgnored var peers: [UUID: SyncPeer] = [:]
    @ObservationIgnored var context: ModelContext?
    @ObservationIgnored var listener: NWListener?
    @ObservationIgnored var browser: NWBrowser?
    @ObservationIgnored var ticker: Task<Void, Never>?
    @ObservationIgnored var results = Set<NWBrowser.Result>()
    @ObservationIgnored var registeredName = ""
    @ObservationIgnored var snapshot: [String: SyncItem] = [:]
    @ObservationIgnored var dirty = true
    @ObservationIgnored var saveObserver: NSObjectProtocol?
    @ObservationIgnored var knownEndpoints: [NWEndpoint: UUID] = [:]
    @ObservationIgnored var lastAttempt: [NWEndpoint: Date] = [:]

    func configure(_ context: ModelContext) {
        guard self.context == nil else { return }
        self.context = context
        if let data = defaults.data(forKey: "sync.group") {
            do { group = try Backup.decoder.decode(SyncGroup.self, from: data) }
            catch { problem = "Couldn’t load linked devices." }
        }
        saveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context,
                                                               queue: .main) { [weak self] _ in
            Task { @MainActor in self?.dirty = true }
        }
    }

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        restart()
    }

    func restart() {
        ticker?.cancel()
        browser?.cancel()
        listener?.cancel()
        browser = nil
        listener = nil
        results = []
        nearby = [:]
        lastAttempt = [:]
        knownEndpoints = [:]
        for peer in Array(peers.values) { peer.end() }
        online = []
        pairing = nil
        prompt = nil
        snapshot = [:]
        dirty = true
        guard active, let context else { return }
        if !finding && group == nil {
            if let id = defaults.string(forKey: "sync.device").flatMap(UUID.init(uuidString:)) {
                store = SyncStore(context: context, device: id, defaults: defaults)
            }
            return
        }
        do {
            let me = try SyncIdentity.load(defaults)
            identity = me
            store = SyncStore(context: context, device: me.id, defaults: defaults)
            if let group, group.active(me.id)?.identityKey != me.publicKey {
                try persist(nil)
                problem = "The device key changed. Link \(Platform.thisDevice) again."
                if !finding { return }
            }
            try listen(port)
            browse()
            discover()
            ticker = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    if !Task.isCancelled { self?.tick() }
                }
            }
        } catch { problem = error.localizedDescription }
    }

    func persist(_ value: SyncGroup?) throws {
        if let value {
            defaults.set(try Backup.encoder.encode(value), forKey: "sync.group")
        } else {
            defaults.removeObject(forKey: "sync.group")
            defaults.removeObject(forKey: "sync.addresses")
        }
        group = value
    }

    private func listen(_ port: NWEndpoint.Port) throws {
        let server = try NWListener(using: .tcp, on: port)
        listener = server
        var txt = ["v": String(SyncVersion.protocol), "d": String(SyncVersion.data)]
        if let group { txt["g"] = group.tag }
        if finding {
            txt["pair"] = "1"
            txt["name"] = name
            txt["platform"] = Platform.sync
        }
        registeredName = finding ? name : "PokeTracker-" + UUID().uuidString.prefix(4)
        server.service = .init(name: registeredName, type: service, txtRecord: NWTXTRecord(txt))
        server.serviceRegistrationUpdateHandler = { [weak self, weak server] change in
            Task { @MainActor in
                guard let self, let server, self.listener === server else { return }
                if case .add(.service(let name, _, _, _)) = change {
                    self.registeredName = name
                    self.discover()
                }
            }
        }
        server.newConnectionHandler = { [weak self, weak server] connection in
            Task { @MainActor in
                guard let self, let server, self.listener === server, self.peers.count < 24 else {
                    connection.cancel()
                    return
                }
                self.attach(SyncPeer(connection, phase: .incoming))
            }
        }
        server.stateUpdateHandler = { [weak self, weak server] state in
            Task { @MainActor in
                guard let self, let server, self.listener === server, case .failed(let error) = state else { return }
                if port != .any, case .posix(.EADDRINUSE) = error {
                    do { try self.listen(.any) } catch { self.problem = error.localizedDescription }
                } else { self.problem = LinkError.unavailable.localizedDescription }
            }
        }
        server.start(queue: .main)
    }

    private func browse() {
        let search = NWBrowser(for: .bonjourWithTXTRecord(type: service, domain: nil), using: .tcp)
        browser = search
        search.browseResultsChangedHandler = { [weak self, weak search] results, _ in
            Task { @MainActor in
                guard let self, let search, self.browser === search else { return }
                self.results = results
                self.discover()
            }
        }
        search.stateUpdateHandler = { [weak self, weak search] state in
            Task { @MainActor in
                guard let self, let search, self.browser === search else { return }
                switch state {
                case .failed, .waiting: self.problem = "Check Local Network access in \(Platform.settings)."
                default: break
                }
            }
        }
        search.start(queue: .main)
    }

    func discover() {
        var visible: [String: NWEndpoint] = [:]
        for result in results {
            guard case .service(let label, _, _, _) = result.endpoint, label != registeredName,
                  case .bonjour(let txt) = result.metadata else { continue }
            let fields = txt.dictionary
            if finding, fields["pair"] == "1", fields["g"] == nil || fields["g"] != group?.tag {
                visible[label] = result.endpoint
            }
            guard let group, fields["g"] == group.tag, !others.isEmpty else { continue }
            if fields["v"] != String(SyncVersion.protocol) || fields["d"] != String(SyncVersion.data) {
                warnVersion(fields["name"] ?? "the other device")
                continue
            }
            connect(result.endpoint)
        }
        let addresses = defaults.dictionary(forKey: "sync.addresses") as? [String: String] ?? [:]
        for member in others where !online.contains(member.id) {
            if let host = addresses[member.id.uuidString] {
                connect(.hostPort(host: .init(host), port: port))
            }
        }
        if visible != nearby { nearby = visible }
    }

    private func connect(_ endpoint: NWEndpoint) {
        guard let group, let identity, peers.count < 24,
              !peers.values.contains(where: { $0.connection.endpoint == endpoint }),
              knownEndpoints[endpoint].map({ !online.contains($0) }) ?? true,
              lastAttempt[endpoint].map({ Date().timeIntervalSince($0) > 10 }) ?? true else { return }
        lastAttempt[endpoint] = Date()
        let peer = SyncPeer(NWConnection(to: endpoint, using: .tcp), phase: .hello)
        attach(peer)
        do { try peer.hello(identity, group: group) } catch { peer.end(error) }
    }

    func attach(_ peer: SyncPeer) {
        peers[peer.id] = peer
        peer.onMessage = { [weak self, weak peer] data in
            guard let self, let peer else { return }
            try self.receive(data, from: peer)
        }
        peer.onEnd = { [weak self, weak peer] error in
            guard let self, let peer else { return }
            self.peers[peer.id] = nil
            if let id = peer.remoteID, !self.peers.values.contains(where: { $0.remoteID == id && $0.phase == .live }) {
                self.online.remove(id)
            }
            if let error = error as? LinkError, case .version(let name) = error {
                self.warnVersion(name)
            }
            if self.pairing === peer {
                self.pairing = nil
                self.prompt = nil
                if let error { self.problem = error.localizedDescription }
            }
        }
        peer.start()
    }
}
