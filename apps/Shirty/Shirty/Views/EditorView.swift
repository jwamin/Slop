import SwiftUI
import CoreData

/// Single-screen editor: choose an area, set the shirt colour, edit the canvas.
struct EditorView: View {
    @Environment(\.managedObjectContext) private var context
    @ObservedObject var record: DesignRecord
    @State private var design: Design
    @State private var area: Area = .front

    init(record: DesignRecord) {
        self.record = record
        _design = State(initialValue: record.design)
    }

    var body: some View {
        VStack(spacing: 16) {
            Picker("Area", selection: $area) {
                ForEach(Area.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            canvas
                .frame(maxWidth: 520, maxHeight: .infinity)

            colorBar
        }
        .padding()
        .navigationTitle($design.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: design) { _, new in
            record.design = new
            try? context.save()
        }
    }

    @ViewBuilder private var canvas: some View {
        switch area {
        case .front, .back:
            ShirtMockupView(design: design, side: area == .front ? .front : .back, highlight: area)
        case .leftSleeve, .rightSleeve:
            // Sleeves are small on the mockup, so edit them at full size.
            AreaCanvasView(design: design, area: area)
                .background(Color(design.shirtColor))
                .overlay(Rectangle().stroke(.secondary.opacity(0.5)))
                .padding(.horizontal, 40)
        }
    }

    private var colorBar: some View {
        HStack {
            ForEach(Self.presets, id: \.self) { c in
                Button { design.shirtColor = c } label: {
                    Circle().fill(Color(c))
                        .overlay(Circle().stroke(design.shirtColor == c ? Color.accentColor : .secondary.opacity(0.4),
                                                 lineWidth: design.shirtColor == c ? 3 : 1))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shirt colour")
            }
            ColorPicker("Custom colour", selection: shirtColorBinding, supportsOpacity: false)
                .labelsHidden()
        }
    }

    private var shirtColorBinding: Binding<Color> {
        Binding(
            get: { Color(design.shirtColor) },
            set: { design.shirtColor = RGBAColor($0) }
        )
    }

    static let presets: [RGBAColor] = [
        .white, .black,
        RGBAColor(red: 0.55, green: 0.55, blue: 0.57),   // grey
        RGBAColor(red: 0.10, green: 0.18, blue: 0.40),   // navy
        RGBAColor(red: 0.75, green: 0.12, blue: 0.15),   // red
        RGBAColor(red: 0.13, green: 0.50, blue: 0.30),   // green
        RGBAColor(red: 0.95, green: 0.80, blue: 0.20),   // yellow
        RGBAColor(red: 0.93, green: 0.78, blue: 0.80),   // pink
    ]
}

extension RGBAColor {
    init(_ color: Color) {
        let r = color.resolve(in: EnvironmentValues())
        self.init(red: Double(r.red), green: Double(r.green), blue: Double(r.blue), alpha: Double(r.opacity))
    }
}
