// Makes the product images for the README and the App Store.
//
// The script runs the screenshot tour in light mode and in dark mode on an iPhone simulator.
// Then it puts each screenshot in a device frame with a headline, and writes:
//
// - `docs/media/*.jpg`: the README images, at half size.
// - `build/marketing/<appearance>/*.png`: the App Store screenshots, at full size (1320 x 2868).
//
// Run it with `make media`. To use the screenshots of an earlier run, add `--skip-capture`.

import AppKit
import SwiftUI

// MARK: - Configuration

let repository = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let simulatorName = ProcessInfo.processInfo.environment["MEDIA_SIMULATOR"] ?? "iPhone 18 Pro Max"
let runtime = ProcessInfo.processInfo.environment["MEDIA_RUNTIME"] ?? "27.2"
let skipsCapture = CommandLine.arguments.contains("--skip-capture")
let captureDirectory = repository.appending(path: "build/marketing/screenshots")
let appStoreDirectory = repository.appending(path: "build/marketing")
let readmeDirectory = repository.appending(path: "docs/media")

/// The size of an App Store screenshot for the 6.9-inch iPhone, in pixels.
let canvas = CGSize(width: 1320, height: 2868)

enum Appearance: String, CaseIterable {
    case light, dark
}

// MARK: - Panels

struct Panel {
    enum Content {
        case screen(String)
        case widgets
        case privacy
    }

    let name: String
    let headline: String
    let subtitle: String
    let accent: Color
    let content: Content
}

let panels: [Panel] = [
    Panel(
        name: "01-watching", headline: "Know what's\non tonight",
        subtitle: "Your shows, sorted by the next episode.",
        accent: Color(0x0A84FF), content: .screen("1-watching")),
    Panel(
        name: "02-calendar", headline: "Every new episode\nat a glance",
        subtitle: "See each release by month, week, or day.",
        accent: Color(0x30B0C7), content: .screen("4-calendar-month")),
    Panel(
        name: "03-progress", headline: "Pick up where\nyou left off",
        subtitle: "Mark an episode watched with one tap.",
        accent: Color(0x5E5CE6), content: .screen("2-detail")),
    Panel(
        name: "04-plans", headline: "Plan your\nwatch nights",
        subtitle: "Choose a time for any episode and get a reminder.",
        accent: Color(0xFF9F0A), content: .screen("5-calendar-week")),
    Panel(
        name: "05-where-to-watch", headline: "Find where\nto stream it",
        subtitle: "Services in your country, from JustWatch.",
        accent: Color(0x30D158), content: .screen("3b-where-to-watch")),
    Panel(
        name: "06-no-spoilers", headline: "Spoilers stay\nhidden",
        subtitle: "Episode titles wait until you watch.",
        accent: Color(0xBF5AF2), content: .screen("8c-episode-guide")),
    Panel(
        name: "07-widgets", headline: "Up Next on your\nHome Screen",
        subtitle: "Check off an episode without opening the app.",
        accent: Color(0xFF375F), content: .widgets),
    Panel(
        name: "08-search", headline: "Add a show\nin seconds",
        subtitle: "Search the full TVmaze catalog of shows.",
        accent: Color(0x00C7BE), content: .screen("10-search-results")),
    Panel(
        name: "09-privacy", headline: "Private\nby design",
        subtitle: "Your library stays in your own iCloud account.",
        accent: Color(0x0A84FF), content: .privacy),
]

// MARK: - Capture

@discardableResult
func run(_ arguments: [String], quiet: Bool = false) throws -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = arguments
    process.currentDirectoryURL = repository
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = quiet ? FileHandle.nullDevice : pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    let output = String(decoding: data, as: UTF8.self)
    guard process.terminationStatus == 0 else {
        throw MediaError("xcrun \(arguments.joined(separator: " ")) failed:\n\(output.suffix(2000))")
    }
    return output
}

