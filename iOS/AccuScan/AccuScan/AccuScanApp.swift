import SwiftUI

// ── API configuration ─────────────────────────────────────────────────────────
// AccuScan is fully offline — no Anthropic key required.
// Zero secrets ship in the binary.
let ACCUSCAN_DEEP_LINK_SCHEME  = "accuscan"
let ACCUQUOTE_DEEP_LINK_SCHEME = "accuquote"
// ─────────────────────────────────────────────────────────────────────────────

@main
struct AccuScanApp: App {

    @StateObject private var historyStore       = ScanHistoryStore.shared
    @StateObject private var notificationManager = NotificationManager.shared
    @StateObject private var scheduler           = NotificationScheduler.shared
    @StateObject private var engagement          = EngagementTracker.shared
    @StateObject private var tradeClassifier     = TradeClassifier.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(historyStore)
                .environmentObject(notificationManager)
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .onAppear {
                    pollBroadcastsOnLaunch()
                }
        }
    }

    private func handleDeepLink(_ url: URL) {
        // Legacy notification manager deep link
        notificationManager.handleDeepLink(url)

        // New scheduler: record app open to suppress upcoming notifications
        if url.scheme == ACCUSCAN_DEEP_LINK_SCHEME {
            scheduler.recordAppOpen()
        }
    }

    private func pollBroadcastsOnLaunch() {
        // Small delay so app finishes launching before network call
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            self.scheduler.pollBroadcasts(engagement: self.engagement, trade: self.tradeClassifier)
        }
    }
}
