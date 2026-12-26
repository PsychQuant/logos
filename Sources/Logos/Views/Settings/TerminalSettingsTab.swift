import SwiftUI

struct TerminalSettingsTab: View {
    @Environment(TerminalConfig.self) private var config

    var body: some View {
        @Bindable var config = config

        Form {
            Section("Font") {
                TextField("Font name", text: $config.fontName)
                    .help("Any installed monospaced font (e.g. Menlo, JetBrains Mono, SF Mono)")
                HStack {
                    Text("Size")
                    Slider(value: $config.fontSize, in: 9...24, step: 1)
                    Text("\(Int(config.fontSize))pt")
                        .monospacedDigit()
                        .frame(width: 36)
                }
                NumberRow(
                    "Weight", value: $config.fontWeight, in: TerminalAppearance.fontWeights, step: 100)
                NumberRow(
                    "Line height", value: $config.lineHeight, in: TerminalAppearance.lineHeights,
                    step: 0.05)
            }

            Section("Cursor") {
                Picker("Shape", selection: $config.cursorShape) {
                    ForEach(TerminalCursorShape.allCases) { Text($0.displayName).tag($0) }
                }
                Toggle("Blinks", isOn: $config.cursorBlinks)
                NumberRow(
                    "Opacity", value: $config.cursorOpacity, in: TerminalAppearance.opacities,
                    step: 0.1)
            }

            Section {
                PaletteRow(label: "Dark palette", palette: $config.darkPalette)
                Toggle("Use another palette in light appearance", isOn: $config.usesSeparateLightPalette)
                if config.usesSeparateLightPalette {
                    PaletteRow(label: "Light palette", palette: $config.lightPalette)
                }
                ColorRow(label: "Background", hex: $config.backgroundColorHex)
                ColorRow(label: "Foreground", hex: $config.foregroundColorHex)
            } header: {
                Text("Colors")
            } footer: {
                Text("Background and foreground apply where no palette is set.")
            }

            Section("Layout and keyboard") {
                NumberRow(
                    "Horizontal padding", value: $config.paddingX, in: TerminalAppearance.paddings,
                    step: 1)
                NumberRow(
                    "Vertical padding", value: $config.paddingY, in: TerminalAppearance.paddings,
                    step: 1)
                NumberRow(
                    "Scrollback lines",
                    value: Binding(
                        get: { Double(config.scrollbackLines) },
                        set: { config.scrollbackLines = Int($0) }),
                    in: Double(TerminalAppearance.scrollbackLineCounts.lowerBound)
                        ... Double(TerminalAppearance.scrollbackLineCounts.upperBound),
                    step: 500)
                Picker("Option key", selection: $config.optionKey) {
                    ForEach(OptionKeyBehavior.allCases) { Text($0.displayName).tag($0) }
                }
                .help("Automatic is Meta on US keyboard layouts and special characters on all others.")
            }
        }
        .formStyle(.grouped)
        .dialogFrame(.settings)
    }
}

/// A number that can be typed or stepped and stays inside its range.
private struct NumberRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    init(_ label: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double) {
        self.label = label
        self._value = value
        self.range = range
        self.step = step
    }

    private var clamped: Binding<Double> {
        Binding(
            get: { value },
            set: { value = min(max($0, range.lowerBound), range.upperBound) })
    }

    var body: some View {
        LabeledContent(label) {
            HStack {
                TextField(label, value: clamped, format: .number.precision(.fractionLength(0...2)))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 80)
                Stepper(label, value: clamped, in: range, step: step)
                    .labelsHidden()
            }
        }
    }
}

/// The name of an imported palette, with a way back to the colors of Logos.
private struct PaletteRow: View {
    let label: String
    @Binding var palette: TerminalPalette?

    var body: some View {
        LabeledContent(label) {
            HStack {
                Text(palette?.name ?? "None")
                if palette != nil {
                    Button("Remove") { palette = nil }
                }
            }
        }
    }
}

private struct ColorRow: View {
    let label: String
    @Binding var hex: String

    var body: some View {
        HStack {
            Text(label).frame(width: 90, alignment: .leading)
            TextField("Hex (#rrggbb)", text: $hex)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
            swatch
        }
    }

    private var swatch: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(parseHex(hex) ?? Color.gray)
            .frame(width: 24, height: 24)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.secondary.opacity(0.4), lineWidth: 1)
            )
    }

    private func parseHex(_ hex: String) -> Color? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        return Color(.sRGB,
                     red: Double((v >> 16) & 0xff) / 255,
                     green: Double((v >> 8) & 0xff) / 255,
                     blue: Double(v & 0xff) / 255)
    }
}
