#!/usr/bin/env swift
// Puts rendered KEPT for iPhone screens into the App Store screenshot frame used in
// docs/ios/app-store/screenshots/ (issue #329). The iPhone twin of scripts/play-screenshots.py,
// written with CoreGraphics so it needs nothing installed.
//
//     swift scripts/app-store-screenshots.swift --all RAWDIR
//     swift scripts/app-store-screenshots.swift RAW.png OUT.png --caption "First line|Second line" --bg dawn --size 6.9
//     swift scripts/app-store-screenshots.swift --check OUT.png [OUT.png ...]
//     swift scripts/app-store-screenshots.swift --sheet SHEET.png
//
// The frame is the Play frame scaled to the two sizes App Store Connect asks for, 6.9" (1320 x 2868)
// and 6.5" (1284 x 2778): an opaque RGB canvas in one Daybreak colour, a one- or two-line caption in
// Bricolage Grotesque ExtraBold centred in the top band, and the screen at 80% of the canvas, clipped
// to a rounded rectangle over a soft shadow (with a faint ring on a dark ground). Type and margins
// scale with the canvas width from the Play frame's 1080; corner, shadow and ring scale with the
// screen's width from the Play frame's 687.
//
// `--all RAWDIR` frames the whole set (the `scenes` table below: file names, captions, grounds) from
// RAWDIR/<size>-<name>.png into docs/ios/app-store/screenshots/<size>/, then checks every file.
// `--sheet` lays the 6.9" set beside the Play set, pair by pair, for reviewing captions and scenes.
//
// RAW.png is a real screen, not a mock-up: render it on a Mac, no Simulator, with a Swift Testing
// test in ios/Packages/KeptFeatures/Tests/KeptFeaturesTests that draws each scene with the harness's
// `Render.png` at the iPhone's own size, scale and safe-area insets, from the fixtures the
// screenshot tests already use:
//
//     6.9": 440 x 956 pt at 3x, WindowInsets(statusBars: 62, navigationBars: 34)
//     6.5": 428 x 926 pt at 3x, WindowInsets(statusBars: 47, navigationBars: 34)
//
//     let view = KeptTheme(reduceMotion: true) {
//         scene.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
//             .background(DaybreakColors.cream).environment(\.windowInsets, insets)
//     }
//     .environment(\.keptFontScale, 1).environment(\.keptStaticRender, true).environment(\.displayScale, 3)
//     try Render.png(view, width: 440, height: 956, scale: 3, name: "6.9-01-habits-first")
//
//     01  WelcomeStep(onStart: {})
//     02  OnboardingPromisePage(s: OnboardingFixtures.promise, onDone: { _ in }, onClose: {})
//     03  HomeFrame(s: HomeFixtures.state(total: 2, done: 1, weekly: [HomeFixtures.goal(1, "Swim", 3, 0, 2, target: (30, "min"))]))
//     04  LockScreen(state: LockFixtures.state(2, 2), actions: LockActions())
//     05  LockScreen(state: LockFixtures.state(2, 1), actions: LockActions())
//     06  CollectionFrame(s: CollectionFixtures.day12)
//     07  BreakLockScreen(state: BreakFixtures.normal, secondsLeft: 60, onCancel: {}, onConfirm: {})
//     08  LockWindowStep(window: OnboardingFixtures.window, onChange: { _ in }, onBack: {}, onContinue: {})
//
// run with `KEPT_RENDER_DIR=RAWDIR swift test --filter AppStoreShots` in ios/Packages/KeptFeatures.
// That test is a throwaway and is not committed, so it never runs with the suite. Scenes 04 and 05
// are KEPT's own Locked screen: Apple's shield, which is what covers a locked app on an iPhone, can
// be drawn neither by the harness nor by the Simulator.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: #filePath).standardizedFileURL.deletingLastPathComponent().deletingLastPathComponent()
let fontFile = root.appendingPathComponent("ios/Packages/KeptUI/Sources/KeptUI/Resources/Fonts/bricolage_grotesque_display_extrabold.ttf")
let setFolder = root.appendingPathComponent("docs/ios/app-store/screenshots")
let playFolder = root.appendingPathComponent("docs/play/screenshots")

/// The canvas App Store Connect takes for each display size, in pixels.
let sizes: [String: (w: Int, h: Int)] = ["6.9": (1320, 2868), "6.5": (1284, 2778)]

/// The set, in store order: the file name, the caption (lines split with "|") and the ground.
let scenes: [(name: String, caption: String, ground: String)] = [
    ("01-habits-first", "Less doomscrolling.|More habits kept.", "night"),
    ("02-pick-your-habits", "Pick your habits", "lilac"),
    ("03-today", "Tick off today's|promises as you go", "purple"),
    ("04-apps-open", "All done?|Your apps open.", "rose"),
    ("05-lock-screen", "Apps locked till your|habits are done.", "dawn"),
    ("06-sprig-grows", "Keep your streak,|watch Sprig grow", "tide"),
    ("07-break-the-lock", "Breaking the lock|costs something", "cream"),
    ("08-lock-window", "Set your App|lock times", "dawn-gradient"),
]

