import SwiftUI
import RoomPlan
import ARKit
import SceneKit

// MARK: - Design tokens (byte-for-byte identical to AccuQuote's enum AQ)

enum AS {
    static let ink       = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let label     = Color(red: 0.18, green: 0.18, blue: 0.22)
    static let secondary = Color(red: 0.52, green: 0.52, blue: 0.56)
    static let rule      = Color(red: 0.88, green: 0.88, blue: 0.91)
    static let fill      = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let blue      = Color(red: 0.00, green: 0.48, blue: 1.00)
    static let green     = Color(red: 0.13, green: 0.72, blue: 0.43)
    static let amber     = Color(red: 1.00, green: 0.80, blue: 0.00)
    // Scan overlay highlight — used ONLY on the live scan surface
    static let scanBlue  = Color(red: 0.49, green: 0.83, blue: 0.99)  // #7DD3FC

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func title(_ size: CGFloat)   -> Font { .system(size: size, weight: .medium) }
    static func body(_ size: CGFloat)    -> Font { .system(size: size, weight: .regular) }
    static func caption(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    static func mono(_ size: CGFloat)    -> Font { .system(size: size, weight: .semibold, design: .rounded) }
}

// MARK: - Logo

struct ASLogoView: View {
    var height: CGFloat = 22
    var body: some View {
        if let uiImage = UIImage(named: "accuscan-logo") {
            Image(uiImage: uiImage)
                .resizable().scaledToFit()
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: height * 0.2))
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Color(red: 0.06, green: 0.07, blue: 0.13))
                .clipShape(RoundedRectangle(cornerRadius: height * 0.3))
        } else {
            Text("AccuScan")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(AS.ink)
        }
    }
}

// MARK: - Ready View

struct ReadyView: View {
    @ObservedObject var coordinator: ScanCoordinator
    @EnvironmentObject var historyStore: ScanHistoryStore
    @StateObject private var engagement = EngagementTracker.shared
    @State private var showHistory = false
    @State private var showManual  = false
    @State private var showUpsell  = false
    @State private var taglineIndex = 0
    @State private var pulse = false

    private var scanBadge: String {
        coordinator.scanMethod == .lidar ? "LiDAR" : "Camera"
    }
    private var scanBadgeIcon: String {
        coordinator.scanMethod == .lidar ? "sensor.tag.radiowaves.forward" : "camera"
    }

    // Rotating taglines — swap weekly
    private let taglines = [
        "Point your phone at the walls.\nAccuScan does the rest — free, forever.",
        "Stop guessing. Start measuring.\nAccuScan is the tape measure in your pocket.",
        "Every room measured in 60 seconds.\nFree, forever.",
        "The tool every tradesperson wishes\nthey'd found sooner.",
    ]
    private var currentTagline: String {
        let weekNumber = Calendar.current.component(.weekOfYear, from: Date())
        return taglines[weekNumber % taglines.count]
    }

