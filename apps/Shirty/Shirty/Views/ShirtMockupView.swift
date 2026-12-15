import SwiftUI

enum ShirtSide: String, CaseIterable, Identifiable {
    case front, back
    var id: String { rawValue }
    var bodyArea: Area { self == .front ? .front : .back }
}

/// Shirt silhouette in the design's colour with the visible print areas composited on top.
struct ShirtMockupView: View {
    let design: Design
    var side: ShirtSide = .front
    /// Highlights this area's frame (editor only).
    var highlight: Area?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ShirtShape(style: design.style).fill(Color(design.shirtColor))
                ShirtShape(style: design.style).stroke(.secondary.opacity(0.5), lineWidth: 1)
                ForEach([side.bodyArea, .leftSleeve, .rightSleeve]) { area in
                    let f = ShirtTemplate.frame(for: area, in: geo.size, style: design.style)
                    AreaCanvasView(design: design, area: area)
                        .frame(width: f.width, height: f.height)
                        .overlay {
                            if highlight == area {
                                Rectangle().strokeBorder(.blue.opacity(0.7),
                                                         style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                            }
                        }
                        .offset(x: f.minX, y: f.minY)
                }
            }
        }
        .aspectRatio(1 / ShirtTemplate.aspectHeightOverWidth(for: design.style), contentMode: .fit)
    }
}

#Preview {
    ShirtMockupView(design: Design(shirtColor: RGBAColor(red: 0.2, green: 0.4, blue: 0.7)), highlight: .front)
        .padding()
}
