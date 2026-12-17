import SwiftUI
import CoreData
import PhotosUI
import UniformTypeIdentifiers

/// Single-screen editor: choose an area, set the shirt colour, edit the canvas.
struct EditorView: View {
    @Environment(\.managedObjectContext) private var context
    @ObservedObject var record: DesignRecord
    @State private var design: Design
    @State private var selectedArea: Area = .front
    @State private var selection: Layer.ID?
    @State private var showPreview = false
    @State private var previewSide: ShirtSide = .front
    @State private var photoItem: PhotosPickerItem?
    @State private var importingFile = false
    @State private var exporting = false
    @State private var history = DesignHistory()
    @State private var restoring = false
    @State private var confirmingReset = false

    /// The area in use: `selectedArea`, unless the current style lacks it (covers the frame
    /// before `onChange(of: design.style)` writes the fallback back).
    private var area: Area {
        StylePickerModel.fallbackArea(current: selectedArea, style: design.style)
    }

    private var areaBinding: Binding<Area> {
        Binding(get: { area }, set: { selectedArea = $0 })
    }

    init(record: DesignRecord) {
        self.record = record
        _design = State(initialValue: record.design)
    }

    var body: some View {
        Group {
            if record.isDesignUndecodable {
                unreadableNotice
            } else {
                editor
            }
        }
        // If a remote change makes the record readable while the notice is showing, reload the
        // editor state from it; otherwise the stale placeholder would overwrite the real design.
        // `restoring` keeps that reload out of the undo history.
        .onChange(of: record.isDesignUndecodable) { _, bad in
            guard !bad else { return }
            let loaded = record.design
            history = DesignHistory()   // earlier local states must not be undoable over the reload
            if loaded != design {
                restoring = true
                design = loaded
            }
        }
    }

    /// Shown instead of the editor so an unreadable design is never overwritten by autosave.
    private var unreadableNotice: some View {
        ContentUnavailableView {
            Label("Design Unreadable", systemImage: "exclamationmark.triangle")
        } description: {
            Text("This design could not be read; it was saved by a newer version of Shirty or is damaged. It has not been changed.")
        } actions: {
            Button("Discard and Start Fresh", role: .destructive) { confirmingReset = true }
        }
        .confirmationDialog("Discard the unreadable design?", isPresented: $confirmingReset) {
            Button("Discard and Start Fresh", role: .destructive) {
                record.resetDesign(to: Design(name: record.name ?? "Untitled"))
                design = record.design
                history = DesignHistory()
                try? context.save()
            }
        } message: {
            Text("The stored data will be replaced and cannot be recovered.")
        }
    }

    private var editor: some View {
        VStack(spacing: 12) {
            if showPreview {
                Picker("View", selection: $previewSide) {
                    ForEach(ShirtSide.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } else {
                Picker("Area", selection: areaBinding) {
                    ForEach(StylePickerModel.availableAreas(for: design.style)) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if let notice = StylePickerModel.hiddenAreaNotice(design: design) {
                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            canvas
                .frame(maxWidth: 520, maxHeight: .infinity)

            toolStrip

            ScrollView {
                InspectorView(design: $design, area: area, selection: $selection)
                    .padding(.horizontal, 2)
            }
            .frame(maxHeight: 150)

            colorBar
        }
        .padding()
        .navigationTitle($design.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onChange(of: design) { old, new in
            if restoring { restoring = false } else { history.record(previous: old) }
            if record.save(design: new) { try? context.save() }
        }
        .toolbar {
            ToolbarItemGroup {
                Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                    .disabled(!history.canUndo)
                    .keyboardShortcut("z", modifiers: .command)
                Button("Redo", systemImage: "arrow.uturn.forward", action: redo)
                    .disabled(!history.canRedo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            ToolbarItem {
                Button("Export", systemImage: "square.and.arrow.up") { exporting = true }
            }
        }
        .sheet(isPresented: $exporting) { ExportSheet(design: design) }
        .onChange(of: selectedArea) { selection = nil }
        .onChange(of: design.style) { _, style in
            let fallback = StylePickerModel.fallbackArea(current: selectedArea, style: style)
            if fallback != selectedArea {
                selectedArea = fallback
                selection = nil
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { addImage(data) }
                photoItem = nil
            }
        }
        .fileImporter(isPresented: $importingFile, allowedContentTypes: [.image, .svg]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) { addImage(data) }
        }
    }

    @ViewBuilder private var canvas: some View {
        if showPreview {
            ShirtMockupView(design: design, side: previewSide)
        } else {
            EditableCanvas(design: $design, area: area, selection: $selection)
        }
    }

    private var toolStrip: some View {
        HStack(spacing: 20) {
            Button("Text", systemImage: "textformat", action: addText)
            PhotosPicker(selection: $photoItem, matching: .images) {
                Label("Photo", systemImage: "photo")
            }
            Button("File", systemImage: "folder") { importingFile = true }
            Spacer()
            Toggle("Preview", systemImage: "tshirt", isOn: $showPreview)
                .onChange(of: showPreview) { _, on in
                    if on { previewSide = area == .back ? .back : .front }
                }
                .toggleStyle(.button)
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.bordered)
    }

    private func undo() { if let d = history.undo(current: design) { restore(d) } }
    private func redo() { if let d = history.redo(current: design) { restore(d) } }

    private func restore(_ d: Design) {
        restoring = d != design
        design = d
        if design.layer(id: selection, in: area) == nil { selection = nil }
    }

    private func addText() {
        showPreview = false
        let layer = Layer(content: .text(TextSpec(string: "Your Text")), transform: LayerTransform(scale: 0.6))
        design.add(layer, to: area)
        selection = layer.id
    }

    private func addImage(_ data: Data) {
        let isSVG = AssetStore.isSVG(data)
        guard isSVG || PlatformImage(data: data) != nil, let id = try? AssetStore.shared.save(data) else { return }
        showPreview = false
        let layer = Layer(content: isSVG ? .svg(assetID: id) : .image(assetID: id),
                          transform: LayerTransform(scale: 0.7))
        design.add(layer, to: area)
        selection = layer.id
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
            Picker("Style", selection: $design.style) {
                ForEach(StylePickerModel.visibleStyles(current: design.style)) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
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
