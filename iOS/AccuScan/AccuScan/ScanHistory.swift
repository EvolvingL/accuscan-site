import SwiftUI
import Foundation

// MARK: - Saved Scan models

struct SavedScan: Identifiable, Codable {
    let id: String
    let savedAt: Date
    let roomType: String
    let floorArea: Double
    let length: Double
    let width: Double
    let height: Double
    let wallCount: Int
    let doorCount: Int
    let windowCount: Int
    let scanMethod: String   // "lidar" | "poseFusion" | "manual"

    // Backwards-compatible decode — new fields default gracefully
    enum CodingKeys: String, CodingKey {
        case id, savedAt, roomType, floorArea, length, width, height
        case wallCount, doorCount, windowCount, scanMethod
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id          = try c.decode(String.self,  forKey: .id)
        savedAt     = try c.decode(Date.self,    forKey: .savedAt)
        roomType    = try c.decode(String.self,  forKey: .roomType)
        floorArea   = try c.decode(Double.self,  forKey: .floorArea)
        length      = try c.decode(Double.self,  forKey: .length)
        width       = try c.decode(Double.self,  forKey: .width)
        height      = try c.decode(Double.self,  forKey: .height)
        wallCount   = (try? c.decode(Int.self,    forKey: .wallCount))   ?? 4
        doorCount   = (try? c.decode(Int.self,    forKey: .doorCount))   ?? 1
        windowCount = (try? c.decode(Int.self,    forKey: .windowCount)) ?? 1
        scanMethod  = (try? c.decode(String.self, forKey: .scanMethod))  ?? "poseFusion"
    }
    init(id: String, savedAt: Date, roomType: String, floorArea: Double,
         length: Double, width: Double, height: Double,
         wallCount: Int, doorCount: Int, windowCount: Int, scanMethod: String) {
        self.id = id; self.savedAt = savedAt; self.roomType = roomType
        self.floorArea = floorArea; self.length = length; self.width = width
        self.height = height; self.wallCount = wallCount; self.doorCount = doorCount
        self.windowCount = windowCount; self.scanMethod = scanMethod
    }

    var wallArea: Double { 2 * (length + width) * height }
}

// MARK: - Scan History Store (file-backed, mirrors QuoteHistoryStore)

@MainActor
final class ScanHistoryStore: ObservableObject {
    static let shared = ScanHistoryStore()

    @Published private(set) var scans: [SavedScan] = []

    private static let legacyDefaultsKey = "as_scan_history"
    private nonisolated static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("as_scan_history.json")
    }

    private init() { load() }

    func save(_ scan: SavedScan) {
        scans.insert(scan, at: 0)
        persistAsync()
        // After 3rd save: show AccuQuote upsell breadcrumb
        if scans.count == 3 {
            NotificationCenter.default.post(name: .accuscanShowUpsell, object: nil)
        }
    }

    func delete(id: String) {
        scans.removeAll { $0.id == id }
        persistAsync()
    }

    // MARK: - I/O

    private func load() {
        let url = Self.fileURL
        if FileManager.default.fileExists(atPath: url.path) {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([SavedScan].self, from: data) {
                scans = decoded
                return
            }
        }
        // One-time migration from UserDefaults
        if let data = UserDefaults.standard.data(forKey: Self.legacyDefaultsKey),
           let decoded = try? JSONDecoder().decode([SavedScan].self, from: data) {
            scans = decoded
            persistAsync()
            UserDefaults.standard.removeObject(forKey: Self.legacyDefaultsKey)
        }
    }

    private func persistAsync() {
        let snapshot = scans
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }
}

// MARK: - Notification names

extension Notification.Name {
    static let accuscanShowUpsell = Notification.Name("accuscanShowUpsell")
}

// MARK: - Scan History View

struct ScanHistoryView: View {
    @ObservedObject var store: ScanHistoryStore
    @Environment(\.dismiss) private var dismiss

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        NavigationView {
            Group {
                if store.scans.isEmpty {
                    VStack(spacing: 16) {
                        Spacer()
                        Image(systemName: "square.3.layers.3d")
                            .font(.system(size: 44, weight: .light))
                            .foregroundColor(AS.secondary.opacity(0.5))
                        Text("No scans yet")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(AS.ink)
                        Text("Your saved room scans will appear here.")
                            .font(.system(size: 14))
                            .foregroundColor(AS.secondary)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach(store.scans) { scan in
                            ScanHistoryRow(scan: scan, dateFormatter: dateFormatter)
                        }
                        .onDelete { offsets in
                            for i in offsets { store.delete(id: store.scans[i].id) }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Saved Scans")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }.foregroundColor(AS.secondary)
                }
            }
        }
    }
}

private struct ScanHistoryRow: View {
    let scan: SavedScan
    let dateFormatter: DateFormatter

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(scan.roomType.capitalized)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(AS.ink)
                Spacer()
                Text(dateFormatter.string(from: scan.savedAt))
                    .font(.system(size: 12))
                    .foregroundColor(AS.secondary)
            }
            HStack(spacing: 8) {
                Text(String(format: "%.1fm²", scan.floorArea))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AS.blue)
                Text("·").foregroundColor(AS.rule)
                Text(String(format: "%.2fm × %.2fm × %.2fm", scan.length, scan.width, scan.height))
                    .font(.system(size: 13))
                    .foregroundColor(AS.secondary)
            }
            HStack(spacing: 4) {
                Image(systemName: scan.scanMethod == "lidar" ? "sensor.tag.radiowaves.forward" : "camera")
                    .font(.system(size: 10))
                Text(scan.scanMethod == "lidar" ? "LiDAR" : scan.scanMethod == "manual" ? "Manual" : "Camera Sweep")
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(AS.secondary)
        }
        .padding(.vertical, 4)
    }
}