    var body: some View {
        VStack(spacing: 0) {
            // Nav bar
            HStack(alignment: .center) {
                ASLogoView()
                Spacer()
                // Time saved counter — visible once user has scans
                if engagement.totalScans > 0 {
                    TimeSavedBadge(formatted: engagement.timeSavedFormatted)
                }
                if !historyStore.scans.isEmpty {
                    Button { showHistory = true } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(AS.ink)
                    }
                    .padding(.leading, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider().background(AS.rule)

            // Scan history progress gate (shown once user has ≥1 scan)
            if engagement.totalScans > 0 {
                ScanProgressGate(totalScans: engagement.totalScans)
            }

            Spacer()

            // Hero
            VStack(spacing: 20) {
                // Scan method badge
                HStack(spacing: 6) {
                    Image(systemName: scanBadgeIcon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(scanBadge)
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(AS.blue)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(AS.blue.opacity(0.08))
                .cornerRadius(20)

                // Pulsing orb
                ZStack {
                    Circle()
                        .fill(AS.blue.opacity(0.06))
                        .frame(width: 140, height: 140)
                        .scaleEffect(pulse ? 1.15 : 1.0)
                        .animation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true), value: pulse)
                    Circle()
                        .fill(AS.blue.opacity(0.1))
                        .frame(width: 100, height: 100)
                    Image(systemName: "cube.transparent")
                        .font(.system(size: 40, weight: .ultraLight))
                        .foregroundColor(AS.blue)
                }
                .onAppear { pulse = true }

                Text("Measure any room\nin seconds")
                    .font(AS.display(28))
                    .foregroundColor(AS.ink)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)

                Text(currentTagline)
                    .font(AS.body(16))
                    .foregroundColor(AS.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
            }

            Spacer()

            // How it works — 3 steps
            VStack(spacing: 0) {
                Divider().background(AS.rule)
                HStack(spacing: 0) {
                    StepPill(number: "1", label: "Point camera\nat walls")
                    Divider().frame(width: 1).background(AS.rule)
                    StepPill(number: "2", label: "Sweep the\nroom slowly")
                    Divider().frame(width: 1).background(AS.rule)
                    StepPill(number: "3", label: "Get precise\ndimensions")
                }
                .frame(height: 72)
                Divider().background(AS.rule)
            }
            .padding(.bottom, 24)

            // CTAs
            VStack(spacing: 12) {
                Button {
                    coordinator.startScan()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 18, weight: .semibold))
                        Text("Start Scanning")
                            .font(.system(size: 18, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(AS.blue)
                    .cornerRadius(16)
                }

                Button { showManual = true } label: {
                    Text("Enter dimensions manually")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(AS.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
        .background(Color.white)
        .sheet(isPresented: $showHistory) {
            ScanHistoryView(store: historyStore)
        }
        .sheet(isPresented: $showManual) {
            ManualEntryView(coordinator: coordinator)
        }
        .sheet(isPresented: $showUpsell) {
            AccuQuoteUpsellView()
        }
        .onReceive(NotificationCenter.default.publisher(for: .accuscanShowUpsell)) { _ in
            showUpsell = true
        }
    }
}

// MARK: - Time Saved Badge

private struct TimeSavedBadge: View {
    let formatted: String
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock.fill")
                .font(.system(size: 10, weight: .semibold))
            Text("\(formatted) saved")
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundColor(AS.green)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(AS.green.opacity(0.08))
        .cornerRadius(12)
    }
}

// MARK: - Scan Progress Gate

private struct ScanProgressGate: View {
    let totalScans: Int
    private static let freeLimit = 10

    private var progress: Double {
        min(Double(totalScans) / Double(Self.freeLimit), 1.0)
    }
    private var remaining: Int {
        max(Self.freeLimit - totalScans, 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text("\(totalScans)/\(Self.freeLimit)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(totalScans >= Self.freeLimit ? AS.green : AS.blue)
                        Text("free scans used")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(AS.secondary)
                    }
                    // Progress bar
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(AS.rule)
                                .frame(height: 4)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(totalScans >= Self.freeLimit ? AS.green : AS.blue)
                                .frame(width: geo.size.width * progress, height: 4)
                        }
                    }
                    .frame(height: 4)
                }

                Spacer()

                if totalScans >= Self.freeLimit {
                    // Endowed progress — push to AccuQuote
                    Button {
                        if let url = URL(string: "accuquote://") {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("Try AccuQuote →")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(AS.green)
                            .cornerRadius(10)
                    }
                } else if remaining <= 3 {
                    // Goal gradient — nearly there
                    Text("\(remaining) left")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AS.amber)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)

            Divider().background(AS.rule)
        }
        .background(Color.white)
    }
}

private struct StepPill: View {
    let number: String
    let label: String
    var body: some View {
        VStack(spacing: 4) {
            Text(number)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(AS.blue)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(AS.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Scanning View (routes by scan method)

struct ScanningView: View {
    @ObservedObject var coordinator: ScanCoordinator
    var body: some View {
        switch coordinator.scanMethod {
        case .lidar:      LiDARScanningView(coordinator: coordinator)
        case .poseFusion: PoseFusionScanningView(coordinator: coordinator)
        case .manual:     EmptyView()
        }
    }
}

// MARK: - LiDAR Scanning View

struct LiDARScanningView: View {
    @ObservedObject var coordinator: ScanCoordinator
    var body: some View {
        LiDARHostRepresentable(coordinator: coordinator).ignoresSafeArea()
    }
}

struct LiDARHostRepresentable: UIViewControllerRepresentable {
    let coordinator: ScanCoordinator
    func makeUIViewController(context: Context) -> LiDARHostVC { LiDARHostVC(scanCoordinator: coordinator) }
    func updateUIViewController(_ vc: LiDARHostVC, context: Context) {}
}

final class LiDARHostVC: UIViewController {
    private let scanCoordinator: ScanCoordinator
    private var captureView: RoomCaptureView?

    init(scanCoordinator: ScanCoordinator) {
        self.scanCoordinator = scanCoordinator
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let captureView = RoomCaptureView(frame: UIScreen.main.bounds)
        self.captureView = captureView
        scanCoordinator.setCaptureView(captureView)
        view = captureView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addDoneButton()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        scanCoordinator.beginLiDARSession()
    }

    private func addDoneButton() {
        let btn = UIButton(type: .system)
        btn.setTitle("Done", for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        btn.setTitleColor(.white, for: .normal)
        btn.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        btn.layer.cornerRadius = 18
        if #available(iOS 15, *) {
            var config = UIButton.Configuration.plain()
            config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 18, bottom: 8, trailing: 18)
            btn.configuration = config
        }
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        view.addSubview(btn)
        NSLayoutConstraint.activate([
            btn.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            btn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        ])
    }

    @objc private func doneTapped() { scanCoordinator.stopScan() }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        captureView?.removeFromSuperview(); captureView = nil
    }
}

// MARK: - Pose Fusion Scanning View

struct PoseFusionScanningView: View {
    @ObservedObject var coordinator: ScanCoordinator
    @ObservedObject private var tracker: ScanCoverageTracker
    @State private var pulsing = false

    init(coordinator: ScanCoordinator) {
        self.coordinator = coordinator
        self.tracker = coordinator.coverageTracker
    }

    // Bright vivid blue for the scanning indicator
    private let scanBlue = Color(red: 0.20, green: 0.60, blue: 1.00)

    var body: some View {
        ZStack(alignment: .bottom) {
            // Camera feed
            if coordinator.arSession != nil {
                ARHostRepresentable(coordinator: coordinator).ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }

            VStack(spacing: 0) {
                // Top HUD
                HStack(alignment: .top) {
                    // Pulsing "Scanning" status pill
                    HStack(spacing: 7) {
                        Circle()
                            .fill(scanBlue)
                            .frame(width: 9, height: 9)
                            .shadow(color: scanBlue.opacity(pulsing ? 0.9 : 0.2), radius: pulsing ? 8 : 2)
                            .scaleEffect(pulsing ? 1.35 : 0.85)
                            .animation(
                                .easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                                value: pulsing
                            )
                        Text("Scanning")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .opacity(pulsing ? 1.0 : 0.55)
                            .animation(
                                .easeInOut(duration: 0.7).repeatForever(autoreverses: true),
                                value: pulsing
                            )
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(scanBlue.opacity(pulsing ? 0.28 : 0.12))
                    .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulsing)
                    .cornerRadius(22)
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(scanBlue.opacity(0.5), lineWidth: 1))

                    Spacer()

                    // Done button — always visible, slightly dimmed below 80%
                    Button { coordinator.stopScan() } label: {
                        Text("Done")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(.ultraThinMaterial).cornerRadius(18)
                    }
                    .opacity(tracker.coverage >= 0.80 ? 1.0 : 0.55)
                }
                .padding(.horizontal, 20).padding(.top, 60)

                Spacer()

                // Instruction text above the ring
                Text(coordinator.instructionText)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)

                // Coverage ring
                CoverageRingView(
                    sectors:    tracker.sectors,
                    coverage:   tracker.coverage,
                    isComplete: tracker.isComplete
                )
                .padding(.bottom, 48)
            }
        }
        .ignoresSafeArea()
        .onAppear { pulsing = true }
    }
}

// MARK: - ARKit host VC (session.run after Metal is ready)

final class ARHostVC: UIViewController {
    private let scanCoordinator: ScanCoordinator
    private var sceneView: ARSCNView?

    init(scanCoordinator: ScanCoordinator) {
        self.scanCoordinator = scanCoordinator
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        let v = ARSCNView(frame: UIScreen.main.bounds)
        v.automaticallyUpdatesLighting = true
        v.session = scanCoordinator.arSession!
        sceneView = v
        view = v
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let session = scanCoordinator.arSession else { return }
        session.run(scanCoordinator.arConfiguration())
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sceneView?.session.pause()
    }
}

struct ARHostRepresentable: UIViewControllerRepresentable {
    let coordinator: ScanCoordinator
    func makeUIViewController(context: Context) -> ARHostVC { ARHostVC(scanCoordinator: coordinator) }
    func updateUIViewController(_ vc: ARHostVC, context: Context) {}
}

// MARK: - Processing View

struct ProcessingView: View {
    @State private var pulse = false
    @State private var rotate = false
    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            ZStack {
                Circle().fill(AS.blue.opacity(0.06)).frame(width: 110, height: 110)
                    .scaleEffect(pulse ? 1.18 : 1.0)
                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: pulse)
                Circle().fill(AS.blue.opacity(0.11)).frame(width: 78, height: 78)
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(AS.blue.opacity(0.45), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: 60, height: 60)
                    .rotationEffect(.degrees(rotate ? 360 : 0))
                    .animation(.linear(duration: 1.8).repeatForever(autoreverses: false), value: rotate)
                Image(systemName: "ruler")
                    .font(.system(size: 22, weight: .light))
                    .foregroundColor(AS.blue)
            }
            .onAppear { pulse = true; rotate = true }

            VStack(spacing: 8) {
                Text("Calculating dimensions")
                    .font(AS.display(22)).foregroundColor(AS.ink)
                Text("Analysing your room scan…")
                    .font(AS.body(15)).foregroundColor(AS.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}

// MARK: - Result View

struct ResultView: View {
    let result: RoomDimensions
    @ObservedObject var coordinator: ScanCoordinator
    @EnvironmentObject var historyStore: ScanHistoryStore
    @EnvironmentObject var notificationManager: NotificationManager
    @StateObject private var engagement  = EngagementTracker.shared
    @StateObject private var tradeClass  = TradeClassifier.shared
    @StateObject private var scheduler   = NotificationScheduler.shared
    @State private var showShareSheet         = false
    @State private var showUpsell             = false
    @State private var showNotifPermission    = false
    @State private var showTrialPaywall       = false
    @State private var hasRecordedThisScan    = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    // Hero
                    VStack(spacing: 6) {
                        Text(String(format: "%.1f m²", result.floorArea))
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                            .foregroundColor(AS.ink)
                        Text("floor area")
                            .font(AS.body(14)).foregroundColor(AS.secondary)

                        // Accuracy badge
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                            Text(result.scanMethod.accuracyLabel)
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(hex: result.scanMethod.accuracyHex))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(hex: result.scanMethod.accuracyHex).opacity(0.08))
                        .cornerRadius(20)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .background(AS.fill)

                    Divider().background(AS.rule)

                    // Dimension rows
                    SectionHeader(title: "Dimensions")
                    DimRow(label: "Length",     value: "\(result.lengthStr) m")
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Width",      value: "\(result.widthStr) m")
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Height",     value: "\(result.heightStr) m")
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Floor area", value: "\(result.floorAreaStr) m²", bold: true)
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Wall area",  value: String(format: "%.1f m²", result.wallArea))
                    Divider().background(AS.rule)

                    // Room details
                    SectionHeader(title: "Room Details")
                    DimRow(label: "Room type",  value: result.roomType.capitalized)
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Walls",      value: "\(result.wallCount)")
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Doors",      value: "\(result.doorCount)")
                    Divider().background(AS.rule).padding(.leading, 24)
                    DimRow(label: "Windows",    value: "\(result.windowCount)")
                    Divider().background(AS.rule)

                    // AccuQuote upsell card (appears always — primary conversion surface)
                    AccuQuoteUpsellCard()
                        .padding(.horizontal, 20).padding(.vertical, 20)

                    Color.clear.frame(height: 20)
                }
            }
            .background(Color.white)

