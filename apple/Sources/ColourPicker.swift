import SwiftUI

/// Three ways to choose the selected stop's colour.
enum PickerMode: String, CaseIterable {
    /// Hue, chroma and lightness as the eye judges them; the disc shows what sRGB can display.
    case oklch = "OKLCH"
    /// Saturation and brightness in a square, hue on a strip.
    case square = "Square"
    /// Hue round a wheel, saturation outwards, brightness on a strip.
    case wheel = "Wheel"
}

struct ColourPicker: View {
    @Environment(Model.self) private var model
    @AppStorage("pickerMode") private var mode = PickerMode.oklch
    // The picker keeps its own coordinates: read back from the hex, hue would be lost at grey and black.
    @State private var lightness = 0.7
    @State private var chroma = 0.1
    @State private var hue = 0.0
    @State private var hsb = HSB(h: 0, s: 0, b: 1)
    @State private var hexText = ""
    /// The last value this picker wrote, to tell its own changes from outside ones.
    @State private var written = ""
    @State private var disc: CGImage?

    private var current: String {
        let value = model.spec.colors.indices.contains(model.stop) ? model.spec.colors[model.stop] : "#808080"
        return (try? colorHex(color: value)) ?? "#808080"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Colour \(model.stop + 1)").font(.headline)
                Spacer()
                TextField("Hex", text: $hexText)
                    .font(.system(size: 13).monospaced())
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.plain)
                    .frame(width: 88, height: 28)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 8, style: .continuous))
                    .onSubmit {
                        // Only a full #RRGGBB counts; anything else snaps back.
                        if hexText.hasPrefix("#"), let hex = try? colorHex(color: hexText) { model.paint(hex) }
                        hexText = current
                    }
            }
            GlassSegments(options: PickerMode.allCases.map { ($0, $0.rawValue) }, selection: $mode, fills: true, onGlass: true)

            switch mode {
            case .oklch: oklch
            case .square: square
            case .wheel: wheel
            }
        }
        .onChange(of: current, initial: true) { load() }
        .onChange(of: mode) { load(force: true) }
    }

    /// Takes the stop's colour into the picker's coordinates, unless the picker itself just wrote it.
    private func load(force: Bool = false) {
        hexText = current
        guard force || current != written else { return }
        if let lch = try? colorOklch(color: current) {
            (lightness, chroma, hue) = (Double(lch.lightness), Double(lch.chroma), Double(lch.hue))
        }
        hsb = HSB(hex: current)
    }

    private func write(_ hex: String) {
        written = hex
        model.paint(hex)
    }

    private func writeOklch() { write(oklchHex(lightness: Float(lightness), chroma: Float(chroma), hue: Float(hue))) }
    private func writeHSB() { write(hsb.hex) }

    private func lch(_ l: Double, _ c: Double, _ h: Double) -> Color {
        Color(gradient: oklchHex(lightness: Float(l), chroma: Float(c), hue: Float(h)))
    }

    // MARK: OKLCH

    private var oklch: some View {
        let rim = Double(oklchDiscChroma())
        let radians = hue * .pi / 180
        let reach = min(chroma / rim, 1) / 2
        return VStack(spacing: 12) {
            Pad(knob: CGPoint(x: 0.5 + reach * cos(radians), y: 0.5 - reach * sin(radians)), knobColor: Color(gradient: current)) { point in
                let (u, v) = (point.x * 2 - 1, 1 - point.y * 2)
                chroma = min(hypot(u, v), 1) * rim
                hue = (atan2(v, u) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
                writeOklch()
            } background: {
                ZStack {
                    Circle().fill(.black.opacity(0.28))
                    if let disc {
                        Image(decorative: disc, scale: 2).resizable().interpolation(.high)
                    }
                }
            }
            .frame(width: 220, height: 220)
            // The disc is one lightness; redraw it when that changes.
            .task(id: Int(lightness * 100)) {
                let l = Float(lightness)
                disc = await Task.detached { Engine.image(rgba: oklchDisc(lightness: l, size: 440), width: 440, height: 440, alpha: true) }.value
            }

            Strip("Hue", "\(Int(hue.rounded()))°", value: $hue, in: 0...360,
                  colors: (0...12).map { lch(lightness, max(chroma, 0.08), Double($0) * 30) }, knob: Color(gradient: current), changed: writeOklch)
            Strip("Chroma", String(format: "%.3f", chroma), value: $chroma, in: 0...0.37,
                  colors: (0...8).map { lch(lightness, Double($0) / 8 * 0.37, hue) }, knob: Color(gradient: current), changed: writeOklch)
            Strip("Lightness", String(format: "%.3f", lightness), value: $lightness, in: 0...1,
                  colors: (0...10).map { lch(Double($0) / 10, chroma, hue) }, knob: Color(gradient: current), changed: writeOklch)
        }
    }

    // MARK: Square and hue strip

    private var square: some View {
        VStack(spacing: 12) {
            Pad(knob: CGPoint(x: hsb.s, y: 1 - hsb.b), knobColor: Color(gradient: current)) { point in
                hsb.s = point.x
                hsb.b = 1 - point.y
                writeHSB()
            } background: {
                ZStack {
                    Color(hue: hsb.h, saturation: 1, brightness: 1)
                    LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                    LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                }
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
            }
            .frame(height: 190)

            Strip("Hue", "\(Int((hsb.h * 360).rounded()))°", value: $hsb.h, in: 0...1, colors: Self.rainbow, knob: Color(hue: hsb.h, saturation: 1, brightness: 1), changed: writeHSB)
        }
    }

    // MARK: Hue wheel

    private var wheel: some View {
        let angle = hsb.h * 2 * .pi
        return VStack(spacing: 12) {
            Pad(knob: CGPoint(x: 0.5 + hsb.s / 2 * cos(angle), y: 0.5 + hsb.s / 2 * sin(angle)), knobColor: Color(gradient: current)) { point in
                let (dx, dy) = (point.x - 0.5, point.y - 0.5)
                hsb.s = min(hypot(dx, dy) * 2, 1)
                hsb.h = (atan2(dy, dx) / (2 * .pi) + 1).truncatingRemainder(dividingBy: 1)
                writeHSB()
            } background: {
                ZStack {
                    AngularGradient(colors: Self.rainbow, center: .center)
                    EllipticalGradient(colors: [.white, .white.opacity(0)], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    Color.black.opacity(1 - hsb.b)
                }
                .clipShape(.circle)
            }
            .frame(width: 220, height: 220)

            Strip("Brightness", "\(Int((hsb.b * 100).rounded()))%", value: $hsb.b, in: 0...1,
                  colors: [.black, Color(hue: hsb.h, saturation: hsb.s, brightness: 1)], knob: Color(gradient: current), changed: writeHSB)
        }
    }

    private static let rainbow = (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }
}

/// Hue, saturation and brightness, each 0...1.
private struct HSB {
    var h, s, b: Double

    init(h: Double, s: Double, b: Double) { (self.h, self.s, self.b) = (h, s, b) }

    init(hex: String) {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0x808080
        let (r, g, bl) = (Double(n >> 16 & 0xFF) / 255, Double(n >> 8 & 0xFF) / 255, Double(n & 0xFF) / 255)
        let (hi, lo) = (max(r, g, bl), min(r, g, bl))
        let d = hi - lo
        var hue = 0.0
        if d > 0 {
            if hi == r { hue = ((g - bl) / d).truncatingRemainder(dividingBy: 6) } else if hi == g { hue = (bl - r) / d + 2 } else { hue = (r - g) / d + 4 }
            hue = (hue / 6 + 1).truncatingRemainder(dividingBy: 1)
        }
        self.init(h: hue, s: hi == 0 ? 0 : d / hi, b: hi)
    }

    var hex: String {
        let i = (h * 6).rounded(.down)
        let f = h * 6 - i
        let (p, q, t) = (b * (1 - s), b * (1 - f * s), b * (1 - (1 - f) * s))
        let (r, g, bl): (Double, Double, Double) = switch Int(i) % 6 {
        case 0: (b, t, p)
        case 1: (q, b, p)
        case 2: (p, b, t)
        case 3: (p, q, b)
        case 4: (t, p, b)
        default: (b, p, q)
        }
        let byte = { (v: Double) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(bl))
    }
}

private struct Knob: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
            .frame(width: 20, height: 20)
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
    }
}

