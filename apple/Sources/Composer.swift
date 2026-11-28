import SwiftUI

/// The slim bar under the artwork: colours, style, and two popovers for the fine controls.
struct Composer: View {
    @Environment(Model.self) private var model
    /// Index of the stop whose editor is open.
    @State private var editing: Int?
    @State private var adjusting = false
    @State private var graining = false

    var body: some View {
        @Bindable var model = model
        // Two bars: what the gradient is made of, then how it is drawn.
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                stops
                    .buttonStyle(.glass)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .glassEffect(.regular, in: .capsule)

                HStack(spacing: 12) {
                    GlassSegments(options: [(Style.linear, "Linear"), (.radial, "Radial"), (.air, "Air"), (.dither, "Dither")], selection: $model.spec.style, onGlass: true)
                    Divider().frame(height: 22)
                    Button("Adjust", systemImage: "slider.horizontal.3") { adjusting = true }
                        .popover(isPresented: $adjusting, arrowEdge: .top) { StyleKnobs() }
                    Button("Grain", systemImage: "circle.dotted") { graining = true }
                        .popover(isPresented: $graining, arrowEdge: .top) { GrainKnobs() }
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .capsule)
            }
        }
    }

    private var stops: some View {
        HStack(spacing: 10) {
            ForEach(Array(zip(model.stopIDs, model.spec.colors).enumerated()), id: \.element.0) { index, pair in
                let value = pair.1
                let selected = index == model.stop
                Button {
                    withAnimation(.bouncy(duration: 0.25)) { model.stop = index }
                    editing = index
                } label: {
                    Circle()
                        .fill(Color(gradient: value))
                        .frame(width: 30, height: 30)
                        .overlay(Circle().strokeBorder(.white.opacity(selected ? 0.95 : 0.25), lineWidth: selected ? 2 : 1))
                        .scaleEffect(selected ? 1.15 : 1)
                        .shadow(color: Color(gradient: value).opacity(selected ? 0.6 : 0), radius: 8)
                }
                .buttonStyle(.plain)
                .help("Click to edit, right-click for more")
                .transition(.scale(scale: 0.2).combined(with: .opacity))
                .contextMenu {
                    Button("Make Shades of This Colour", systemImage: "circle.lefthalf.filled") {
                        model.stop = index
                        model.makeMono()
                    }
                    Button("Remove", systemImage: "trash", role: .destructive) {
                        model.stop = index
                        model.removeStop()
                    }
                    .disabled(model.spec.colors.count <= 2)
                }
                .popover(isPresented: Binding(get: { editing == index }, set: { if !$0 { editing = nil } }), arrowEdge: .top) {
                    StopEditor { editing = nil }
                }
            }
            Button("Add a colour", systemImage: "plus") { model.addStop() }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.circle)
                .help("Add a colour")
        }
    }
}

/// Edits the selected colour stop.
private struct StopEditor: View {
    @Environment(Model.self) private var model
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ColourPicker()
            Text("Traditional colours are in the sidebar under Colours.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            Button("Make shades of this colour", systemImage: "circle.lefthalf.filled") {
                model.makeMono()
                close()
            }
            Text("Replaces every colour in the gradient with five tones of this one, from light to dark.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Remove this colour", systemImage: "trash", role: .destructive) {
                model.removeStop()
                close()
            }
            .disabled(model.spec.colors.count <= 2)
        }
        .padding(16)
        .frame(width: 300)
    }
}

/// The controls that belong to the current style.
private struct StyleKnobs: View {
    @Environment(Model.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 14) {
            switch model.spec.style {
            case .linear:
                Dial("Angle", value: $model.spec.angle, in: 0...360) { "\(Int($0))°" }
            case .radial:
                Dial("Centre, left to right", value: $model.spec.centerX, in: 0...1, format: percent)
                Dial("Centre, top to bottom", value: $model.spec.centerY, in: 0...1, format: percent)
            case .air:
                Dial("Softness", value: $model.spec.softness, in: 0.08...0.7, format: percent)
                Button("Shuffle the layout", systemImage: "dice") { model.shuffle() }
            case .dither:
                Dial("Angle", value: $model.spec.angle, in: 0...360) { "\(Int($0))°" }
                Dial("Dots across", value: $model.spec.cells, in: 16...400) { "\(Int($0))" }
                Picker("Pattern", selection: $model.spec.pattern) {
                    Text("Bayer 2×2").tag(Pattern.bayer2)
                    Text("Bayer 4×4").tag(Pattern.bayer4)
                    Text("Bayer 8×8").tag(Pattern.bayer8)
                    Text("Dot").tag(Pattern.dot)
                    Text("Lines").tag(Pattern.lines)
                    Text("Noise").tag(Pattern.noise)
                }
                Text("Dither uses the first and last colour only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(width: 260)
        .tint(Metrics.accent)
    }
}

private struct GrainKnobs: View {
    @Environment(Model.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 14) {
            Dial("Amount", value: $model.spec.grain, in: 0...1, format: percent)
            Dial("Grain size", value: $model.spec.grainSize, in: 1...8) { String(format: "%.1f", $0) }
            Toggle("Coloured grain", isOn: Binding(get: { !model.spec.grainMono }, set: { model.spec.grainMono = !$0 }))
            Text("Grain stays when you switch presets.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 260)
        .tint(Metrics.accent)
    }
}

private let percent: (Float) -> String = { "\(Int(($0 * 100).rounded()))%" }

/// A slider with its name and current value above it.
private struct Dial: View {
    let name: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let format: (Float) -> String

    init(_ name: String, value: Binding<Float>, in range: ClosedRange<Float>, format: @escaping (Float) -> String) {
        self.name = name
        self._value = value
        self.range = range
        self.format = format
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).foregroundStyle(.secondary)
                Spacer()
                Text(format(value)).monospacedDigit()
            }
            .font(.system(size: 11))
            Slider(value: $value, in: range)
                .controlSize(.small)
                .accessibilityLabel(name)
        }
    }
}