            // Sticky footer
            VStack(spacing: 0) {
                Divider().background(AS.rule)
                HStack(spacing: 10) {
                    Button(action: { coordinator.reset() }) {
                        Text("New Scan")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(AS.secondary)
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(AS.fill).cornerRadius(14)
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(AS.rule, lineWidth: 1))
                    }
                    .frame(width: 110)

                    Button {
                        saveScan()
                        showShareSheet = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Save & Share")
                                .font(.system(size: 17, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(AS.blue).cornerRadius(14)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 12)

                Button { openInAccuQuote() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Quote this job in AccuQuote →")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(AS.green)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(AS.green.opacity(0.08)).cornerRadius(14)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(AS.green.opacity(0.2), lineWidth: 1))
                }
                .padding(.horizontal, 24).padding(.top, 8)
                .padding(.bottom, 36)
            }
            .background(Color.white)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(items: buildShareItems())
        }
        .sheet(isPresented: $showNotifPermission) {
            NotificationPermissionView(scheduler: scheduler)
        }
        .sheet(isPresented: $showTrialPaywall) {
            AdvocateTrialPaywallView()
        }
        .onAppear {
            guard !hasRecordedThisScan else { return }
            hasRecordedThisScan = true

            // Record in legacy notification manager (keeps existing conversion sequence)
            notificationManager.recordFirstScanIfNeeded()

            // Record in engagement tracker
            engagement.recordScan()

            // Record in trade classifier
            tradeClass.record(from: result)

            // Show notification permission screen on first scan only
            if engagement.totalScans == 1 && !scheduler.hasBeenAsked {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    showNotifPermission = true
                }
            } else {
                // Schedule a notification if eligible
                scheduler.scheduleIfEligible(engagement: engagement, trade: tradeClass)
            }

            // Advocate 15-scan free trial trigger
            if engagement.totalScans == 15 && engagement.isAdvocate {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    showTrialPaywall = true
                }
            }
        }
    }

    private func saveScan() {
        let scan = SavedScan(
            id: UUID().uuidString, savedAt: Date(),
            roomType: result.roomType, floorArea: result.floorArea,
            length: result.length, width: result.width, height: result.height,
            wallCount: result.wallCount, doorCount: result.doorCount,
            windowCount: result.windowCount,
            scanMethod: {
                switch result.scanMethod {
                case .lidar: return "lidar"
                case .poseFusion: return "poseFusion"
                case .manual: return "manual"
                }
            }()
        )
        historyStore.save(scan)
    }

    private func openInAccuQuote() {
        let urlStr = "accuquote://scan?length=\(result.length)&width=\(result.width)&height=\(result.height)&area=\(result.floorArea)&room=\(result.roomType.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
        if let url = URL(string: urlStr), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else {
            if let storeURL = URL(string: "https://apps.apple.com/gb/app/accuquote/id0000000000") {
                UIApplication.shared.open(storeURL)
            }
        }
    }

    private func buildShareItems() -> [Any] {
        let text = """
        Room measured with AccuScan 📐

        Room type: \(result.roomType.capitalized)
        Length: \(result.lengthStr)m · Width: \(result.widthStr)m · Height: \(result.heightStr)m
        Floor area: \(result.floorAreaStr)m² · Wall area: \(String(format: "%.1f", result.wallArea))m²

        Measured in seconds with AccuScan — free for tradespeople.
        https://apps.apple.com/gb/app/accuscan/id0000000000
        """
        return [text]
    }
}

