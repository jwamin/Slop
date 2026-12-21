import SwiftUI

enum DesignFonts {
    static let all = ["Helvetica-Bold", "Avenir-Black", "Georgia-Bold", "Didot-Bold",
                      "Futura-CondensedExtraBold", "Palatino-Bold", "Courier-Bold", "MarkerFelt-Wide"]
}

/// Controls for the selected layer: content, size, rotation, opacity, order, delete.
struct InspectorView: View {
    @Binding var design: Design
    let area: Area
    @Binding var selection: Layer.ID?

    private var layer: Layer? { design.layer(id: selection, in: area) }

    var body: some View {
        if let layer {
            VStack(alignment: .leading, spacing: 10) {
                if case .text(let spec) = layer.content {
                    textControls(spec)
                }
                slider("Size", value: transform(\.scale), range: 0.05...1.5, systemImage: "arrow.up.left.and.arrow.down.right")
                slider("Rotation", value: transform(\.rotation), range: -180...180, systemImage: "rotate.right")
                slider("Opacity", value: transform(\.opacity), range: 0.05...1, systemImage: "circle.lefthalf.filled")
                actions(for: layer)
            }
        } else {
            Text("Tap a layer to edit it, or add text or an image.")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    private func textControls(_ spec: TextSpec) -> some View {
        HStack {
            TextField("Text", text: textBinding(\.string), axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...3)
            Picker("Font", selection: textBinding(\.fontName)) {
                ForEach(DesignFonts.all, id: \.self) { Text($0.replacingOccurrences(of: "-", with: " ")).tag($0) }
            }
            .labelsHidden()
            ColorPicker("Text colour", selection: Binding(
                get: { Color(spec.color) },
                set: { c in updateText { $0.color = RGBAColor(c) } }), supportsOpacity: false)
                .labelsHidden()
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, systemImage: String) -> some View {
        HStack {
            Image(systemName: systemImage).frame(width: 22).accessibilityHidden(true)
            Slider(value: value, in: range) { Text(title) }
        }
    }

    private func actions(for layer: Layer) -> some View {
        let stack = design.layers(in: area)
        let index = stack.firstIndex { $0.id == layer.id } ?? 0
        return HStack {
            Button("Forward", systemImage: "square.2.layers.3d.top.filled") {
                design.moveLayer(id: layer.id, in: area, to: index + 1)
            }.disabled(index >= stack.count - 1)
            Button("Back", systemImage: "square.2.layers.3d.bottom.filled") {
                design.moveLayer(id: layer.id, in: area, to: index - 1)
            }.disabled(index == 0)
            Button("Duplicate", systemImage: "plus.square.on.square") {
                selection = design.duplicateLayer(id: layer.id, in: area)
            }
            Spacer()
            Button("Delete", systemImage: "trash", role: .destructive) {
                design.removeLayer(id: layer.id, from: area)
                selection = nil
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
    }

    private func transform(_ keyPath: WritableKeyPath<LayerTransform, Double>) -> Binding<Double> {
        Binding(
            get: { layer?.transform[keyPath: keyPath] ?? 0 },
            set: { new in design.mutateLayer(id: selection, in: area) { $0.transform[keyPath: keyPath] = new } }
        )
    }

    private func textBinding<T>(_ keyPath: WritableKeyPath<TextSpec, T>) -> Binding<T> {
        Binding(
            get: {
                if case .text(let spec)? = layer?.content { return spec[keyPath: keyPath] }
                return TextSpec(string: "")[keyPath: keyPath]
            },
            set: { new in updateText { $0[keyPath: keyPath] = new } }
        )
    }

    private func updateText(_ change: (inout TextSpec) -> Void) {
        design.mutateLayer(id: selection, in: area) { layer in
            if case .text(var spec) = layer.content {
                change(&spec)
                layer.content = .text(spec)
            }
        }
    }
}