/// A two-dimensional field with a knob; reports drags as a point in 0...1 on both axes.
private struct Pad<Background: View>: View {
    let knob: CGPoint
    let knobColor: Color
    let moved: (CGPoint) -> Void
    @ViewBuilder let background: Background

    var body: some View {
        GeometryReader { geo in
            ZStack {
                background
                Knob(color: knobColor).position(x: knob.x * geo.size.width, y: knob.y * geo.size.height)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                moved(CGPoint(x: min(max(drag.location.x / geo.size.width, 0), 1), y: min(max(drag.location.y / geo.size.height, 0), 1)))
            })
        }
    }
}

/// A slider whose track shows the colours it runs through.
private struct Strip: View {
    let name: String
    let shown: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let colors: [Color]
    let knob: Color
    let changed: () -> Void

    init(_ name: String, _ shown: String, value: Binding<Double>, in range: ClosedRange<Double>, colors: [Color], knob: Color, changed: @escaping () -> Void) {
        (self.name, self.shown, self._value, self.range, self.colors, self.knob, self.changed) = (name, shown, value, range, colors, knob, changed)
    }

    var body: some View {
        VStack(spacing: 5) {
            HStack {
                Text(name).foregroundStyle(.secondary)
                Spacer()
                Text(shown).monospacedDigit()
            }
            .font(.system(size: 12))
            GeometryReader { geo in
                let span = range.upperBound - range.lowerBound
                let travel = geo.size.width - 20
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)).frame(height: 14)
                    Knob(color: knob).offset(x: (value - range.lowerBound) / span * travel)
                }
                .frame(height: 20)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    value = range.lowerBound + min(max((drag.location.x - 10) / travel, 0), 1) * span
                    changed()
                })
            }
            .frame(height: 20)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue(shown)
            .accessibilityAdjustableAction { direction in
                let step = (range.upperBound - range.lowerBound) / 20
                value = min(max(value + (direction == .increment ? step : -step), range.lowerBound), range.upperBound)
                changed()
            }
        }
    }
}
