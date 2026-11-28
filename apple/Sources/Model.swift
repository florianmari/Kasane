import CoreGraphics
import Observation
import SwiftUI

/// App state. Every pixel and every export comes from the Rust engine (gradient8-core).
@MainActor @Observable
final class Model {
    let families = allFamilies()
    let presets = allPresets()
    let palette = allColors()
    let sizes = allSizes()
    let thumbnails: [String: CGImage]

    var spec: Spec
    /// Index of the colour stop being edited.
    var stop = 0
    var sizeName = "iphone-17-pro"
    var customWidth = 2000
    var customHeight = 2000
    var format: Format = .png
    var preview: CGImage?
    var status = ""
    /// Sidebar state lives here so the docked and floating sidebars agree.
    var showingColours = false
    var search = ""
    /// Closed sidebar folders, as "presets/wada" or "colours/korean". The first family starts open.
    var closedFolders: Set<String>

    init() {
        spec = presets[0]
        closedFolders = Set(families.dropFirst().flatMap { ["presets/\($0.id)", "colours/\($0.id)"] })
        thumbnails = Dictionary(uniqueKeysWithValues: presets.compactMap { preset in
            Engine.image(preset, width: 96, height: 60).map { (preset.name, $0) }
        })
    }

    /// Export size in pixels.
    var size: (width: Int, height: Int) {
        if let named = sizes.first(where: { $0.name == sizeName }) {
            return (Int(named.width), Int(named.height))
        }
        return (max(customWidth, 1), max(customHeight, 1))
    }

    /// The size's name as shown to people: "iphone-17-pro" becomes "iPhone 17 Pro".
    var sizeTitle: String { Model.title(for: sizeName) }

    static func title(for name: String) -> String {
        let fixes = ["Iphone": "iPhone", "Ipad": "iPad", "Macbook": "MacBook", "Imac": "iMac", "Xdr": "XDR", "Hd": "HD", "4K": "4K", "5K": "5K", "8K": "8K", "Og": "OG", "Se": "SE"]
        return name.split(separator: "-").map { word in
            let w = word.capitalized
            return fixes[w] ?? (w.hasSuffix("e") && w.dropLast().allSatisfy(\.isNumber) ? String(w.dropLast()) + "e" : w)
        }.joined(separator: " ")
    }

    static func icon(for name: String) -> String {
        if name.hasPrefix("iphone") { return "iphone" }
        if name.hasPrefix("ipad") { return "ipad" }
        if name.hasPrefix("watch") { return "applewatch" }
        if name.hasPrefix("macbook") { return "laptopcomputer" }
        if name == "custom" { return "aspectratio" }
        return "display"
    }

    /// Dither and grain only exist as pixels; SVG, CSS and SwiftUI cannot describe them.
    func supports(_ format: Format) -> Bool {
        !format.isCode || format == .json || (spec.style != .dither && spec.grain == 0)
    }

    /// Everything the preview depends on.
    var previewKey: PreviewKey {
        PreviewKey(spec: spec, width: size.width, height: size.height)
    }

    /// Loads a preset but keeps the grain you dialled in.
    func load(_ preset: Spec) {
        var next = preset
        next.grain = spec.grain
        next.grainSize = spec.grainSize
        next.grainMono = spec.grainMono
        spec = next
        stop = 0
    }

    func paint(_ color: String) {
        guard spec.colors.indices.contains(stop) else { return }
        spec.colors[stop] = color
    }

    func addStop() {
        spec.colors.append(spec.colors.last ?? "#FFFFFF")
        stop = spec.colors.count - 1
    }

    func removeStop() {
        guard spec.colors.count > 2, spec.colors.indices.contains(stop) else { return }
        spec.colors.remove(at: stop)
        stop = max(stop - 1, 0)
    }

    /// Replaces the stops with a light-to-dark ramp of the selected colour.
    func makeMono() {
        guard spec.colors.indices.contains(stop), let ramp = try? monoSpec(color: spec.colors[stop]) else { return }
        spec.colors = ramp.colors
        stop = 2
    }

    func shuffle() {
        spec.seed = UInt32.random(in: 1 ... .max)
    }

    func refreshPreview() async {
        let key = previewKey
        // The preview is capped; exports render at full size.
        let scale = min(1, 1400 / Double(max(key.width, key.height)))
        let (w, h) = (max(Int(Double(key.width) * scale), 1), max(Int(Double(key.height) * scale), 1))
        let image = await Task.detached(priority: .userInitiated) { Engine.image(key.spec, width: w, height: h) }.value
        if !Task.isCancelled, let image {
            preview = image
        }
    }

    func export(to url: URL) {
        let (spec, format, size) = (spec, format, size)
        status = "Exporting \(size.width) × \(size.height)…"
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try exportFile(spec: spec, width: UInt32(size.width), height: UInt32(size.height), format: format, path: url.path) }
            }.value
            switch result {
            case .success: status = "Saved \(url.path)"
            case .failure(let error): status = "Not exported: \(error.localizedDescription)"
            }
        }
    }
}

struct PreviewKey: Hashable {
    var spec: Spec
    var width: Int
    var height: Int
}

enum Engine {
    /// Renders with the Rust engine and wraps the RGBA bytes as an image.
    nonisolated static func image(_ spec: Spec, width: Int, height: Int) -> CGImage? {
        guard let data = try? renderRgba(spec: spec, width: UInt32(width), height: UInt32(height)),
              let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

extension Format {
    static let all: [Format] = [.png, .jpg, .tiff, .svg, .css, .swift, .json]

    /// Text rather than pixels.
    var isCode: Bool { [.svg, .css, .swift, .json].contains(self) }

    var fileExtension: String {
        switch self {
        case .png: "png"
        case .jpg: "jpg"
        case .tiff: "tiff"
        case .svg: "svg"
        case .css: "css"
        case .swift: "swift"
        case .json: "json"
        }
    }
}

extension Color {
    /// A palette id or #RRGGBB, resolved by the engine.
    init(gradient value: String) {
        let hex = (try? colorHex(color: value)) ?? "#808080"
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0x808080
        self.init(.sRGB, red: Double(n >> 16 & 0xFF) / 255, green: Double(n >> 8 & 0xFF) / 255, blue: Double(n & 0xFF) / 255)
    }

    /// #RRGGBB in sRGB.
    func hex(in environment: EnvironmentValues) -> String {
        let cg = resolve(in: environment).cgColor
        let c = cg.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components ?? [0.5, 0.5, 0.5]
        let byte = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c[0]), byte(c[1]), byte(c[2]))
    }
}
