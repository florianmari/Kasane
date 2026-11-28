import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Top right of the stage: which canvas, and Export.
struct OutputButtons: View {
    @Environment(Model.self) private var model
    @State private var sizing = false
    @State private var exporting = false

    var body: some View {
        GlassEffectContainer {
            HStack(spacing: 8) {
                Button { sizing = true } label: {
                    Label {
                        Text(model.sizeTitle)
                        Text("\(model.size.width) × \(model.size.height)").foregroundStyle(.secondary).monospacedDigit()
                    } icon: {
                        Image(systemName: Model.icon(for: model.sizeName))
                    }
                }
                .buttonStyle(.glass)
                .help("Choose the canvas size")
                .popover(isPresented: $sizing, arrowEdge: .top) { SizePanel() }

                Button("Export", systemImage: "square.and.arrow.up") { exporting = true }
                    .buttonStyle(.glass)
                    .fontWeight(.semibold)
                    .keyboardShortcut("e", modifiers: .command)
                    .help("Export this gradient (⌘E)")
                    .popover(isPresented: $exporting, arrowEdge: .top) { ExportPanel { exporting = false } }
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
        }
    }
}

private struct SizePanel: View {
    @Environment(Model.self) private var model

    private static let groups: [(title: String, prefixes: [String])] = [
        ("iPhone", ["iphone"]),
        ("iPad", ["ipad"]),
        ("Mac", ["macbook", "imac", "studio", "pro-display"]),
    ]

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Self.groups, id: \.title) { group in
                        section(group.title, model.sizes.filter { size in group.prefixes.contains { size.name.hasPrefix($0) } })
                    }
                    section("Screens and social", model.sizes.filter { size in
                        !Self.groups.flatMap(\.prefixes).contains { size.name.hasPrefix($0) }
                    })
                }
                .padding(8)
            }
            Divider()
            HStack(spacing: 8) {
                Button {
                    model.sizeName = "custom"
                } label: {
                    Label("Custom", systemImage: model.sizeName == "custom" ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(.plain)
                Spacer()
                TextField("Width", value: $model.customWidth, format: .number.grouping(.never)).frame(width: 68)
                Text("×").foregroundStyle(.secondary)
                TextField("Height", value: $model.customHeight, format: .number.grouping(.never)).frame(width: 68)
            }
            .textFieldStyle(.roundedBorder)
            .onChange(of: [model.customWidth, model.customHeight]) { model.sizeName = "custom" }
            .padding(12)
        }
        .frame(width: 320, height: 440)
    }

    @ViewBuilder private func section(_ title: String, _ sizes: [SizePreset]) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 8)
        ForEach(sizes, id: \.name) { size in
            let selected = model.sizeName == size.name
            Button {
                model.sizeName = size.name
            } label: {
                HStack {
                    Text(Model.title(for: size.name))
                    Spacer()
                    Text("\(size.width) × \(size.height)").foregroundStyle(.secondary).monospacedDigit()
                    Image(systemName: "checkmark").opacity(selected ? 1 : 0)
                }
                .font(.system(size: 13))
                .padding(.horizontal, 8)
                .frame(height: 28)
                .background(.white.opacity(selected ? 0.12 : 0), in: .rect(cornerRadius: 7, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

/// Export in two choices: the format, then where it goes.
private struct ExportPanel: View {
    @Environment(Model.self) private var model
    let close: () -> Void

    private static let formats: [(format: Format, name: String, about: String)] = [
        (.png, "PNG", "Image, full quality"),
        (.jpg, "JPG", "Image, smaller file"),
        (.tiff, "TIFF", "Image, for print"),
        (.svg, "SVG", "Vector, scales freely"),
        (.css, "CSS", "Code for the web"),
        (.swift, "SwiftUI", "Code for Apple apps"),
        (.json, "JSON", "Kasane preset"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Export").font(.headline)
                Text("\(model.sizeTitle) · \(model.size.width) × \(model.size.height)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
                ForEach(Self.formats, id: \.name) { item in
                    let selected = model.format == item.format
                    let allowed = model.supports(item.format)
                    Button {
                        model.format = item.format
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.system(size: 13, weight: .semibold))
                            Text(item.about).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(.white.opacity(selected ? 0.16 : 0.06), in: .rect(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(selected ? 0.5 : 0)))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(!allowed)
                    .opacity(allowed ? 1 : 0.4)
                }
            }

            if !model.supports(.svg) {
                Text("Dither and grain cannot be written as SVG or code, so those formats are off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if model.format.isCode {
                    Button("Copy", systemImage: "doc.on.doc") {
                        copy()
                        close()
                    }
                    .buttonStyle(.glass)
                }
                Spacer()
                Button("Save…", systemImage: "arrow.down.circle") { save() }
                    .buttonStyle(.glass)
                    .fontWeight(.semibold)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .disabled(!model.supports(model.format))
        }
        .padding(16)
        .frame(width: 340)
    }

    private func copy() {
        #if os(macOS)
        do {
            let code = try exportCode(spec: model.spec, width: UInt32(model.size.width), height: UInt32(model.size.height), format: model.format)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            model.status = "Copied as \(model.format.fileExtension.uppercased())"
        } catch {
            model.status = "Not copied: \(error.localizedDescription)"
        }
        #endif
    }

    private func save() {
        #if os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(model.spec.name)-\(model.size.width)x\(model.size.height).\(model.format.fileExtension)"
        panel.canCreateDirectories = true
        close()
        if panel.runModal() == .OK, let url = panel.url {
            model.export(to: url)
        }
        #endif
    }
}