typealias RGB = (r: Int, g: Int, b: Int)

let ink: RGB = (0x1E, 0x1B, 0x3C)
let cream: RGB = (0xFF, 0xF4, 0xE4)
/// Daybreak palette grounds, and whether the caption on them is light.
let grounds: [String: (colour: RGB, light: Bool)] = [
    "dawn": ((0xFF, 0xD0, 0xA6), false),
    "night": ((0x2B, 0x27, 0x60), true),
    "cream": ((0xFF, 0xF9, 0xF1), false),
    "rose": ((0xE9, 0xA9, 0x9A), false),
    "lilac": ((0xEC, 0xE9, 0xFF), false),
    "tide": ((0xBF, 0xD9, 0xF2), false),
    "purple": ((0x5B, 0x4B, 0xD6), true),
    "gold": ((0xFF, 0xC2, 0x3D), false),
]
/// The app icon's dawn sky, top to bottom.
let dawnGradient: [(at: Double, colour: RGB)] = [(0.0, (0xE9, 0xA9, 0x9A)), (0.55, (0xFF, 0xD0, 0xA6)), (1.0, (0xFF, 0xC2, 0x3D))]

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func colour(_ c: RGB, _ alpha: Double = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [CGFloat(c.r) / 255, CGFloat(c.g) / 255, CGFloat(c.b) / 255, CGFloat(alpha)])!
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// Where everything goes on a canvas of `w` x `h`, in pixels from the top left.
struct Frame {
    let w: Int
    let h: Int

    /// Against the Play frame's canvas (1080 wide): type and margins.
    var canvasScale: Double { Double(w) / 1080 }
    /// The screen is 80% of the canvas, on whole pixels each side.
    var phoneW: Int { 2 * Int((0.4 * Double(w)).rounded()) }
    /// The canvas is the iPhone's own screen size, so the screen keeps the canvas's shape.
    var phoneH: Int { Int((Double(phoneW) * Double(h) / Double(w)).rounded()) }
    var phoneX: Int { (w - phoneW) / 2 }
    var bottomMargin: Int { Int((52 * canvasScale).rounded()) }
    var phoneY: Int { h - bottomMargin - phoneH }
    /// Against the Play frame's screen (687 wide): corner, shadow and ring.
    var phoneScale: Double { Double(phoneW) / 687 }
    var radius: Double { (52 * phoneScale).rounded() }
    var shadowDy: Double { (24 * phoneScale).rounded() }
    var shadowSigma: Double { 28 * phoneScale }
    var ring: Double { (3 * phoneScale).rounded() }
    var fontPx: Double { (80 * canvasScale).rounded() }
    var linePitch: Double { (82 * canvasScale).rounded() }
    var tracking: Double { -0.3 * canvasScale }
    var captionSide: Double { 60 * canvasScale }
    var captionCentreY: Double { Double(phoneY) / 2 }
}

// The shadow is ink on a light ground. On a dark ground it is black, and a faint cream ring keeps a
// dark screen apart from it.
let shadowAlpha = 0.37, shadowAlphaDark = 0.52, ringAlpha = 0.215

func load(_ url: URL) -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fail("\(url.path): cannot read")
    }
    return image
}

/// An opaque sRGB canvas: no alpha channel, so the PNG written from it has none.
func canvas(_ w: Int, _ h: Int) -> CGContext {
    guard let context = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { fail("cannot make a \(w) x \(h) canvas") }
    context.interpolationQuality = .high
    return context
}

func write(_ context: CGContext, _ url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { fail("\(url.path): cannot write") }
    CGImageDestinationAddImage(destination, image, nil)
    if !CGImageDestinationFinalize(destination) { fail("\(url.path): cannot write") }
}

/// The caption cut, read from its file as `KeptFont` reads it: the five Bricolage files share one
/// PostScript name, so a font found by name could be any of them.
func captionFont(_ px: Double) -> CTFont {
    guard let provider = CGDataProvider(url: fontFile as CFURL), let font = CGFont(provider) else {
        fail("\(fontFile.path): cannot load the caption font")
    }
    return CTFontCreateWithGraphicsFont(font, px, nil, nil)
}

/// A line of text and its drawn width (the tracking after the last letter left off).
func textLine(_ text: String, _ font: CTFont, _ fill: CGColor, tracking: Double = 0) -> (line: CTLine, width: Double) {
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): fill,
        NSAttributedString.Key(kCTKernAttributeName as String): tracking,
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    return (line, CTLineGetTypographicBounds(line, nil, nil, nil) - tracking)
}

