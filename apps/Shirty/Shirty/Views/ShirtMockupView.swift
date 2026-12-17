import SwiftUI

/// Shirt silhouette in the design's colour with the print areas composited on top.
/// Sleeve prints are turned to follow the sleeve, foreshortened to suggest they wrap
/// round the arm, and everything is clipped to the garment outline. Side views show
/// the sleeve face-on plus a strip of the front/back print wrapping round the body.
struct ShirtMockupView: View {
    let design: Design
    var side: ShirtSide = .front

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack(alignment: .topLeading) {
                outline.fill(Color(design.shirtColor))
                ZStack(alignment: .topLeading) {
                    if side == .left || side == .right {
                        sideContent(size)
                    } else {
                        frontBackContent(size)
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .mask(outline)
                ShirtSeamsShape(style: design.style, side: side)
                    .stroke(.secondary.opacity(0.5), lineWidth: 1)
                outline.stroke(.secondary.opacity(0.5), lineWidth: 1)
            }
        }
        .aspectRatio(1 / ShirtTemplate.aspectHeightOverWidth(for: design.style), contentMode: .fit)
    }

    private var outline: ShirtShape { ShirtShape(style: design.style, side: side) }

    // MARK: Front / back

    @ViewBuilder private func frontBackContent(_ size: CGSize) -> some View {
        if let area = side.bodyArea {
            let f = ShirtTemplate.frame(for: area, in: size, style: design.style)
            AreaCanvasView(design: design, area: area)
                .frame(width: f.width, height: f.height)
                .position(x: f.midX, y: f.midY)
        }
        ForEach([Area.leftSleeve, .rightSleeve]) { area in
            if ShirtTemplate.isAvailable(area, style: design.style),
               let slot = ShirtTemplate.slot(for: area, side: side) {
                let f = ShirtTemplate.sleeveFrame(for: area, slot: slot, in: size, style: design.style)
                AreaCanvasView(design: design, area: area)
                    .frame(width: f.width, height: f.height)
                    .scaleEffect(x: ShirtTemplate.sleeveForeshortening, y: 1)
                    .rotationEffect(.degrees(ShirtTemplate.sleeveRotation(slot: slot, style: design.style)))
                    .position(x: f.midX, y: f.midY)
            }
        }
    }

    // MARK: Side

    @ViewBuilder private func sideContent(_ size: CGSize) -> some View {
        let sleeveArea: Area = side == .left ? .leftSleeve : .rightSleeve
        let sf = ShirtTemplate.sideSleeveFrame(for: sleeveArea, in: size, style: design.style)
        let showsSleeve = ShirtTemplate.isAvailable(sleeveArea, style: design.style)
        let stripWidth = ShirtTemplate.sideStripWidth(in: size, style: design.style)

        // Front faces viewer-left when looking at the wearer's left side, and viewer-right otherwise.
        let frontOnViewerLeft = side == .left
        strip(area: .front, size: size, width: stripWidth,
              onViewerLeft: frontOnViewerLeft,
              showLeadingEdge: !frontOnViewerLeft)
        strip(area: .back, size: size, width: stripWidth,
              onViewerLeft: !frontOnViewerLeft,
              showLeadingEdge: frontOnViewerLeft)

        if showsSleeve {
            AreaCanvasView(design: design, area: sleeveArea)
                .frame(width: sf.width, height: sf.height)
                .position(x: sf.midX, y: sf.midY)
        }
    }

    /// The part of a body print nearest the side seam, squeezed onto the torso edge.
    private func strip(area: Area, size: CGSize, width: CGFloat, onViewerLeft: Bool, showLeadingEdge: Bool) -> some View {
        let f = ShirtTemplate.frame(for: area, in: size, style: design.style)
        let squeeze = width / (ShirtTemplate.sideStripFraction(style: design.style) * f.width)
        let x = ShirtTemplate.sideStripX(onViewerLeft: onViewerLeft, in: size, style: design.style)
        return AreaCanvasView(design: design, area: area)
            .frame(width: f.width, height: f.height)
            .scaleEffect(x: squeeze, y: 1, anchor: showLeadingEdge ? .leading : .trailing)
            .frame(width: width, height: f.height, alignment: showLeadingEdge ? .leading : .trailing)
            .clipped()
            .position(x: x + width / 2, y: f.midY)
    }
}

#Preview {
    ShirtMockupView(design: Design(shirtColor: RGBAColor(red: 0.2, green: 0.4, blue: 0.7)))
        .padding()
}