struct MediaError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct DeviceList: Decodable {
    struct Device: Decodable {
        let name: String
        let udid: String
        let state: String
    }
    let devices: [String: [Device]]
}

/// Finds the simulator, for example "iPhone 18 Pro Max" with iOS 27.2, and boots it.
func bootedSimulator() throws -> String {
    let json = try run(["simctl", "list", "devices", "available", "-j"])
    let list = try JSONDecoder().decode(DeviceList.self, from: Data(json.utf8))
    let suffix = "iOS-" + runtime.replacingOccurrences(of: ".", with: "-")
    guard
        let device = list.devices.first(where: { $0.key.hasSuffix(suffix) })?.value
            .first(where: { $0.name == simulatorName })
    else { throw MediaError("No \(simulatorName) simulator with iOS \(runtime)") }
    if device.state != "Booted" {
        try run(["simctl", "boot", device.udid])
    }
    try run(["simctl", "bootstatus", device.udid, "-b"], quiet: true)
    return device.udid
}

struct AttachmentManifest: Decodable {
    struct Test: Decodable {
        let attachments: [Attachment]
    }
    struct Attachment: Decodable {
        let exportedFileName: String
        let suggestedHumanReadableName: String
    }
}

/// Runs the screenshot tour and copies each screenshot to `<captureDirectory>/<appearance>/<step>.png`.
func capture(_ appearance: Appearance, on udid: String) throws {
    print("Capturing the \(appearance.rawValue) screenshots on \(simulatorName)")
    try run([
        "simctl", "status_bar", udid, "override", "--time", "9:41", "--dataNetwork", "wifi",
        "--wifiMode", "active", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4",
        "--batteryState", "discharging", "--batteryLevel", "100",
    ])
    try run(["simctl", "ui", udid, "appearance", appearance.rawValue])

    let results = repository.appending(path: "build/marketing/Tour-\(appearance.rawValue).xcresult")
    let exported = repository.appending(path: "build/marketing/attachments-\(appearance.rawValue)")
    let destination = captureDirectory.appending(path: appearance.rawValue)
    for url in [results, exported, destination] { try? FileManager.default.removeItem(at: url) }
    try run([
        "xcodebuild", "-project", "TvTracker.xcodeproj", "-scheme", "TvTracker",
        "-destination", "platform=iOS Simulator,id=\(udid)", "-derivedDataPath", "build/DerivedData",
        "-only-testing:TvTrackerUITests/ScreenshotTour", "-resultBundlePath", results.path, "test",
    ])
    try run([
        "xcresulttool", "export", "attachments", "--path", results.path, "--output-path", exported.path,
    ])

    let manifest = try JSONDecoder().decode(
        [AttachmentManifest.Test].self,
        from: Data(contentsOf: exported.appending(path: "manifest.json"))
    )
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    for attachment in manifest.flatMap(\.attachments) {
        // The tour names each attachment "<step>_0_<UUID>.png".
        guard let step = attachment.suggestedHumanReadableName.components(separatedBy: "_0_").first else { continue }
        try FileManager.default.copyItem(
            at: exported.appending(path: attachment.exportedFileName),
            to: destination.appending(path: "\(step).png")
        )
    }
}

// MARK: - Drawing

extension Color {
    init(_ rgb: UInt32) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

struct Palette {
    let appearance: Appearance

    var title: Color { appearance == .light ? Color(0x0B1220) : .white }
    var subtitle: Color { appearance == .light ? Color(0x4A5468) : Color(0xA9B1C2) }
    var base: Color { appearance == .light ? Color(0xF5F7FB) : Color(0x07090F) }
    var card: Color { appearance == .light ? .white : Color(0x161A24) }
}

/// A soft background: the base color with a glow of the accent color at the top.
struct Backdrop: View {
    let accent: Color
    let palette: Palette

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                palette.base
                LinearGradient(
                    colors: [accent.opacity(palette.appearance == .light ? 0.22 : 0.30), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
                Circle()
                    .fill(accent.opacity(palette.appearance == .light ? 0.30 : 0.38))
                    .frame(width: size.width * 1.1)
                    .blur(radius: size.width * 0.18)
                    .offset(x: size.width * 0.35, y: -size.height * 0.30)
                Circle()
                    .fill(accent.opacity(palette.appearance == .light ? 0.14 : 0.20))
                    .frame(width: size.width * 0.9)
                    .blur(radius: size.width * 0.2)
                    .offset(x: -size.width * 0.45, y: size.height * 0.25)
            }
        }
    }
}