private struct DimRow: View {
    let label: String
    let value: String
    var bold: Bool = false
    var body: some View {
        HStack {
            Text(label)
                .font(bold ? AS.caption(15) : AS.body(15))
                .foregroundColor(bold ? AS.ink : AS.label)
            Spacer()
            Text(value)
                .font(bold ? .system(size: 15, weight: .bold, design: .rounded) : AS.mono(15))
                .foregroundColor(bold ? AS.ink : AS.label)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
    }
}

private struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 10, weight: .semibold)).kerning(0.8)
            .foregroundColor(AS.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 4)
    }
}

// MARK: - AccuQuote upsell card

struct AccuQuoteUpsellCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AS.green)
                Text("Turn this scan into a quote")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(AS.ink)
                Spacer()
            }
            Text("AccuQuote uses your exact dimensions to generate a full materials and labour quote — with real supplier prices from Screwfix and Toolstation.")
                .font(AS.body(13))
                .foregroundColor(AS.secondary)
                .lineSpacing(4)
            Button {
                if let url = URL(string: "accuquote://scan") {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open AccuQuote →")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(AS.green).cornerRadius(10)
            }
        }
        .padding(16)
        .background(AS.green.opacity(0.05))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(AS.green.opacity(0.15), lineWidth: 1))
    }
}

