import SwiftUI

/// Renders one print area's layer stack, scaled to whatever size it is given.
/// The editor, thumbnails and export all use this view.
struct AreaCanvasView: View {
    let design: Design
    let area: Area

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(design.layers(in: area)) { layer in
                    LayerView(layer: layer, canvas: geo.size)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .aspectRatio(ShirtTemplate.aspect(for: area), contentMode: .fit)
    }
}

private struct LayerView: View {
    let layer: Layer
    let canvas: CGSize

    var body: some View {
        let t = layer.transform
        content
            .rotationEffect(.degrees(t.rotation))
            .opacity(t.opacity)
            .position(x: t.x * canvas.width, y: t.y * canvas.height)
    }

    @ViewBuilder private var content: some View {
        switch layer.content {
        case .text(let spec):
            Text(spec.string)
                .font(.custom(spec.fontName, fixedSize: canvas.width * layer.transform.scale * 0.3))
                .foregroundStyle(Color(spec.color))
                .fixedSize()
        case .image, .svg:
            // Image and SVG rendering arrives in milestones 3 and 4.
            Rectangle().fill(.gray.opacity(0.3))
                .frame(width: canvas.width * layer.transform.scale,
                       height: canvas.width * layer.transform.scale)
        }
    }
}
