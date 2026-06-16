import SwiftUI

struct ContentView: View {
    @StateObject private var coordinator = ScanCoordinator()
    @EnvironmentObject var historyStore: ScanHistoryStore
    @EnvironmentObject var notificationManager: NotificationManager

    var body: some View {
        ZStack {
            switch coordinator.state {
            case .ready:
                ReadyView(coordinator: coordinator)
            case .scanning:
                ScanningView(coordinator: coordinator)
            case .processing:
                ProcessingView()
            case .complete(let result):
                ResultView(result: result, coordinator: coordinator)
            case .error(let message):
                ErrorView(message: message, coordinator: coordinator)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: coordinator.stateKey)
        .preferredColorScheme(.light)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Only show on non-scanning screens
            if case .scanning = coordinator.state { EmptyView() } else { SlickFooter() }
        }
    }
}

struct SlickFooter: View {
    var body: some View {
        Link(destination: URL(string: "https://slickdigital.co.uk")!) {
            Text("Built by Slick")
                .font(.system(size: 11, weight: .regular))
                .foregroundColor(Color(red: 0.52, green: 0.52, blue: 0.56))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color.white)
    }
}
