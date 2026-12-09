import SwiftUI
import UIKit

enum CanvasFormat: String, Codable, CaseIterable {
    case portrait = "Portrait"
    case square = "Square"
    case landscape = "Landscape"
    var ratio: CGFloat {
        switch self {
        case .portrait: return 0.8
        case .square: return 1
        case .landscape: return 4 / 3
        }
    }
    var notation: String {
        switch self {
        case .portrait: return "4:5"
        case .square: return "1:1"
        case .landscape: return "4:3"
        }
    }
    var pixels: CGSize { CGSize(width: 1600, height: 1600 / ratio) }
}

enum Stock: String, Codable, CaseIterable {
    case warm = "Warm"
    case white = "White"
    case gray = "Gray"
    var hex: Int {
        switch self {
        case .warm: return 0xF4EAD0
        case .white: return 0xFFFFFF
        case .gray: return 0xE0DCD3
        }
    }
}

enum Brush: String, Codable, CaseIterable {
    case gouache = "Dry gouache"
    case graphite = "Graphite"
    case ink = "Ink pen"
    case watercolor = "Watercolor"
    var detail: String {
        switch self {
        case .gouache: return "Opaque"
        case .graphite: return "Fine line"
        case .ink: return "Solid line"
        case .watercolor: return "Translucent"
        }
    }
}

struct Mark: Codable, Equatable {
    var points: [CGPoint]
    var color: Int
    var size: CGFloat
    var brush: Brush
    var erasing: Bool
}

struct PaintLayer: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var opacity: CGFloat?
    var multiply: Bool?
    var visible = true
    var base: String?
    var marks: [Mark] = []
}

struct Drawing: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = "Untitled drawing"
    var format: CanvasFormat
    var paper: Stock
    var brush = Brush.graphite
    var eraserSelected: Bool?
    var width: CGFloat = 18
    var ink = 0x25241E
    var layers: [PaintLayer]
    var active: UUID
    var changed = Date()
    var preview: Data?
    var caption = ""
    var medium = "Graphite"
    var category: String?
    var publicationKey = UUID()

    init(format: CanvasFormat = .portrait, paper: Stock = .warm) {
        self.format = format
        self.paper = paper
        let layer = PaintLayer(name: "First marks")
        layers = [layer]
        active = layer.id
    }

    static func studies() -> [Drawing] {
        var poppy = Drawing()
        poppy.id = UUID(uuidString: "B5BB1E86-31FF-47BB-A975-530E53640001")!
        poppy.changed = Date(timeIntervalSince1970: 1_780_272_000)
        poppy.title = "Poppy study"
        poppy.medium = "Gouache"
        poppy.caption = "A first pass at the poppies on my desk."
        poppy.ink = 0xC93D29
        poppy.brush = .gouache
        poppy.layers = [PaintLayer(name: "Pencil lines", opacity: 0.72, multiply: true, base: "poppy-underdrawing"), PaintLayer(name: "First color")]
        poppy.active = poppy.layers[1].id
        var hand = Drawing(format: .square)
        hand.id = UUID(uuidString: "B5BB1E86-31FF-47BB-A975-530E53640002")!
        hand.title = "Hand study"
        hand.layers[0].base = "hand-study"
        hand.changed = poppy.changed.addingTimeInterval(-86400)
        return [poppy, hand]
    }

    func attachment(owner: String) -> Artwork {
        Artwork(
            id: "drawing-" + id.uuidString, title: title, medium: medium, category: category ?? "Painting", artist: owner,
            image: layers.compactMap(\.base).first ?? "", caption: caption, preview: preview, sourceDrawing: id)
    }
}

