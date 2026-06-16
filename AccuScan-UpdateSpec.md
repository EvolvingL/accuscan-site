# AccuScan — Update Specification (Bring Up To AccuQuote Standard)

> **TO CLAUDE CODE:** The files accompanying this spec (`Views.swift`, `ScanCoordinator.swift`, `QuoteGenerationService.swift`, `QuoteHistory.swift`, `TradesmanProfile.swift`, `ContentView.swift`, `Info.plist`, `APIKeys_swift.example`) are from the latest, shipping version of **AccuQuote**. The accompanying `AccuScan-BuildSpec.jsx` is the existing spec for the **AccuScan** free scanner. Your task: audit AccuScan against the AccuQuote reference codebase and bring it **up to the exact same standard** — same design tokens, same architecture patterns, same state management, same persistence, same concurrency, same security. Produce the updated AccuScan codebase. Where AccuScan diverges from AccuQuote's patterns, refactor AccuScan to match AccuQuote. **AccuQuote is the source of truth.**

---

## 0. GOAL

AccuScan (free room scanner, `com.slickdigital.accuscan`) was built earlier and may have drifted from the patterns now established in the shipping AccuQuote codebase. This spec is a **migration/alignment pass**: refactor AccuScan so that a senior engineer reading both codebases would see the same conventions, the same token values, and the same architecture. AccuScan's *purpose* does not change (free Trojan-horse scanner). Only its *internal quality and consistency* are upgraded to match AccuQuote.

---

## 1. DESIGN TOKEN ALIGNMENT

**Audit:** Compare AccuScan's design tokens against AccuQuote's `enum AQ` in `Views.swift`.

**Required state:** AccuScan must use a token enum (`enum AS`) whose values are **byte-for-byte identical** to `enum AQ`:

```swift
enum AS {
    static let ink       = Color(red: 0.07, green: 0.07, blue: 0.09)
    static let label     = Color(red: 0.18, green: 0.18, blue: 0.22)
    static let secondary = Color(red: 0.52, green: 0.52, blue: 0.56)
    static let rule      = Color(red: 0.88, green: 0.88, blue: 0.91)
    static let fill      = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let blue      = Color(red: 0.00, green: 0.48, blue: 1.00)
    static let green     = Color(red: 0.13, green: 0.72, blue: 0.43)
    static let amber     = Color(red: 1.00, green: 0.80, blue: 0.00)

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold) }
    static func title(_ size: CGFloat)   -> Font { .system(size: size, weight: .medium) }
    static func body(_ size: CGFloat)    -> Font { .system(size: size, weight: .regular) }
    static func caption(_ size: CGFloat) -> Font { .system(size: size, weight: .medium) }
    static func mono(_ size: CGFloat)    -> Font { .system(size: size, weight: .semibold, design: .rounded) }
}
```

**Actions:**
- Replace any hardcoded `Color(...)` literals or hex strings scattered through AccuScan views with `AS.*` token references.
- Replace any ad-hoc `.font(.system(...))` calls with the `AS.display/title/body/caption/mono` helpers where they match.
- Confirm `.preferredColorScheme(.light)` is set on the root; white backgrounds everywhere; the live scan screen is the only dark surface; the scan-blue wall highlight is `#7DD3FC` and used ONLY on the scan overlay.
- Align the logo component to the `AQLogoView` pattern: `ASLogoView` loading `"accuscan-logo"` on the dark pill `Color(red:0.06,green:0.07,blue:0.13)` with a `Text("AccuScan")` fallback.
- Adopt the shared `StepDot`/`StepConnector` roadmap components if AccuScan shows any multi-step flow.

---

## 2. ARCHITECTURE ALIGNMENT

**Audit against `ScanCoordinator.swift` and `ContentView.swift`.**

**Required state:**
- AccuScan's root view must use the **same state-machine switch** as `ContentView`: `switch coordinator.state { .ready / .scanning / .processing / .complete(result) / .error(message) }`, with the same `.animation(.easeInOut(duration:0.4), value:)` on any guest/mode toggle.
- AccuScan's scan coordinator must be a `@MainActor final class ... : ObservableObject` and must contain **the full AccuQuote scan engine** from `ScanCoordinator.swift`:
  - `enum ScanMethod { lidar, poseFusion, manual }` with `displayName` / `accuracyLabel` / `accuracyHex`.
  - The `scanMethod` determination closure **including the iOS 26 RoomPlan workaround** (force `.poseFusion` on iOS 26+). If AccuScan currently lacks this workaround, add it — this is a known correctness fix.
  - `@objc(...) private final class SessionBridge` wrapping `RoomCaptureSessionDelegate` + `RoomCaptureViewDelegate`, including the `init?(coder:)`/`encode(with:)` `fatalError()` and the no-op delegate stubs.
  - Full LiDAR path with the `AVCaptureDevice.authorizationStatus` permission gate and the two `NotificationCenter` observers (`handleSessionInterruptionEnded`, `handleForeground` with 0.3s `asyncAfter`). If AccuScan is missing the interruption/foreground recovery, add it.
  - Full pose-fusion path: 4 Hz `Timer`, `ingestFrame`, `ingestDepthMap` (camera-intrinsics back-projection, 16px sparse grid, 0.1–8.0m depth clamp), `stopPoseFusion`.
  - Dimension extraction: `resultFromLiDAR`, `resultFromPointCloud` (IQR filter + bounding box + `clamped`), `stubbedResult`.
  - The `Double.clamped(_:_:)` / `Double.rounded(to:)` extensions.