// MARK: - AccuQuote upsell full sheet (shown after 3rd scan)

struct AccuQuoteUpsellView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(AS.secondary.opacity(0.5))
                }
            }
            .padding(.horizontal, 24).padding(.top, 20)

            Spacer()

            VStack(spacing: 20) {
                Image(systemName: "bolt.circle.fill")
                    .font(.system(size: 60, weight: .light))
                    .foregroundColor(AS.green)

                Text("You're a scanning pro")
                    .font(AS.display(26)).foregroundColor(AS.ink)

                Text("You've saved 3 room scans. AccuQuote uses these exact dimensions to produce professional, itemised quotes — with real supplier prices. Trusted by tradespeople across the UK.")
                    .font(AS.body(16)).foregroundColor(AS.secondary)
                    .multilineTextAlignment(.center).lineSpacing(5)
                    .padding(.horizontal, 24)

                VStack(spacing: 10) {
                    FeatureRow(icon: "ruler.fill",            text: "Your AccuScan dimensions, imported automatically")
                    FeatureRow(icon: "tag.fill",              text: "Real prices from Screwfix & Toolstation")
                    FeatureRow(icon: "doc.text.fill",         text: "Professional PDF quote in seconds")
                    FeatureRow(icon: "creditcard.fill",       text: "Request deposits via Stripe")
                }
                .padding(.horizontal, 24)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    if let url = URL(string: "accuquote://") {
                        UIApplication.shared.open(url)
                    }
                    dismiss()
                } label: {
                    Text("Try AccuQuote Free")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 18)
                        .background(AS.green).cornerRadius(16)
                }
                Button { dismiss() } label: {
                    Text("Not now")
                        .font(.system(size: 15)).foregroundColor(AS.secondary)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 48)
        }
        .background(Color.white)
    }
}