/// An iPhone with a Dynamic Island around a screenshot.
struct Phone: View {
    let screenshot: NSImage
    let width: CGFloat

    var body: some View {
        let screenWidth = width
        let screenHeight = width * screenshot.size.height / screenshot.size.width
        let bezel = width * 0.032
        let radius = width * 0.135
        Image(nsImage: screenshot)
            .resizable()
            .interpolation(.high)
            .frame(width: screenWidth, height: screenHeight)
            .clipShape(.rect(cornerRadius: radius, style: .continuous))
            .overlay(alignment: .top) {
                Capsule()
                    .fill(.black)
                    .frame(width: screenWidth * 0.286, height: screenWidth * 0.084)
                    .padding(.top, screenWidth * 0.026)
            }
            .padding(bezel)
            .background {
                RoundedRectangle(cornerRadius: radius + bezel, style: .continuous)
                    .fill(Color(0x101114))
            }
            .overlay {
                RoundedRectangle(cornerRadius: radius + bezel, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color(0x6B6F78), Color(0x2A2C31), Color(0x55585F)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: bezel * 0.28
                    )
            }
            .shadow(color: .black.opacity(0.28), radius: width * 0.05, y: width * 0.03)
    }
}

/// The headline and subtitle at the top of a panel.
struct Caption: View {
    let panel: Panel
    let palette: Palette
    let scale: CGFloat

    var body: some View {
        VStack(spacing: 30 * scale) {
            Text(panel.headline)
                .font(.system(size: 112 * scale, weight: .bold))
                .kerning(-1.5 * scale)
                .foregroundStyle(palette.title)
            Text(panel.subtitle)
                .font(.system(size: 52 * scale, weight: .regular))
                .foregroundStyle(palette.subtitle)
        }
        .multilineTextAlignment(.center)
        .lineSpacing(4 * scale)
        .frame(maxWidth: 1120 * scale)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct PanelView: View {
    let panel: Panel
    let palette: Palette
    let screenshots: URL

    var body: some View {
        ZStack {
            Backdrop(accent: panel.accent, palette: palette)
            VStack(spacing: 0) {
                Caption(panel: panel, palette: palette, scale: 1)
                    .frame(height: 420, alignment: .top)
                    .padding(.top, 170)
                content
            }
        }
        .frame(width: canvas.width, height: canvas.height)
        .clipped()
    }

    @ViewBuilder private var content: some View {
        switch panel.content {
        case .screen(let step):
            Spacer(minLength: 0)
            Phone(screenshot: screenshot(step, in: screenshots), width: 960)
                .padding(.bottom, 96)
        case .widgets:
            Spacer(minLength: 0)
            WidgetsShowcase(screenshots: screenshots, accent: panel.accent, palette: palette)
            Spacer(minLength: 0)
        case .privacy:
            Spacer(minLength: 0)
            PrivacyCard(accent: panel.accent, palette: palette)
            Spacer(minLength: 0)
        }
    }
}

func screenshot(_ step: String, in directory: URL) -> NSImage {
    let url = directory.appending(path: "\(step).png")
    guard let image = NSImage(contentsOf: url) else {
        fatalError("Missing screenshot \(url.path). Run the script without --skip-capture.")
    }
    return image
}

/// The Up Next widgets on a Home Screen and a Lock Screen.
struct WidgetsShowcase: View {
    let screenshots: URL
    let accent: Color
    let palette: Palette

    var body: some View {
        VStack(spacing: 64) {
            widget("8h-mediumWidgetPreview", cornerRadius: 66)
            HStack(spacing: 64) {
                widget("8h-smallWidgetPreview", cornerRadius: 66)
                lockScreen
            }
        }
        .padding(64)
        .background {
            RoundedRectangle(cornerRadius: 120, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.85), Color(0x5E5CE6)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: .black.opacity(0.25), radius: 50, y: 30)
        }
    }

    private var lockScreen: some View {
        VStack(spacing: 18) {
            Text("Tuesday, November 3")
                .font(.system(size: 34, weight: .semibold))
            Text("9:41")
                .font(.system(size: 150, weight: .bold, design: .rounded))
                .padding(.bottom, 12)
            widget("8h-lockScreenWidgetPreview", cornerRadius: 36)
                .scaleEffect(0.86)
                .frame(width: 444, height: 196)
        }
        .foregroundStyle(.white)
        .frame(width: 510, height: 510)
        .background(.black.opacity(0.25), in: .rect(cornerRadius: 66, style: .continuous))
    }

    private func widget(_ step: String, cornerRadius: CGFloat) -> some View {
        let image = screenshot(step, in: screenshots)
        // The element screenshots are at the device scale (3x), so one pixel is one canvas point.
        return Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: image.pixelWidth, height: image.pixelHeight)
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 24, y: 10)
    }
}