- Concurrency conventions must match AccuQuote: all UI-state mutation on `@MainActor`; hops via `Task { @MainActor in ... }`; `@preconcurrency import ARKit`; never mutate `@Published` off the main actor.

**Actions:** Diff AccuScan's coordinator against the reference and port any missing logic. If AccuScan reimplemented any of this differently, replace its version with the reference version.

---

## 3. PERSISTENCE ALIGNMENT

**Audit against `QuoteHistory.swift`.**

**Required state:** AccuScan's scan-history store must mirror `QuoteHistoryStore`:
- `@MainActor final class ScanHistoryStore: ObservableObject` with `static let shared` and `@Published private(set) var scans: [SavedScan]`.
- File-backed JSON (`as_scan_history.json`) via the `nonisolated static var fileURL` documentDirectory pattern.
- **UserDefaults → file migration** in `load()` under a `legacyDefaultsKey` (if AccuScan currently persists only to UserDefaults, this migration is the key upgrade — add it).
- `persistAsync()` using `Task.detached(priority: .utility)` + `try? data.write(to:options:.atomic)`.
- Codable models using the **backwards-compatible custom decoder** pattern (`init(from:)` with `(try? c.decode(...)) ?? default` for any field that didn't exist in older builds). This guarantees old users' saved scans survive the update.

**Actions:** If AccuScan stores scans in UserDefaults or `@AppStorage`, migrate to the file-backed store with the one-time UserDefaults import. Add custom decoders so existing saved scans decode cleanly.

---

## 4. CLOUD/API + SECURITY ALIGNMENT

**Audit against `QuoteGenerationService.swift` networking and `APIKeys_swift.example`.**

AccuScan is free and primarily offline, but apply the same hygiene wherever it touches the network (notifications, analytics, asset download):
- Any secret lives in `APIKeys.swift` (gitignored). Commit `APIKeys.swift.example` with placeholder + console URL comment, exactly like the reference.
- Validate every URL: `guard let url = URL(string:) else { throw URLError(.badURL) }` before building a request.
- If AccuScan makes any Anthropic call, use the identical header set (`x-api-key`, `anthropic-version: 2023-06-01`), 30s timeout, JSON-only prompting, and graceful failure into a typed error state.
- If AccuScan is fully offline, confirm zero secrets ship in the binary and state this explicitly.

---

## 5. INFO.PLIST ALIGNMENT

**Audit against the reference `Info.plist`.** AccuScan's plist must match the reference structure with AccuScan strings:
- `CFBundleDevelopmentRegion` = `en-GB`; display name `AccuScan`.
- `NSCameraUsageDescription` framed for room scanning; keep location / photo-library keys consistent with what AccuScan actually uses (remove any it does not use — App Store rejects unused purpose strings).
- `BGTaskSchedulerPermittedIdentifiers` = `["com.accuscan.scan.asset-download"]`; `UIBackgroundModes` = `["processing"]` (only if AccuScan uses background asset download; otherwise omit).
- `UIRequiredDeviceCapabilities` = `["arm64","arkit"]`; portrait only; `ITSAppUsesNonExemptEncryption` = `false`.
- Deep link scheme `accuscan`, `CFBundleURLName` = `com.accuscan.scan`.

---

## 6. INTER-APP DYNAMICS ALIGNMENT

Confirm AccuScan's Trojan-horse funnel matches the current cross-app convention shared with AccuPlan:
- Notification permission requested after first successful scan (utility framing).
- 90-day conversion sequence (Day 0 / 3 / 7 / 14 / 30 / 60 / 90) with the timing rules (never 20:00–07:00, max 1 per 3 days, suppress if opened in last 24h).
- AccuQuote upsell breadcrumb appears only after the 3rd saved scan.
- Deep-link interoperability: AccuScan should be able to hand a scan to AccuQuote via the `accuquote://` scheme, and accept inbound `accuscan://` links.

---

## 7. ACCEPTANCE CRITERIA (POST-UPDATE)

- [ ] `enum AS` token values are byte-for-byte identical to `enum AQ`; no stray hardcoded colours or fonts remain.
- [ ] Root view uses the `.ready/.scanning/.processing/.complete/.error` switch with the 0.4s transition.
- [ ] Scan coordinator contains the full reference engine including the **iOS 26 poseFusion workaround** and the **session interruption/foreground recovery observers**.
- [ ] All `@Published` mutations occur on `@MainActor`; `@preconcurrency import ARKit` present; no main-actor violations under Swift strict concurrency.
- [ ] Scan history is **file-backed JSON** with a **one-time UserDefaults migration**; existing users' saved scans survive the update.
- [ ] Codable models use backwards-compatible decoders; old records decode with defaulted new fields.
- [ ] No hardcoded secrets; `APIKeys.swift` gitignored; `.example` committed; URLs validated; offline state explicit if applicable.
- [ ] Info.plist matches reference structure; no unused purpose strings; portrait; ARKit required; no non-exempt encryption.
- [ ] Trojan-horse funnel matches the shared convention; deep links interoperate with AccuQuote.
- [ ] Light theme everywhere; only live scan dark; scan-blue `#7DD3FC` only on overlay; no placeholder/Lorem text.
- [ ] App builds clean in Xcode with zero warnings; runs on iPhone 12 Pro / 14 Pro / 15 Pro; 60fps during scan; cold launch < 1.5s.
- [ ] A senior engineer diffing AccuScan against AccuQuote sees the same conventions throughout — the alignment goal is met.