private struct FeatureRow: View {
    let icon: String; let text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(AS.green)
                .frame(width: 24)
            Text(text).font(AS.body(14)).foregroundColor(AS.label)
            Spacer()
        }
    }
}

// MARK: - Manual Entry View

struct ManualEntryView: View {
    @ObservedObject var coordinator: ScanCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var lengthStr = ""
    @State private var widthStr  = ""
    @State private var heightStr = "2.4"
    @FocusState private var focused: Field?
    enum Field { case length, width, height }

    private var canSubmit: Bool {
        Double(lengthStr) != nil && Double(widthStr) != nil && Double(heightStr) != nil
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Form {
                    Section("Room dimensions (metres)") {
                        HStack {
                            Text("Length").foregroundColor(AS.label)
                            Spacer()
                            TextField("e.g. 4.5", text: $lengthStr)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .focused($focused, equals: .length)
                        }
                        HStack {
                            Text("Width").foregroundColor(AS.label)
                            Spacer()
                            TextField("e.g. 3.2", text: $widthStr)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .focused($focused, equals: .width)
                        }
                        HStack {
                            Text("Height").foregroundColor(AS.label)
                            Spacer()
                            TextField("e.g. 2.4", text: $heightStr)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .focused($focused, equals: .height)
                        }
                    }
                }

                VStack(spacing: 0) {
                    Divider().background(AS.rule)
                    Button {
                        guard let l = Double(lengthStr),
                              let w = Double(widthStr),
                              let h = Double(heightStr) else { return }
                        dismiss()
                        coordinator.submitManual(length: l, width: w, height: h)
                    } label: {
                        Text("Calculate")
                            .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                            .background(canSubmit ? AS.blue : AS.rule).cornerRadius(14)
                    }
                    .disabled(!canSubmit)
                    .padding(.horizontal, 24).padding(.vertical, 16)
                }
            }
            .navigationTitle("Manual Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(AS.secondary)
                }
            }
        }
    }
}

// MARK: - Error View

struct ErrorView: View {
    let message: String
    @ObservedObject var coordinator: ScanCoordinator
    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 44, weight: .light)).foregroundColor(AS.secondary)
            Text("Scan Failed")
                .font(AS.display(22)).foregroundColor(AS.ink)
            Text(message)
                .font(AS.body(15)).foregroundColor(AS.secondary)
                .multilineTextAlignment(.center).lineSpacing(4).padding(.horizontal, 40)
            Spacer()
            VStack(spacing: 0) {
                Divider().background(AS.rule).padding(.bottom, 20)
                Button { coordinator.reset() } label: {
                    Text("Try Again")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 17)
                        .background(AS.blue).cornerRadius(14)
                }
                .padding(.horizontal, 24).padding(.bottom, 36)
            }
        }
        .background(Color.white)
    }
}

// MARK: - Share Sheet (items-based, supports text + URL)

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Notification Permission View
// Shown after first scan only. Uses loss-aversion + PAS framing per spec.