extension UIColor {
    convenience init(rgb: Int) {
        self.init(
            red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

enum Painting {
    static func hasVisibleArtwork(_ document: Drawing) -> Bool {
        guard document.layers.contains(where: {
            $0.visible && ($0.opacity ?? 1) > 0 && ($0.base != nil || $0.marks.contains { !$0.erasing && !$0.points.isEmpty })
        }) else { return false }
        let size = document.format.pixels
        let width = Int(size.width)
        let height = Int(size.height)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let data = context.data else { return false }
        let rect = CGRect(origin: .zero, size: size)
        let pixels = data.assumingMemoryBound(to: UInt32.self)
        context.setFillColor(UIColor(rgb: document.paper.hex).cgColor)
        context.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        let paper = pixels.pointee
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        render(document, in: rect, context: context)
        UIGraphicsPopContext()
        return UnsafeBufferPointer(start: pixels, count: width * height).contains { $0 != paper }
    }

    static func render(_ document: Drawing, in rect: CGRect, context: CGContext, live: Mark? = nil) {
        context.saveGState()
        context.clip(to: rect)
        context.setFillColor(UIColor(rgb: document.paper.hex).cgColor)
        context.fill(rect)
        for layer in document.layers where layer.visible {
            composite(layer, in: rect, context: context) {
                paintLayer(layer, in: rect, context: context)
                if layer.id == document.active, let live { stroke(live, in: rect, context: context) }
            }
        }
        context.restoreGState()
    }

    static func composite(_ layer: PaintLayer, in rect: CGRect, context: CGContext, draw: () -> Void) {
        context.saveGState()
        context.setAlpha(layer.opacity ?? 1)
        context.setBlendMode(layer.multiply == true ? .multiply : .normal)
        context.beginTransparencyLayer(in: rect, auxiliaryInfo: nil)
        draw()
        context.endTransparencyLayer()
        context.restoreGState()
    }

    static func paintLayer(_ layer: PaintLayer, in rect: CGRect, context: CGContext) {
        if let base = layer.base { UIImage(named: base)?.draw(in: rect) }
        for mark in layer.marks { stroke(mark, in: rect, context: context) }
    }

    static func stroke(_ mark: Mark, in rect: CGRect, context: CGContext) {
        guard let first = mark.points.first else { return }
        func point(_ normalized: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + normalized.x * rect.width, y: rect.minY + normalized.y * rect.height)
        }
        let opacity: CGFloat
        let weight: CGFloat
        switch mark.brush {
        case .gouache: (opacity, weight) = (0.96, 1)
        case .graphite: (opacity, weight) = (0.68, 0.42)
        case .ink: (opacity, weight) = (1, 0.68)
        case .watercolor: (opacity, weight) = (0.34, 1.65)
        }
        let width = max(0.55, mark.size * rect.width / 1600 * (mark.erasing ? 2 : weight))
        context.saveGState()
        context.setBlendMode(mark.erasing ? .clear : .normal)
        let color = UIColor(rgb: mark.color).withAlphaComponent(mark.erasing ? 1 : opacity).cgColor
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        if mark.points.count == 1 {
            let p = point(first)
            context.fillEllipse(in: CGRect(x: p.x - width / 2, y: p.y - width / 2, width: width, height: width))
        } else {
            context.beginPath()
            context.move(to: point(first))
            for p in mark.points.dropFirst() { context.addLine(to: point(p)) }
            context.strokePath()
        }
        context.restoreGState()
    }

    static func image(_ document: Drawing, width: CGFloat) -> UIImage {
        let size = CGSize(width: width, height: width / document.format.ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image {
            render(document, in: CGRect(origin: .zero, size: size), context: $0.cgContext)
        }
    }
}

@MainActor
final class Easel: ObservableObject {
    @Published private(set) var document: Drawing
    private(set) var hasVisibleArtwork: Bool
    @Published private(set) var dirty = false
    var erasing: Bool {
        get { document.eraserSelected ?? false }
        set { edit(history: false) { $0.eraserSelected = newValue } }
    }
    private var past: [Drawing] = []
    private var future: [Drawing] = []
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    init(_ document: Drawing) {
        self.document = document
        hasVisibleArtwork = Painting.hasVisibleArtwork(document)
    }

    func open(_ document: Drawing) {
        past.removeAll()
        future.removeAll()
        hasVisibleArtwork = Painting.hasVisibleArtwork(document)
        self.document = document
        dirty = false
    }

    func edit(history: Bool = true, _ body: (inout Drawing) -> Void) {
        var next = document
        body(&next)
        guard next != document else { return }
        if history {
            past.append(document)
            if past.count > 60 { past.removeFirst() }
            future.removeAll()
        }
        let artworkChanged = next.layers != document.layers || next.paper != document.paper || next.format != document.format
        if artworkChanged {
            next.preview = nil
            hasVisibleArtwork = Painting.hasVisibleArtwork(next)
        }
        if artworkChanged || next.title != document.title || next.caption != document.caption ||
            next.medium != document.medium || next.category != document.category {
            next.publicationKey = UUID()
        }
        document = next
        dirty = true
    }

    func append(_ mark: Mark) {
        guard let index = document.layers.firstIndex(where: { $0.id == document.active && $0.visible }) else { return }
        edit { $0.layers[index].marks.append(mark) }
    }

    func undo() {
        guard let previous = past.popLast() else { return }
        future.append(document)
        hasVisibleArtwork = Painting.hasVisibleArtwork(previous)
        document = previous
        dirty = true
    }

    func redo() {
        guard let next = future.popLast() else { return }
        past.append(document)
        hasVisibleArtwork = Painting.hasVisibleArtwork(next)
        document = next
        dirty = true
    }

    func saved(_ value: Drawing) {
        document = value
        dirty = false
    }
}

final class DrawingSurface: UIView {
    var document: Drawing? {
        didSet {
            if oldValue?.id != document?.id {
                snapshots.removeAll()
                live = nil
            }
            let valid = Set(document?.layers.map(\.id) ?? [])
            snapshots = snapshots.filter { valid.contains($0.key) }
            setNeedsDisplay()
        }
    }
    private struct Snapshot {
        let layer: PaintLayer
        let size: CGSize
        let image: UIImage
    }
    private var snapshots: [UUID: Snapshot] = [:]
    var erasing = false
    var finished: ((Mark) -> Void)?
    private var live: Mark?

    override func draw(_ rect: CGRect) {
        guard let document, let context = UIGraphicsGetCurrentContext() else { return }
        context.setFillColor(UIColor(rgb: document.paper.hex).cgColor)
        context.fill(bounds)
        for layer in document.layers where layer.visible {
            let raster: UIImage
            if let snapshot = snapshots[layer.id], snapshot.size == bounds.size, snapshot.layer == layer {
                raster = snapshot.image
            } else {
                let format = UIGraphicsImageRendererFormat()
                format.scale = traitCollection.displayScale
                format.opaque = false
                raster = UIGraphicsImageRenderer(size: bounds.size, format: format).image {
                    Painting.paintLayer(layer, in: self.bounds, context: $0.cgContext)
                }
                snapshots[layer.id] = Snapshot(layer: layer, size: bounds.size, image: raster)
            }
            Painting.composite(layer, in: bounds, context: context) {
                raster.draw(in: bounds)
                if let live, layer.id == document.active {
                    Painting.stroke(live, in: bounds, context: context)
                }
            }
        }
    }

    private func position(_ touch: UITouch) -> CGPoint {
        let p = touch.location(in: self)
        return CGPoint(x: p.x / max(1, bounds.width), y: p.y / max(1, bounds.height))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let document,
            document.layers.contains(where: { $0.id == document.active && $0.visible })
        else { return }
        live = Mark(
            points: [position(touch)], color: document.ink, size: document.width, brush: document.brush,
            erasing: erasing)
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        for sample in event?.coalescedTouches(for: touch) ?? [touch] { live?.points.append(position(sample)) }
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var mark = live else { return }
        if let touch = touches.first, let last = mark.points.last, last != position(touch) {
            mark.points.append(position(touch))
        }
        live = nil
        finished?(mark)
        setNeedsDisplay()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        live = nil
        setNeedsDisplay()
    }
}

struct FingerCanvas: UIViewRepresentable {
    @ObservedObject var easel: Easel
    func makeUIView(context: Context) -> DrawingSurface {
        let view = DrawingSurface()
        view.contentMode = .redraw
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Drawing canvas"
        view.accessibilityTraits = .allowsDirectInteraction
        return view
    }
    func updateUIView(_ view: DrawingSurface, context: Context) {
        view.document = easel.document
        view.erasing = easel.erasing
        view.finished = { easel.append($0) }
        view.setNeedsDisplay()
    }
}