/// Draws `line` centred on `centreX` with its baseline `baseline` pixels from the top of a canvas `h` tall.
func draw(_ line: (line: CTLine, width: Double), in context: CGContext, centreX: Double, baseline: Double, h: Int) {
    context.textPosition = CGPoint(x: centreX - line.width / 2, y: Double(h) - baseline)
    CTLineDraw(line.line, context)
}

/// A rectangle given from the top left, as a path in the canvas's bottom-left coordinates.
func rounded(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ radius: Double, canvasH: Int, dx: Double = 0) -> CGPath {
    CGPath(roundedRect: CGRect(x: x + dx, y: Double(canvasH) - y - h, width: w, height: h), cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func compose(raw rawURL: URL, out: URL, caption: String, ground: String, size: String) {
    guard let (w, h) = sizes[size] else { fail("--size is one of \(sizes.keys.sorted().joined(separator: ", "))") }
    let lines = caption.components(separatedBy: "|")
    if lines.count > 2 { fail("a caption is one or two lines") }
    let f = Frame(w: w, h: h)
    let context = canvas(w, h)

    // The ground: one colour, or the dawn sky from top to bottom.
    let light: Bool
    if ground == "dawn-gradient" {
        light = false
        let gradient = CGGradient(colorsSpace: sRGB, colors: dawnGradient.map { colour($0.colour) } as CFArray, locations: dawnGradient.map { CGFloat($0.at) })!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
    } else if let g = grounds[ground] {
        light = g.light
        context.setFillColor(colour(g.colour))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
    } else {
        fail("--bg is one of \((grounds.keys.sorted() + ["dawn-gradient"]).joined(separator: ", "))")
    }

    let (x, y, pw, ph) = (Double(f.phoneX), Double(f.phoneY), Double(f.phoneW), Double(f.phoneH))

    // Shadow: the screen's shape, moved down and blurred. Only the shadow is drawn: the shape that
    // casts it stands off the canvas. CoreGraphics' blur is about twice a Gaussian's sigma.
    context.saveGState()
    let away = Double(w) * 2
    context.setShadow(
        offset: CGSize(width: -away, height: -f.shadowDy), blur: 2 * f.shadowSigma,
        color: light ? CGColor(colorSpace: sRGB, components: [0, 0, 0, shadowAlphaDark])! : colour(ink, shadowAlpha)
    )
    context.addPath(rounded(x, y, pw, ph, f.radius, canvasH: h, dx: away))
    context.setFillColor(CGColor(colorSpace: sRGB, components: [0, 0, 0, 1])!)
    context.fillPath()
    context.restoreGState()

    if light {
        context.addPath(rounded(x - f.ring, y - f.ring, pw + 2 * f.ring, ph + 2 * f.ring, f.radius + f.ring, canvasH: h))
        context.setFillColor(colour(cream, ringAlpha))
        context.fillPath()
    }

    // The screen, scaled to the frame and clipped to rounded corners.
    let raw = load(rawURL)
    if abs(Double(raw.height) / Double(raw.width) - ph / pw) > 0.01 {
        fail("\(rawURL.path): \(raw.width)x\(raw.height) is not the frame's aspect; render at the \(size)\" iPhone's size")
    }
    context.saveGState()
    context.addPath(rounded(x, y, pw, ph, f.radius, canvasH: h))
    context.clip()
    context.draw(raw, in: CGRect(x: x, y: Double(h) - y - ph, width: pw, height: ph))
    context.restoreGState()

    // The caption, its block centred on its letters (cap height) in the band above the screen.
    let font = captionFont(f.fontPx)
    let capHeight = CTFontGetCapHeight(font)
    let first = f.captionCentreY - (Double(lines.count - 1) * f.linePitch - capHeight) / 2
    for (i, text) in lines.enumerated() {
        let line = textLine(text, font, colour(light ? cream : ink), tracking: f.tracking)
        if line.width > Double(w) - 2 * f.captionSide { fail("caption line too wide: \(text)") }
        draw(line, in: context, centreX: Double(w) / 2, baseline: first + Double(i) * f.linePitch, h: h)
    }

    write(context, out)
}

/// True when `url` is a PNG of one of the App Store sizes with 8-bit RGB pixels and no transparency:
/// read from the file's own header (colour type 2) and its chunk list (no tRNS).
func check(_ url: URL) -> Bool {
    guard let data = try? Data(contentsOf: url), data.count > 33, data.prefix(8).elementsEqual([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else {
        print("\(url.path): not a PNG WRONG")
        return false
    }
    func be32(_ at: Int) -> Int { data[at..<(at + 4)].reduce(0) { $0 << 8 | Int($1) } }
    let (w, h, depth, type) = (be32(16), be32(20), Int(data[24]), Int(data[25]))
    var transparency = false
    var at = 8
    while at + 8 <= data.count {
        let name = String(decoding: data[(at + 4)..<(at + 8)], as: UTF8.self)
        if name == "tRNS" { transparency = true }
        if name == "IDAT" || name == "IEND" { break }
        at += 12 + be32(at)
    }
    let size = sizes.first { $0.value.w == w && $0.value.h == h }?.key
    let ok = size != nil && depth == 8 && type == 2 && !transparency
    let kind = type == 2 ? "RGB" : type == 6 ? "RGBA" : "colour type \(type)"
    print("\(url.path): \(w)x\(h) \(kind) \(depth)-bit\(transparency ? " tRNS" : "") \(ok ? "ok (\(size!)\")" : "WRONG")")
    return ok
}

/// The 6.9" set beside the Play set, two pairs to a row, each pair under its file name.
func sheet(_ out: URL) {
    let thumbH = 800.0, gap = 14.0, pairGap = 56.0, margin = 48.0, label = 64.0, perRow = 2
    let pairs = scenes.map { (name: $0.name, iphone: load(setFolder.appendingPathComponent("6.9/\($0.name).png")), play: load(playFolder.appendingPathComponent("\($0.name).png"))) }
    func width(_ image: CGImage) -> Double { (thumbH * Double(image.width) / Double(image.height)).rounded() }
    let pairW = pairs.map { width($0.iphone) + gap + width($0.play) }.max() ?? 0
    let rows = (pairs.count + perRow - 1) / perRow
    let w = Int(2 * margin + Double(perRow) * pairW + Double(perRow - 1) * pairGap)
    let h = Int(2 * margin + Double(rows) * (label + thumbH) + Double(rows - 1) * pairGap)
    let context = canvas(w, h)
    context.setFillColor(CGColor(colorSpace: sRGB, components: [1, 1, 1, 1])!)
    context.fill(CGRect(x: 0, y: 0, width: w, height: h))
    let font = captionFont(26)
    for (i, pair) in pairs.enumerated() {
        let left = margin + Double(i % perRow) * (pairW + pairGap)
        let top = margin + Double(i / perRow) * (label + thumbH + pairGap)
        let iw = width(pair.iphone), pw = width(pair.play)
        draw(textLine("\(pair.name) · iPhone 6.9\"", font, colour(ink)), in: context, centreX: left + iw / 2, baseline: top + 40, h: h)
        draw(textLine("Play", font, colour(ink)), in: context, centreX: left + iw + gap + pw / 2, baseline: top + 40, h: h)
        context.draw(pair.iphone, in: CGRect(x: left, y: Double(h) - top - label - thumbH, width: iw, height: thumbH))
        context.draw(pair.play, in: CGRect(x: left + iw + gap, y: Double(h) - top - label - thumbH, width: pw, height: thumbH))
    }
    write(context, out)
    print("\(out.path): \(w)x\(h)")
}

// MARK: - Command line

var arguments = Array(CommandLine.arguments.dropFirst())

func option(_ name: String) -> String? {
    guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
    let value = arguments[i + 1]
    arguments.removeSubrange(i...(i + 1))
    return value
}

let usage = """
    usage: app-store-screenshots.swift --all RAWDIR
           app-store-screenshots.swift RAW.png OUT.png --caption "First line|Second line" --bg GROUND --size 6.9|6.5
           app-store-screenshots.swift --check OUT.png [OUT.png ...]
           app-store-screenshots.swift --sheet SHEET.png
    """

if let rawDir = option("--all") {
    var ok = true
    for size in sizes.keys.sorted().reversed() {
        for scene in scenes {
            let out = setFolder.appendingPathComponent("\(size)/\(scene.name).png")
            compose(raw: URL(fileURLWithPath: rawDir).appendingPathComponent("\(size)-\(scene.name).png"), out: out, caption: scene.caption, ground: scene.ground, size: size)
            ok = check(out) && ok
        }
    }
    exit(ok ? 0 : 1)
} else if let out = option("--sheet") {
    sheet(URL(fileURLWithPath: out))
} else if arguments.first == "--check" {
    let files = arguments.dropFirst()
    if files.isEmpty { fail(usage) }
    exit(files.map { check(URL(fileURLWithPath: $0)) }.allSatisfy { $0 } ? 0 : 1)
} else {
    guard let caption = option("--caption"), let ground = option("--bg"), let size = option("--size"), arguments.count == 2 else { fail(usage) }
    let out = URL(fileURLWithPath: arguments[1])
    compose(raw: URL(fileURLWithPath: arguments[0]), out: out, caption: caption, ground: ground, size: size)
    exit(check(out) ? 0 : 1)
}
