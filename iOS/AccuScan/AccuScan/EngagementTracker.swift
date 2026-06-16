import Foundation

// MARK: - EngagementTracker
//
// Tracks:
//  • Total scan count (used for scan history progress gate & 15-scan trial trigger)
//  • Consecutive scanning days (for Advocate classification at Day 30)
//  • Weekly active days (for Promoter classification)
//  • Engagement tier: Advocate / Promoter / User
//
// Classification logic (evaluated on demand, stored persistently):
//   Advocate  — ≥4 consecutive scanning days in the last 7 days
//   Promoter  — ≥2 distinct scanning days in the last 14 days (but < Advocate threshold)
//   User      — everything else
//
// The tier is re-evaluated each time a scan completes.  Once classified as Advocate,
// the status is sticky for 7 days (prevents demotion from a single missed day).

enum EngagementTier: String, Codable {
    case advocate = "advocate"
    case promoter = "promoter"
    case user     = "user"

    var displayName: String {
        switch self {
        case .advocate: return "Advocate"
        case .promoter: return "Promoter"
        case .user:     return "User"
        }
    }
}

@MainActor
final class EngagementTracker: ObservableObject {
    static let shared = EngagementTracker()

    @Published private(set) var totalScans: Int = 0
    @Published private(set) var tier: EngagementTier = .user
    @Published private(set) var timeSavedThisMonth: TimeInterval = 0   // seconds

    // Keys
    private static let totalScansKey    = "as_total_scans"
    private static let scanDatesKey     = "as_scan_dates"        // [Date] — one per scan event
    private static let tierKey          = "as_engagement_tier"
    private static let tierLockedUntilKey = "as_tier_locked_until"

    /// Estimated minutes saved per scan vs manual tape-measure workflow
    private static let minutesPerScan: Double = 20

    private var scanDates: [Date] = []
    private var tierLockedUntil: Date = .distantPast

    private init() { load() }

    // MARK: - Public API

    /// Call after every completed scan.
    func recordScan(at date: Date = Date()) {
        totalScans += 1
        scanDates.append(date)
        recalculateTier(referenceDate: date)
        recalculateTimeSaved(referenceDate: date)
        persist()
    }

    // MARK: - Time saved this month

    private func recalculateTimeSaved(referenceDate: Date) {
        let cal = Calendar.current
        let startOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: referenceDate))!
        let scansThisMonth = scanDates.filter { $0 >= startOfMonth }.count
        timeSavedThisMonth = Double(scansThisMonth) * Self.minutesPerScan * 60
    }

    /// Human-readable: "3h 20m" or "45m"
    var timeSavedFormatted: String {
        let mins = Int(timeSavedThisMonth / 60)
        if mins >= 60 {
            let h = mins / 60
            let m = mins % 60
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
        return "\(mins)m"
    }

    // MARK: - Tier classification

    private func recalculateTier(referenceDate: Date) {
        // Respect the sticky lock period
        if referenceDate < tierLockedUntil && tier == .advocate { return }

        let cal = Calendar.current

        // Normalise dates to day-level granularity for uniqueness counting
        func startOfDay(_ d: Date) -> Date { cal.startOfDay(for: d) }

        let uniqueDays = Set(scanDates.map { startOfDay($0) })

        // Consecutive days in last 7
        var consecutiveDays = 0
        var checkDate = startOfDay(referenceDate)
        for _ in 0..<7 {
            if uniqueDays.contains(checkDate) {
                consecutiveDays += 1
                checkDate = cal.date(byAdding: .day, value: -1, to: checkDate)!
            } else {
                break
            }
        }

        // Distinct days in last 14
        let fourteenAgo = cal.date(byAdding: .day, value: -14, to: referenceDate)!
        let recentDays = uniqueDays.filter { $0 >= fourteenAgo }.count

        if consecutiveDays >= 4 {
            tier = .advocate
            // Sticky for 7 days to prevent single-day demotion
            tierLockedUntil = cal.date(byAdding: .day, value: 7, to: referenceDate)!
        } else if recentDays >= 2 {
            tier = .promoter
        } else {
            tier = .user
        }
    }

    // MARK: - Helpers used by other systems

    var isAdvocate: Bool { tier == .advocate }
    var scanCountForGate: Int { totalScans }   // alias for readability

    // MARK: - Persistence

    private func load() {
        totalScans = UserDefaults.standard.integer(forKey: Self.totalScansKey)
        if let raw = UserDefaults.standard.string(forKey: Self.tierKey),
           let t = EngagementTier(rawValue: raw) {
            tier = t
        }
        if let lockDate = UserDefaults.standard.object(forKey: Self.tierLockedUntilKey) as? Date {
            tierLockedUntil = lockDate
        }
        if let data = UserDefaults.standard.data(forKey: Self.scanDatesKey),
           let dates = try? JSONDecoder().decode([Date].self, from: data) {
            scanDates = dates
        }
        recalculateTimeSaved(referenceDate: Date())
    }

    private func persist() {
        UserDefaults.standard.set(totalScans, forKey: Self.totalScansKey)
        UserDefaults.standard.set(tier.rawValue, forKey: Self.tierKey)
        UserDefaults.standard.set(tierLockedUntil, forKey: Self.tierLockedUntilKey)
        if let data = try? JSONEncoder().encode(scanDates) {
            UserDefaults.standard.set(data, forKey: Self.scanDatesKey)
        }
    }
}
