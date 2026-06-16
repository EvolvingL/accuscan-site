import Foundation
import UserNotifications
import UIKit

// MARK: - Notification Manager
// Trojan-horse funnel: 90-day conversion sequence to AccuQuote.
// Rules: never 20:00–07:00, max 1 per 3 days, suppress if opened in last 24h.

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    @Published var permissionGranted = false

    private static let lastOpenedKey      = "as_last_opened"
    private static let lastNotifiedKey    = "as_last_notified"
    private static let conversionStepKey  = "as_conversion_step"
    private static let firstScanDateKey   = "as_first_scan_date"

    // Conversion sequence: (daysAfterFirstScan, message)
    private let conversionSequence: [(Int, String)] = [
        (0,  "Your room scan is saved. AccuQuote turns it into a full quote in seconds."),
        (3,  "3 scans in and loving it? AccuQuote uses your dimensions to price any job — free trial inside."),
        (7,  "Your room scans are ready to quote. AccuQuote: the professional quoting tool built on AccuScan."),
        (14, "Tradies using AccuQuote quote 3× faster. Your AccuScan dimensions work directly inside it."),
        (30, "One month of scanning. Ready to turn dimensions into money? AccuQuote is waiting."),
        (60, "Still scanning? AccuQuote users win 40% more jobs with professional quotes. Worth a look."),
        (90, "Your AccuScan library is impressive. AccuQuote can quote every room you've scanned — free for 7 days."),
    ]

    private init() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            Task { @MainActor [weak self] in
                self?.permissionGranted = settings.authorizationStatus == .authorized
            }
        }
        // Record app open time
        UserDefaults.standard.set(Date(), forKey: Self.lastOpenedKey)
    }

    // Called after first successful scan
    func requestPermissionIfNeeded() {
        guard !permissionGranted else { scheduleNextIfDue(); return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            Task { @MainActor [weak self] in
                self?.permissionGranted = granted
                if granted { self?.scheduleNextIfDue() }
            }
        }
    }

    func recordFirstScanIfNeeded() {
        guard UserDefaults.standard.object(forKey: Self.firstScanDateKey) == nil else { return }
        UserDefaults.standard.set(Date(), forKey: Self.firstScanDateKey)
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme == ACCUSCAN_DEEP_LINK_SCHEME else { return }
        UserDefaults.standard.set(Date(), forKey: Self.lastOpenedKey)
    }

    // MARK: - Scheduling

    func scheduleNextIfDue() {
        guard permissionGranted else { return }
        guard let firstScan = UserDefaults.standard.object(forKey: Self.firstScanDateKey) as? Date else { return }

        // Suppress if opened in last 24h
        if let lastOpened = UserDefaults.standard.object(forKey: Self.lastOpenedKey) as? Date,
           Date().timeIntervalSince(lastOpened) < 86_400 { return }

        // Suppress if notified in last 3 days
        if let lastNotified = UserDefaults.standard.object(forKey: Self.lastNotifiedKey) as? Date,
           Date().timeIntervalSince(lastNotified) < 86_400 * 3 { return }

        let step = UserDefaults.standard.integer(forKey: Self.conversionStepKey)
        guard step < conversionSequence.count else { return }

        let (daysAfter, message) = conversionSequence[step]
        let fireDate = firstScan.addingTimeInterval(Double(daysAfter) * 86_400)

        // Don't fire in quiet hours (20:00–07:00)
        let adjusted = nextAllowedDate(after: fireDate)
        guard adjusted >= Date() else {
            // Already past — advance step and try next
            UserDefaults.standard.set(step + 1, forKey: Self.conversionStepKey)
            scheduleNextIfDue()
            return
        }

        let content = UNMutableNotificationContent()
        content.title = "AccuScan"
        content.body  = message
        content.sound = .default
        content.userInfo = ["deepLink": "accuquote://scan"]

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: adjusted)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: "as_conversion_\(step)", content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request) { _ in }
        UserDefaults.standard.set(step + 1, forKey: Self.conversionStepKey)
        UserDefaults.standard.set(Date(), forKey: Self.lastNotifiedKey)
    }

    private func nextAllowedDate(after date: Date) -> Date {
        var cal  = Calendar.current
        cal.locale = Locale(identifier: "en-GB")
        let hour = cal.component(.hour, from: date)
        if hour >= 20 || hour < 7 {
            // Advance to 09:00 next morning
            var comps = cal.dateComponents([.year, .month, .day], from: date)
            if hour >= 20 { comps.day = (comps.day ?? 0) + 1 }
            comps.hour = 9; comps.minute = 0
            return cal.date(from: comps) ?? date
        }
        return date
    }
}