struct NotificationPermissionView: View {
    @ObservedObject var scheduler: NotificationScheduler
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 24) {
                // Icon
                ZStack {
                    Circle().fill(AS.blue.opacity(0.08)).frame(width: 100, height: 100)
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 40, weight: .light))
                        .foregroundColor(AS.blue)
                }

                // Headline — PAS framework: Problem, Agitate, Solve
                Text("Get your afternoons back.")
                    .font(AS.display(26))
                    .foregroundColor(AS.ink)
                    .multilineTextAlignment(.center)

                // Sub-copy
                VStack(spacing: 10) {
                    Text("We'll remind you to scan before your next job — not after you've already wasted 20 minutes with a tape measure.")
                        .font(AS.body(16))
                        .foregroundColor(AS.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(5)

                    Text("No spam. One nudge at a time. Turn off whenever you like.")
                        .font(.system(size: 13))
                        .foregroundColor(AS.secondary.opacity(0.7))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 8)
            }
            .padding(.horizontal, 32)

            Spacer()

            VStack(spacing: 12) {
                Button {
                    scheduler.requestPermission { _ in dismiss() }
                } label: {
                    Text("Yes — remind me before jobs")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(AS.blue)
                        .cornerRadius(16)
                }

                Button {
                    UserDefaults.standard.set(true, forKey: "as_ns_permission_asked")
                    dismiss()
                } label: {
                    Text("No thanks")
                        .font(.system(size: 15))
                        .foregroundColor(AS.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
        .background(Color.white)
    }
}

// MARK: - Advocate Trial Paywall
// Fires on 15th scan for Advocate-tier users only.
// Uses future-pacing copywriting: "You've earned this."

struct AdvocateTrialPaywallView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(AS.secondary.opacity(0.4))
                }
            }
            .padding(.horizontal, 24).padding(.top, 20)

            Spacer()

            VStack(spacing: 24) {
                // Badge
                ZStack {
                    Circle().fill(AS.green.opacity(0.1)).frame(width: 100, height: 100)
                    Image(systemName: "star.circle.fill")
                        .font(.system(size: 50, weight: .light))
                        .foregroundColor(AS.green)
                }

                // Future-pacing headline
                VStack(spacing: 8) {
                    Text("You've earned this.")
                        .font(AS.display(28))
                        .foregroundColor(AS.ink)
                    Text("7-day free trial — no card needed.")
                        .font(AS.title(18))
                        .foregroundColor(AS.green)
                }
                .multilineTextAlignment(.center)

                // Body — AIDA: Attention, Interest, Desire, Action
                Text("You've scanned 15 rooms. You already know AccuScan saves you time. AccuQuote takes it further — turning your exact dimensions into a full professional quote in under a minute.")
                    .font(AS.body(16))
                    .foregroundColor(AS.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .padding(.horizontal, 8)

                // Feature list
                VStack(spacing: 10) {
                    AdvocateFeatureRow(icon: "doc.text.fill",   text: "Professional PDF quote from your AccuScan dimensions")
                    AdvocateFeatureRow(icon: "tag.fill",        text: "Real supplier prices from Screwfix & Toolstation")
                    AdvocateFeatureRow(icon: "creditcard.fill", text: "Take deposits online via Stripe")
                    AdvocateFeatureRow(icon: "person.2.fill",   text: "Send professional quotes to clients in seconds")
                }
            }
            .padding(.horizontal, 24)

            Spacer()

            VStack(spacing: 12) {
                Button {
                    if let url = URL(string: "accuquote://trial") {
                        UIApplication.shared.open(url)
                    }
                    dismiss()
                } label: {
                    Text("Start My Free 7-Day Trial")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(AS.green)
                        .cornerRadius(16)
                }
                Text("No payment required. Cancel anytime.")
                    .font(.system(size: 12))
                    .foregroundColor(AS.secondary.opacity(0.7))
                Button { dismiss() } label: {
                    Text("Not now")
                        .font(.system(size: 15))
                        .foregroundColor(AS.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
        .background(Color.white)
    }
}

private struct AdvocateFeatureRow: View {
    let icon: String; let text: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(AS.green)
                .frame(width: 22)
            Text(text)
                .font(AS.body(14))
                .foregroundColor(AS.label)
            Spacer()
        }
    }
}

// MARK: - Color hex extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8)  & 0xFF) / 255
        let b = Double(int         & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
