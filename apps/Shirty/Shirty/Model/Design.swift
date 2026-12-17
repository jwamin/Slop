import Foundation

/// A printable region of the shirt.
enum Area: String, Codable, CaseIterable, Identifiable {
    case front, back, leftSleeve, rightSleeve

    var id: String { rawValue }

    var title: String {
        switch self {
        case .front: "Front"
        case .back: "Back"
        case .leftSleeve: "Left Sleeve"
        case .rightSleeve: "Right Sleeve"
        }
    }
}

/// Garment cut. Each style has its own silhouette, print areas and print sizes
/// (see `StyleSpec` and `Model/Styles/`).
enum ShirtStyle: String, Codable, CaseIterable, Identifiable {
    case classic, babydoll, vneck, raglan, longSleeve, tank, oversized

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic Tee"
        case .babydoll: "Babydoll"
        case .vneck: "V-Neck"
        case .raglan: "Raglan"
        case .longSleeve: "Long Sleeve"
        case .tank: "Tank"
        case .oversized: "Oversized"
        }
    }

    /// Tolerant decoding: a style this build does not know decodes as `.classic`
    /// so the design's layers are kept.
    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self = raw.flatMap(ShirtStyle.init(rawValue:)) ?? .classic
    }
}

/// RGBA colour stored as plain components so the model has no UI dependency.
struct RGBAColor: Codable, Equatable, Hashable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double = 1

    static let white = RGBAColor(red: 1, green: 1, blue: 1)
    static let black = RGBAColor(red: 0, green: 0, blue: 0)
}

/// Position, size and orientation of a layer. Position is the layer centre,
/// normalised 0...1 within the area; `scale` is relative to the area width.
struct LayerTransform: Codable, Equatable {
    var x: Double = 0.5
    var y: Double = 0.5
    var scale: Double = 0.5
    var rotation: Double = 0   // degrees
    var opacity: Double = 1
}

struct TextSpec: Codable, Equatable {
    var string: String
    var fontName: String = "Helvetica-Bold"
    var color: RGBAColor = .black
}

enum LayerContent: Codable, Equatable {
    case text(TextSpec)
    case image(assetID: UUID)
    case svg(assetID: UUID)
}

struct Layer: Codable, Equatable, Identifiable {
    var id = UUID()
    var content: LayerContent
    var transform = LayerTransform()
}

struct Design: Codable, Equatable {
    var name = "Untitled"
    var shirtColor: RGBAColor = .white
    var style: ShirtStyle = .classic
    /// Optional free-form labels for organising (e.g. "summer", "capsule 2").
    var tags: [String] = []
    /// Layers per area, ordered back-to-front.
    var layers: [Area: [Layer]] = [:]

    init(name: String = "Untitled", shirtColor: RGBAColor = .white, style: ShirtStyle = .classic,
         tags: [String] = [], layers: [Area: [Layer]] = [:]) {
        self.name = name
        self.shirtColor = shirtColor
        self.style = style
        self.tags = tags
        self.layers = layers
    }

    /// Tolerant decoding: designs saved before a field existed still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled"
        shirtColor = try c.decodeIfPresent(RGBAColor.self, forKey: .shirtColor) ?? .white
        style = (try? c.decodeIfPresent(ShirtStyle.self, forKey: .style)) ?? .classic
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        layers = try c.decodeIfPresent([Area: [Layer]].self, forKey: .layers) ?? [:]
    }

    func layers(in area: Area) -> [Layer] { layers[area] ?? [] }

    mutating func add(_ layer: Layer, to area: Area) {
        layers[area, default: []].append(layer)
    }

    mutating func removeLayer(id: Layer.ID, from area: Area) {
        layers[area]?.removeAll { $0.id == id }
    }

    func layer(id: Layer.ID?, in area: Area) -> Layer? {
        guard let id else { return nil }
        return layers[area]?.first { $0.id == id }
    }

    /// Applies `change` to one layer in place.
    mutating func mutateLayer(id: Layer.ID?, in area: Area, _ change: (inout Layer) -> Void) {
        guard let id, var stack = layers[area], let i = stack.firstIndex(where: { $0.id == id }) else { return }
        change(&stack[i])
        layers[area] = stack
    }

    /// Duplicates a layer just above itself, offset slightly. Returns the copy's id.
    @discardableResult
    mutating func duplicateLayer(id: Layer.ID, in area: Area) -> Layer.ID? {
        guard var stack = layers[area], let i = stack.firstIndex(where: { $0.id == id }) else { return nil }
        var copy = stack[i]
        copy.id = UUID()
        copy.transform.x = min(copy.transform.x + 0.05, 1)
        copy.transform.y = min(copy.transform.y + 0.05, 1)
        stack.insert(copy, at: i + 1)
        layers[area] = stack
        return copy.id
    }

    /// Moves a layer to `index` in the stack (clamped), i.e. reorders z-order.
    mutating func moveLayer(id: Layer.ID, in area: Area, to index: Int) {
        guard var stack = layers[area],
              let from = stack.firstIndex(where: { $0.id == id }) else { return }
        let layer = stack.remove(at: from)
        stack.insert(layer, at: min(max(index, 0), stack.count))
        layers[area] = stack
    }
}
