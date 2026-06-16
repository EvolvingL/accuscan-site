import Foundation

// MARK: - TradeClassifier
//
// Classifies the user's trade based on cumulative scan metadata.
// Rules applied after every scan; locks permanently after 5 scans.
//
// Trade heuristics:
//   plumber    — most rooms <6m² (bathrooms, utility rooms)
//   plasterer  — high wall area relative to floor (tall rooms, large surface area)
//   builder    — multiple scans, varied room types, mixed sizes
//   carpenter  — narrow room widths (hallways, door frames, fitted areas)
//   decorator  — large wall area, standard ceiling height (painting/wallpaper focus)
//   general    — fallback when no strong signal emerges

enum Trade: String, Codable, CaseIterable {
    case plumber   = "plumber"
    case plasterer = "plasterer"
    case builder   = "builder"
    case carpenter = "carpenter"
    case decorator = "decorator"
    case general   = "general"

    var displayName: String {
        switch self {
        case .plumber:   return "Plumber"
        case .plasterer: return "Plasterer"
        case .builder:   return "Builder"
        case .carpenter: return "Carpenter"
        case .decorator: return "Decorator"
        case .general:   return "Tradesperson"
        }
    }

    /// Notification copy variant tuned to the trade
    var notificationVariant: String {
        switch self {
        case .plumber:   return "bathroom"
        case .plasterer: return "wall area"
        case .builder:   return "job"
        case .carpenter: return "room"
        case .decorator: return "room"
        case .general:   return "room"
        }
    }
}

// MARK: - Snapshot of one scan used for classification

struct ScanSnapshot: Codable {
    let floorArea: Double      // m²
    let wallArea: Double       // m²
    let width: Double          // m (shorter horizontal dimension)
    let height: Double         // m (ceiling height)
    let roomType: String
}

// MARK: - TradeClassifier

@MainActor
final class TradeClassifier: ObservableObject {
    static let shared = TradeClassifier()

    @Published private(set) var detectedTrade: Trade = .general
    @Published private(set) var isLocked: Bool = false

    private static let tradeKey    = "as_detected_trade"
    private static let lockedKey   = "as_trade_locked"
    private static let snapshotsKey = "as_trade_snapshots"
    private static let lockThreshold = 5

    private var snapshots: [ScanSnapshot] = []

    private init() {
        load()
    }

    // MARK: - Public API

    /// Call after every completed scan.  Thread-safe: @MainActor.
    func record(_ snapshot: ScanSnapshot) {
        guard !isLocked else { return }
        snapshots.append(snapshot)
        let newTrade = classify(snapshots)
        detectedTrade = newTrade
        if snapshots.count >= Self.lockThreshold {
            isLocked = true
        }
        persist()
    }

    /// Convenience initialiser from RoomDimensions
    func record(from dims: RoomDimensions) {
        let snap = ScanSnapshot(
            floorArea: dims.floorArea,
            wallArea: dims.wallArea,
            width: min(dims.length, dims.width),
            height: dims.height,
            roomType: dims.roomType
        )
        record(snap)
    }

    // MARK: - Classification engine

    private func classify(_ snaps: [ScanSnapshot]) -> Trade {
        guard !snaps.isEmpty else { return .general }

        // Count votes from each heuristic
        var votes: [Trade: Int] = [:]

        for snap in snaps {
            let vote = heuristicVote(snap)
            votes[vote, default: 0] += 1
        }

        // Edge cases: multi-scan builder signal (variety of room types & sizes)
        if snaps.count >= 3 {
            let roomTypes = Set(snaps.map { $0.roomType })
            let areas = snaps.map { $0.floorArea }
            let areaRange = (areas.max() ?? 0) - (areas.min() ?? 0)
            if roomTypes.count >= 3 || areaRange > 15 {
                votes[.builder, default: 0] += 2
            }
        }

        // Return the trade with the most votes; tie-break toward general
        return votes.max(by: { $0.value < $1.value })?.key ?? .general
    }

    private func heuristicVote(_ snap: ScanSnapshot) -> Trade {
        // Plumber: most bathrooms, small rooms (toilet, utility, en-suite)
        if snap.floorArea < 6.0 || snap.roomType == "bathroom" {
            return .plumber
        }
        // Carpenter: narrow width (hallways, wardrobes, fitted furniture)
        if snap.width < 2.2 {
            return .carpenter
        }
        // Plasterer: wall area >> floor area ratio
        let wallToFloor = snap.wallArea / max(snap.floorArea, 0.1)
        if wallToFloor > 2.8 || snap.height > 2.8 {
            return .plasterer
        }
        // Decorator: large wall surface, standard ceiling
        if snap.wallArea > 30 && snap.height <= 2.8 {
            return .decorator
        }
        // Builder fallback for large rooms
        if snap.floorArea > 20 {
            return .builder
        }
        return .general
    }

    // MARK: - Persistence

    private func load() {
        if let raw = UserDefaults.standard.string(forKey: Self.tradeKey),
           let trade = Trade(rawValue: raw) {
            detectedTrade = trade
        }
        isLocked = UserDefaults.standard.bool(forKey: Self.lockedKey)
        if let data = UserDefaults.standard.data(forKey: Self.snapshotsKey),
           let decoded = try? JSONDecoder().decode([ScanSnapshot].self, from: data) {
            snapshots = decoded
        }
    }

    private func persist() {
        UserDefaults.standard.set(detectedTrade.rawValue, forKey: Self.tradeKey)
        UserDefaults.standard.set(isLocked, forKey: Self.lockedKey)
        if let data = try? JSONEncoder().encode(snapshots) {
            UserDefaults.standard.set(data, forKey: Self.snapshotsKey)
        }
    }
}
