import SwiftUI

/// Interactive canvas: tap selects a layer; drag, pinch and rotate edit the selected one.
struct EditableCanvas: View {
    @Binding var design: Design
    let area: Area
    @Binding var selection: Layer.ID?

    @State private var size: CGSize = .init(width: 1, height: 1)
    @State private var dragStart: LayerTransform?
    @State private var scaleStart: Double?
    @State private var rotationStart: Double?

    var body: some View {
        AreaCanvasView(design: design, area: area, selected: selection) { selection = $0 }
            .background(Color(design.shirtColor))
            .overlay(Rectangle().stroke(.secondary.opacity(0.5)))
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .gesture(
                DragGesture()
                    .onChanged { v in
                        guard selection != nil else { return }
                        let start = dragStart ?? currentTransform ?? LayerTransform()
                        dragStart = start
                        design.mutateLayer(id: selection, in: area) {
                            $0.transform.x = (start.x + v.translation.width / size.width).clamped(0...1)
                            $0.transform.y = (start.y + v.translation.height / size.height).clamped(0...1)
                        }
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { v in
                        guard selection != nil else { return }
                        let start = scaleStart ?? currentTransform?.scale ?? 0.5
                        scaleStart = start
                        design.mutateLayer(id: selection, in: area) {
                            $0.transform.scale = (start * v.magnification).clamped(0.05...1.5)
                        }
                    }
                    .onEnded { _ in scaleStart = nil }
            )
            .simultaneousGesture(
                RotateGesture()
                    .onChanged { v in
                        guard selection != nil else { return }
                        let start = rotationStart ?? currentTransform?.rotation ?? 0
                        rotationStart = start
                        design.mutateLayer(id: selection, in: area) {
                            $0.transform.rotation = start + v.rotation.degrees
                        }
                    }
                    .onEnded { _ in rotationStart = nil }
            )
    }

    private var currentTransform: LayerTransform? {
        design.layer(id: selection, in: area)?.transform
    }
}

extension Comparable {
    func clamped(_ range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
