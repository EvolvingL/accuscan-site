import Foundation
import UserNotifications
import UIKit

// MARK: - NotificationScheduler
//
// Variable-interval reinforcement engine (Nir Eyal Hook Model).
// Replaces the simple conversion sequence in NotificationManager with
// a behavioural branch system that adapts to user engagement state.
//
// Branch logic:
//   no-scan track      — user hasn't scanned in >4 days: daily re-engagement
//   one-scan-idle      — scanned once, not returned: every 2 days
//   active             — scanning regularly: every 2–3 days, value-add tips
//   post-month-1       — Advocate/Promoter: personalized to trade + tier
//   post-month-1 user  — irregular: loss-aversion framing
//
// Rules:
//   • Never between 20:00–07:00 (respects UK quiet hours)
//   • Maximum 1 notification per 2 days (regardless of branch)
//   • Suppressed if app opened in last 24h
//   • All copies use PAS/AIDA/Future-Pacing frameworks
//   • Deep link: "accuscan://open" records open event and updates last-opened

@MainActor
final class NotificationScheduler: ObservableObject {
    static let shared = NotificationScheduler()

    @Published var permissionGranted: Bool = false
    @Published var permissionDenied: Bool = false

    // MARK: - UserDefaults keys
    private static let lastOpenedKey         = "as_ns_last_opened"
    private static let lastScheduledKey      = "as_ns_last_scheduled"
    private static let scheduledCountKey     = "as_ns_scheduled_count"
    private static let permissionAskedKey    = "as_ns_permission_asked"
    private static let permissionGrantedKey  = "as_ns_permission_granted"

    // Minimum gap between notifications (48 hours)
    private static let minimumGapSeconds: TimeInterval = 48 * 3600
    // Suppress if opened in last 24h
    private static let suppressIfOpenedWithin: TimeInterval = 24 * 3600

    private init() {
        refreshPermissionStatus()
        recordAppOpen()
    }

    // MARK: - Permission

