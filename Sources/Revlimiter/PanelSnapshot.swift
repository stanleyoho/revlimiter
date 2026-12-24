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
        case unsupportedLocale(String)
        case missingLocaleBundle(String)
        case missingImage(String)

        var errorDescription: String? {
            switch self {
            case .missingSnapshotPath: String(localized: "Set REVLIMITER_RENDER_SNAPSHOTS to a snapshots.json path.")
            case .unreadableSnapshot(let path): String(localized: "Could not load snapshots from \(path).")
            case .invalidDate(let value): String(localized: "Invalid ISO 8601 render time: \(value).")
            case .unsupportedLocale(let value): String(localized: "Unsupported panel render locale: \(value). Use en or zh-Hant.")
            case .missingLocaleBundle(let value): String(localized: "Could not find panel translations for \(value).")
            case .missingImage(let name): String(localized: "Could not render \(name).")
            }
        }
    }

    static func render(to directory: String, environment: [String: String]) throws {
        if environment["REVLIMITER_RENDER_SETTINGS"] == "1" {
            try renderSettings(to: URL(fileURLWithPath: directory, isDirectory: true))
            return
        }
        guard let path = environment["REVLIMITER_RENDER_SNAPSHOTS"], !path.isEmpty else {
            throw RenderError.missingSnapshotPath
        }
        let snapshots: [ProviderID: ProviderSnapshot]
        do {
            snapshots = try SnapshotFile(url: URL(fileURLWithPath: path)).loadValidated()
        } catch {
            throw RenderError.unreadableSnapshot(path)
        }

        let now: Date
        if let value = environment["REVLIMITER_RENDER_NOW"] {
            guard let date = DateParsing.iso8601(value) else { throw RenderError.invalidDate(value) }
            now = date
        } else {
            now = Date()
        }

        let localization = try localization(for: environment["REVLIMITER_RENDER_LOCALE"])
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var states = snapshots.mapValues { snapshot in
            var localized = snapshot
            for index in localized.limits.indices {
                let label = localized.limits[index].label
                if label == "5-hour" { localized.limits[index].label = localization.string("5-hour") }
                if label == "Weekly" { localized.limits[index].label = localization.string("Weekly") }
            }
            return ProviderState(snapshot: localized, lastSuccess: localized.fetchedAt)
        }
        if environment["REVLIMITER_WAITING"] == "1" { states[.claude] = ProviderState(lastError: .notSetUp) }
        for (name, scheme) in [("panel-light.png", ColorScheme.light), ("panel-dark.png", .dark)] {
            let view = PanelProvidersView(states: states, now: now, warn: 80, critical: 95)
                .padding(12)
                .frame(width: 340)
                .background(Color(nsColor: .windowBackgroundColor))
                .environment(\.colorScheme, scheme)
                .environment(\.locale, localization.locale)
                .environment(\.panelLocalization, localization)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw RenderError.missingImage(name) }
            try data.write(to: output.appendingPathComponent(name), options: .atomic)
        }
    }

    private static func renderSettings(to output: URL) throws {
        let environment = ProcessInfo.processInfo.environment
        _ = NSApplication.shared
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let suite = UUID().uuidString
        guard let defaults = UserDefaults(suiteName: suite) else { throw RenderError.missingImage(suite) }
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = AppSettings(defaults: defaults)
        settings.showFloatingPill = true
        for language in ["en", "zh-Hant"] {
            if let requested = environment["REVLIMITER_RENDER_LOCALE"], requested != language { continue }
            let localization = try localization(for: language)
            for theme in ["light", "dark"] {
                let dark = theme == "dark"
                for visible in [true, false] {
                    settings.claudeUsageEnabled = environment["REVLIMITER_CLAUDE"] != nil
                    settings.claudeError = environment["REVLIMITER_CLAUDE"] == "error" ?
                        localization.string("Another tool changed the status line. Turn Claude usage off and back on.") : nil
                    settings.showMenuBarIcon = visible
                    let name = "settings-\(language)-\(theme)-\(visible ? "visible" : "hidden").png"
                    let view = SettingsView(settings: settings, runningVersion: "1.0.1") {}
                        .frame(width: 340)
                        .background(Color(nsColor: .windowBackgroundColor))
                        .environment(\.locale, localization.locale)
                        .environment(\.colorScheme, dark ? .dark : .light)
                    let host = NSHostingView(rootView: view)
                    host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
                    window.contentView = host
                    window.appearance = host.appearance
                    host.setFrameSize(host.fittingSize)
                    host.layoutSubtreeIfNeeded()
                    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)
                    else { throw RenderError.missingImage(name) }
                    window.displayIfNeeded()
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    guard let data = bitmap.representation(using: .png, properties: [:])
                    else { throw RenderError.missingImage(name) }
                    try data.write(to: output.appendingPathComponent(name), options: .atomic)
                }
            }
        }
    }

    private static func localization(for requestedLocale: String?) throws -> PanelLocalization {
        let identifier = requestedLocale
            ?? Locale.preferredLanguages.lazy.compactMap(supportedLocale(for:)).first
            ?? "en"
        guard identifier == "en" || identifier == "zh-Hant" else { throw RenderError.unsupportedLocale(identifier) }
        let directory = "\(identifier).lproj"
        let sourceResources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
        let roots = [Bundle.main.resourceURL, sourceResources].compactMap { $0 }
        for root in roots {
            let url = root.appendingPathComponent(directory, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("Localizable.strings").path),
               let bundle = Bundle(url: url) {
                return PanelLocalization(locale: Locale(identifier: identifier), bundle: bundle)
            }
        }
        throw RenderError.missingLocaleBundle(identifier)
    }

    private static func supportedLocale(for preferredLanguage: String) -> String? {
        let language = Locale(identifier: preferredLanguage).language
        switch language.languageCode?.identifier {
        case "en": return "en"
        case "zh":
            if let script = language.script?.identifier {
                return script == "Hant" ? "zh-Hant" : nil
            }
            guard let region = language.region?.identifier, ["TW", "HK", "MO"].contains(region) else { return nil }
            return "zh-Hant"
        default: return nil
        }
    }
}
#endif
