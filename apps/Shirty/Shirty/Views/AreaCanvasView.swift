import SwiftUI

/// Renders one print area's layer stack, scaled to whatever size it is given.
/// The editor, thumbnails and export all use this view. Pass `onSelect` to make
/// layers tappable (editor only); leave it nil for display and export.
struct AreaCanvasView: View {
    let design: Design
    let area: Area
    var selected: Layer.ID?
    var onSelect: ((Layer.ID?) -> Void)?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let onSelect {
                    Color.clear.contentShape(Rectangle()).onTapGesture { onSelect(nil) }
                }
                ForEach(design.layers(in: area)) { layer in
                    LayerView(layer: layer, canvas: geo.size, isSelected: layer.id == selected)
                        .onTapGesture { onSelect?(layer.id) }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .aspectRatio(ShirtTemplate.aspect(for: area, style: design.style), contentMode: .fit)
    }
}

private struct LayerView: View {
    let layer: Layer
    let canvas: CGSize
    let isSelected: Bool
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let t = layer.transform
        content
            .opacity(t.opacity)
            .overlay {
                if isSelected {
                    Rectangle().strokeBorder(.blue, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                }
            }
            .rotationEffect(.degrees(t.rotation))
            .position(x: t.x * canvas.width, y: t.y * canvas.height)
    }

    @ViewBuilder private var content: some View {
        let width = canvas.width * layer.transform.scale
        switch layer.content {
        case .text(let spec):
            Text(spec.string)
                .font(.custom(spec.fontName, fixedSize: canvas.width * layer.transform.scale * 0.3))
                .foregroundStyle(Color(spec.color))
                .multilineTextAlignment(.center)
                .fixedSize()
        case .image(let id):
            if let image = AssetStore.shared.image(for: id) {
                Image(platform: image).resizable().scaledToFit().frame(width: width)
            } else {
                missing(width)
            }
        case .svg(let id):
            if let image = AssetStore.shared.svgImage(for: id, pixelWidth: width * displayScale) {
                Image(platform: image).resizable().scaledToFit().frame(width: width)
            } else {
                missing(width)
            }
        }
    }

    private func missing(_ width: CGFloat) -> some View {
        Rectangle().fill(.gray.opacity(0.3)).frame(width: width, height: width)
            .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
    }
}
