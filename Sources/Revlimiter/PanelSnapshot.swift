#if DEBUG
import AppKit
import SwiftUI
import UsageCore

@MainActor
enum PanelSnapshot {
    private enum RenderError: LocalizedError {
        case missingSnapshotPath
        case unreadableSnapshot(String)
        case invalidDate(String)
        case missingImage(String)

        var errorDescription: String? {
            switch self {
            case .missingSnapshotPath: String(localized: "Set REVLIMITER_RENDER_SNAPSHOTS to a snapshots.json path.")
            case .unreadableSnapshot(let path): String(localized: "Could not load snapshots from \(path).")
            case .invalidDate(let value): String(localized: "Invalid ISO 8601 render time: \(value).")
            case .missingImage(let name): String(localized: "Could not render \(name).")
            }
        }
    }

    static func render(to directory: String, environment: [String: String]) throws {
        guard let path = environment["REVLIMITER_RENDER_SNAPSHOTS"], !path.isEmpty else {
            throw RenderError.missingSnapshotPath
        }
        let url = URL(fileURLWithPath: path)
        let snapshots = SnapshotFile(url: url).load()
        if snapshots.isEmpty {
            let data = try? Data(contentsOf: url)
            let payload = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            guard payload?["version"] as? Int == 1, (payload?["snapshots"] as? [Any])?.isEmpty == true
            else { throw RenderError.unreadableSnapshot(path) }
        }

        let now: Date
        if let value = environment["REVLIMITER_RENDER_NOW"] {
            guard let date = DateParsing.iso8601(value) else { throw RenderError.invalidDate(value) }
            now = date
        } else {
            now = Date()
        }

        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let states = snapshots.mapValues { ProviderState(snapshot: $0, lastSuccess: $0.fetchedAt) }
        for (name, scheme) in [("panel-light.png", ColorScheme.light), ("panel-dark.png", .dark)] {
            let view = PanelProvidersView(states: states, now: now, warn: 80, critical: 95)
                .padding(12)
                .frame(width: 340)
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw RenderError.missingImage(name) }
            try data.write(to: output.appendingPathComponent(name), options: .atomic)
        }
    }
}
#endif