/// The privacy promises of the app.
struct PrivacyCard: View {
    let accent: Color
    let palette: Palette

    private let rows: [(symbol: String, title: String, detail: String)] = [
        ("lock.icloud.fill", "Your own iCloud", "Shows, progress, and plans sync to your devices."),
        ("person.crop.circle.badge.xmark", "No account", "Nothing to sign up for. Open the app and add a show."),
        ("hand.raised.fill", "No tracking", "No analytics, no telemetry, and no ads."),
        ("laptopcomputer.and.iphone", "iPhone, iPad, and Mac", "The same library on each device."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 72) {
            ForEach(rows, id: \.title) { row in
                HStack(spacing: 44) {
                    Image(systemName: row.symbol)
                        .font(.system(size: 64, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 140, height: 140)
                        .background(accent.gradient, in: .rect(cornerRadius: 36, style: .continuous))
                    VStack(alignment: .leading, spacing: 10) {
                        Text(row.title)
                            .font(.system(size: 54, weight: .bold))
                            .foregroundStyle(palette.title)
                        Text(row.detail)
                            .font(.system(size: 40))
                            .foregroundStyle(palette.subtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .padding(80)
        .frame(width: 1140, alignment: .leading)
        .background(palette.card, in: .rect(cornerRadius: 90, style: .continuous))
        .shadow(color: .black.opacity(palette.appearance == .light ? 0.10 : 0.4), radius: 40, y: 20)
    }
}

/// The wide README banner: the app icon, the name, and three phones.
struct Hero: View {
    static let size = CGSize(width: 2400, height: 1260)

    let palette: Palette
    let screenshots: URL

    var body: some View {
        ZStack {
            Backdrop(accent: Color(0x0A84FF), palette: palette)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 36) {
                    Image(nsImage: NSImage(contentsOf: iconURL) ?? NSImage())
                        .resizable()
                        .frame(width: 200, height: 200)
                        .clipShape(.rect(cornerRadius: 46, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 46, style: .continuous)
                                .strokeBorder(.white.opacity(palette.appearance == .dark ? 0.18 : 0), lineWidth: 2)
                        }
                        .shadow(color: .black.opacity(0.25), radius: 20, y: 10)
                    Text("TV Tracker")
                        .font(.system(size: 132, weight: .bold))
                        .kerning(-2)
                        .foregroundStyle(palette.title)
                    Text("Never miss a new episode\nof the shows you watch.")
                        .font(.system(size: 60, weight: .medium))
                        .foregroundStyle(palette.subtitle)
                        .lineSpacing(6)
                    Text("iPhone · iPad · Mac")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(Color(0x0A84FF))
                        .padding(.top, 8)
                }
                .padding(.leading, 150)
                Spacer()
                ZStack {
                    Phone(screenshot: screenshot("4-calendar-month", in: screenshots), width: 400)
                        .rotationEffect(.degrees(-7))
                        .offset(x: -330, y: 70)
                    Phone(screenshot: screenshot("2-detail", in: screenshots), width: 400)
                        .rotationEffect(.degrees(7))
                        .offset(x: 330, y: 70)
                    Phone(screenshot: screenshot("1-watching", in: screenshots), width: 450)
                }
                .frame(width: 1250)
                .padding(.trailing, 60)
            }
        }
        .frame(width: Hero.size.width, height: Hero.size.height)
        .clipped()
    }

    /// The standard icon has an opaque background, so it shows on both backdrops. The dark icon is transparent.
    private var iconURL: URL {
        repository.appending(path: "TvTracker/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
    }
}

extension NSImage {
    var pixelWidth: CGFloat { CGFloat(representations.first?.pixelsWide ?? Int(size.width)) }
    var pixelHeight: CGFloat { CGFloat(representations.first?.pixelsHigh ?? Int(size.height)) }
}

// MARK: - Output

enum FileFormat {
    case png
    case jpeg

    var type: NSBitmapImageRep.FileType { self == .png ? .png : .jpeg }
    var fileExtension: String { self == .png ? "png" : "jpg" }
}

@MainActor
func write<Content: View>(_ view: Content, scale: CGFloat, format: FileFormat, to url: URL) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    guard let image = renderer.cgImage else { throw MediaError("Couldn't render \(url.lastPathComponent)") }
    let bitmap = NSBitmapImageRep(cgImage: image)
    let properties: [NSBitmapImageRep.PropertyKey: Any] = format == .jpeg ? [.compressionFactor: 0.86] : [:]
    guard let data = bitmap.representation(using: format.type, properties: properties) else {
        throw MediaError("Couldn't encode \(url.lastPathComponent)")
    }
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url)
}

@MainActor
func compose() throws {
    for appearance in Appearance.allCases {
        let palette = Palette(appearance: appearance)
        let screenshots = captureDirectory.appending(path: appearance.rawValue)
        for panel in panels {
            let view = PanelView(panel: panel, palette: palette, screenshots: screenshots)
                .environment(\.colorScheme, appearance == .light ? .light : .dark)
            try write(
                view, scale: 1, format: .png,
                to: appStoreDirectory.appending(path: "\(appearance.rawValue)/\(panel.name).png"))
            try write(
                view, scale: 0.5, format: .jpeg,
                to: readmeDirectory.appending(path: "\(panel.name)-\(appearance.rawValue).jpg"))
        }
        let hero = Hero(palette: palette, screenshots: screenshots)
            .environment(\.colorScheme, appearance == .light ? .light : .dark)
        try write(
            hero, scale: 0.5, format: .jpeg, to: readmeDirectory.appending(path: "hero-\(appearance.rawValue).jpg"))
        print("Wrote the \(appearance.rawValue) images")
    }
}

do {
    if !skipsCapture {
        let udid = try bootedSimulator()
        for appearance in Appearance.allCases {
            try capture(appearance, on: udid)
        }
        try run(["simctl", "status_bar", udid, "clear"])
        try run(["simctl", "ui", udid, "appearance", "light"])
    }
    try MainActor.assumeIsolated { try compose() }
    print("README images: \(readmeDirectory.path)")
    print("App Store screenshots: \(appStoreDirectory.path)")
} catch {
    FileHandle.standardError.write(Data("error: \(error)\n".utf8))
    exit(1)
}