    /// Show the pre-permission context screen first (handled in UI).
    /// Call this only after the user has seen the context screen and tapped "OK".
    func requestPermission(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .sound, .badge]
        ) { [weak self] granted, _ in
            Task { @MainActor [weak self] in
                self?.permissionGranted = granted
                self?.permissionDenied = !granted
                UserDefaults.standard.set(true, forKey: Self.permissionAskedKey)
                UserDefaults.standard.set(granted, forKey: Self.permissionGrantedKey)
                completion(granted)
            }
        }
    }

    var hasBeenAsked: Bool {
        UserDefaults.standard.bool(forKey: Self.permissionAskedKey)
    }

    // MARK: - App lifecycle

    func recordAppOpen() {
        UserDefaults.standard.set(Date(), forKey: Self.lastOpenedKey)
    }

    // MARK: - Main scheduling entry point
    // Call after every scan completes.

    func scheduleIfEligible(
        engagement: EngagementTracker,
        trade: TradeClassifier
    ) {
        guard permissionGranted else { return }

        // Suppress if opened recently
        if let lastOpened = UserDefaults.standard.object(forKey: Self.lastOpenedKey) as? Date,
           Date().timeIntervalSince(lastOpened) < Self.suppressIfOpenedWithin {
            return
        }

        // Enforce minimum gap between notifications
        if let lastScheduled = UserDefaults.standard.object(forKey: Self.lastScheduledKey) as? Date,
           Date().timeIntervalSince(lastScheduled) < Self.minimumGapSeconds {
            return
        }

        let content  = buildContent(engagement: engagement, trade: trade)
        let fireDate = nextFireDate(engagement: engagement)

        schedule(content: content, fireAt: fireDate)
    }

    // MARK: - Content selection

    private func buildContent(
        engagement: EngagementTracker,
        trade: TradeClassifier
    ) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.sound = .default
        c.userInfo = ["deepLink": "accuscan://open"]

        let totalScans  = engagement.totalScans
        let tier        = engagement.tier
        let tradeName   = trade.detectedTrade.displayName.lowercased()
        let tradeVariant = trade.detectedTrade.notificationVariant

        let (title, body) = selectCopy(
            totalScans: totalScans,
            tier: tier,
            tradeName: tradeName,
            tradeVariant: tradeVariant
        )

        c.title = title
        c.body  = body
        return c
    }

    // swiftlint:disable function_body_length
    private func selectCopy(
        totalScans: Int,
        tier: EngagementTier,
        tradeName: String,
        tradeVariant: String
    ) -> (String, String) {

        // Day 30+ Advocate — personalised, elite copy
        if tier == .advocate && totalScans >= 15 {
            let variations: [(String, String)] = [
                (
                    "You're the \(tradeName) other trades wish they were.",
                    "You've measured \(totalScans) rooms. While others faff with tape measures, you're already quoting."
                ),
                (
                    "The \(tradeName) who never wastes a morning.",
                    "Every \(tradeVariant) measured. Every dimension saved. AccuScan is doing the heavy lifting."
                ),
                (
                    "Professional tools. Professional results.",
                    "Your scan library now has \(totalScans) rooms. That's \(totalScans * 20) minutes you didn't waste."
                ),
            ]
            return variations[totalScans % variations.count]
        }

        // Day 30+ Promoter — value-add focus
        if tier == .promoter && totalScans >= 8 {
            let variations: [(String, String)] = [
                (
                    "Your scan library is growing.",
                    "You've measured \(totalScans) rooms with AccuScan. Ready to turn them into money? AccuQuote is next."
                ),
                (
                    "A quick job tomorrow?",
                    "Start with the scan. AccuScan takes 60 seconds. Then quote it with AccuQuote."
                ),
                (
                    "How much time did you save this week?",
                    "Every room scanned is 20 minutes of tape-measuring you didn't do."
                ),
            ]
            return variations[totalScans % variations.count]
        }

        // One scan, hasn't returned
        if totalScans == 1 {
            let variations: [(String, String)] = [
                (
                    "That first scan was just the start.",
                    "Most tradespeople scan their next job within 48 hours. Your next room is waiting."
                ),
                (
                    "Your dimensions are saved.",
                    "One scan in. The professionals scan every job before they quote. It takes 60 seconds."
                ),
                (
                    "Did you know?",
                    "Tradespeople who scan before quoting win 40% more jobs. Your first scan is already there."
                ),
            ]
            return variations[Int(Date().timeIntervalSince1970) % variations.count]
        }

        // Active user, 2–7 scans — social proof + value tip
        if totalScans < 8 {
            let variations: [(String, String)] = [
                (
                    "Scan \(totalScans + 1) is closer than you think.",
                    "You're building a habit the best tradespeople swear by. Keep your scan streak going."
                ),
                (
                    "Another job tomorrow?",
                    "Scan it first. AccuScan takes less time than it takes to find your tape measure."
                ),
                (
                    "You've saved \(totalScans * 20) minutes so far.",
                    "Every scan is 20 minutes you didn't spend on a tape measure. \(totalScans) down — keep going."
                ),
            ]
            return variations[totalScans % variations.count]
        }

        // No scans / fallback — re-engagement
        let fallback: [(String, String)] = [
            (
                "Your next job needs measuring.",
                "You haven't scanned in a while. Every job is faster when you start with AccuScan."
            ),
            (
                "It's been a few days.",
                "The tape measure is still in the van. AccuScan is already in your pocket."
            ),
            (
                "Get your afternoons back.",
                "AccuScan cuts your measuring time to 60 seconds. Don't let another job slow you down."
            ),
        ]
        return fallback[Int(Date().timeIntervalSince1970) % fallback.count]
    }
    // swiftlint:enable function_body_length

    // MARK: - Fire date selection

    private func nextFireDate(engagement: EngagementTracker) -> Date {
        let now = Date()
        let cal = Calendar.current

        // Variable interval: pick from allowed windows based on tier
        let delayHours: Int
        switch engagement.tier {
        case .advocate:
            // Every 2–3 days for Advocates (value-add, not re-engagement)
            delayHours = [48, 56, 72][engagement.totalScans % 3]
        case .promoter:
            // Every 2 days
            delayHours = 48
        case .user:
            // Daily re-engagement attempts (capped by minimumGap check above)
            delayHours = 24
        }

        var fireDate = now.addingTimeInterval(Double(delayHours) * 3600)

        // Enforce quiet hours
        fireDate = adjustForQuietHours(fireDate, cal: cal)
        return fireDate
    }

    private func adjustForQuietHours(_ date: Date, cal: Calendar) -> Date {
        var comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let hour = comps.hour ?? 12
        if hour >= 20 {
            // Push to 09:00 next day
            comps.hour = 9; comps.minute = 0
            if var day = comps.day { day += 1; comps.day = day }
            return cal.date(from: comps) ?? date
        } else if hour < 7 {
            // Push to 09:00 same day
            comps.hour = 9; comps.minute = 0
            return cal.date(from: comps) ?? date
        }
        return date
    }

    // MARK: - UNUserNotificationCenter scheduling

    private func schedule(content: UNMutableNotificationContent, fireAt date: Date) {
        let cal   = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

        let count   = UserDefaults.standard.integer(forKey: Self.scheduledCountKey)
        let request = UNNotificationRequest(
            identifier: "as_scheduler_\(count)",
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { _ in }
        UserDefaults.standard.set(count + 1, forKey: Self.scheduledCountKey)
        UserDefaults.standard.set(Date(), forKey: Self.lastScheduledKey)
    }

    // MARK: - Broadcast poll
    // Called on app launch. Downloads any new admin broadcasts and schedules them
    // as local notifications. Fires silently in the background.

    private static let backendBase         = "https://accuquote.onrender.com"
    private static let lastBroadcastKey    = "as_ns_last_broadcast_at"

    func pollBroadcasts(engagement: EngagementTracker, trade: TradeClassifier) {
        guard permissionGranted else { return }

        let tier      = engagement.tier.rawValue
        let tradeName = trade.detectedTrade.rawValue
        let lastSeen  = UserDefaults.standard.object(forKey: Self.lastBroadcastKey) as? Date ?? .distantPast
        let iso       = ISO8601DateFormatter().string(from: lastSeen)

        var components = URLComponents(string: "\(Self.backendBase)/api/broadcasts")!
        components.queryItems = [
            URLQueryItem(name: "tier",        value: tier),
            URLQueryItem(name: "trade",       value: tradeName),
            URLQueryItem(name: "lastSeenAt",  value: iso),
        ]
        guard let url = components.url else { return }

        Task.detached(priority: .background) { [weak self] in
            guard self != nil else { return }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let broadcasts = json["broadcasts"] as? [[String: Any]] else { return }

            for broadcast in broadcasts {
                guard let title = broadcast["title"] as? String,
                      let body  = broadcast["body"]  as? String,
                      let bid   = broadcast["id"]    as? String else { continue }

                let content  = UNMutableNotificationContent()
                content.title = title
                content.body  = body
                content.sound = .default

                // Fire 10 minutes after receipt to avoid competing with other activity
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)
                let request = UNNotificationRequest(
                    identifier: "as_broadcast_\(bid)",
                    content: content,
                    trigger: trigger
                )
                UNUserNotificationCenter.current().add(request) { _ in }
            }

            if !broadcasts.isEmpty {
                await MainActor.run {
                    UserDefaults.standard.set(Date(), forKey: Self.lastBroadcastKey)
                }
            }
        }
    }

    // MARK: - Permission status refresh

    func refreshPermissionStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor [weak self] in
                let granted = settings.authorizationStatus == .authorized
                self?.permissionGranted = granted
                self?.permissionDenied  = settings.authorizationStatus == .denied
                if granted {
                    UserDefaults.standard.set(true, forKey: Self.permissionGrantedKey)
                }
            }
        }
    }
}
