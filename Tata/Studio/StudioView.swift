import SwiftUI

private enum StudioPanel: String, Identifiable {
    case brushes, palette, layers
    var id: Self { self }
}

let studioColors: [(name: String, hex: Int)] = [
    ("Vermilion", 0xC93D29), ("Ultramarine", 0x243AB2), ("Ochre", 0xE3AE42), ("Forest", 0x52634C), ("Ink", 0x25241E),
    ("Rose", 0xE3988B), ("Slate", 0x828BA5), ("Sand", 0xDAC484), ("Sage", 0x9EAE91), ("Taupe", 0xA19689),
    ("Peach", 0xE8B9A4), ("Mist", 0xBED9E4), ("Linen", 0xF4EAD0), ("Celadon", 0xC9D5B9), ("Chalk", 0xFBF9F3),
]

struct StudioView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var easel: Easel
    @EnvironmentObject private var route: Navigation
    @State private var panel: StudioPanel?
    @State private var justSaved = false
    private var doc: Drawing { easel.document }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 3) {
                HStack {
                    Text("Studio").font(.editorial(53))
                    Spacer()
                    IconButton(icon: "plus", label: "New canvas") { route.open(.newCanvas) }
                }
                Rule(dark: true)
                HStack {
                    Text(doc.title).font(.editorial(26)).lineLimit(1)
                        .accessibilityIdentifier("studio.drawing." + doc.id.uuidString)
                    Spacer()
                    if doc.layers.first(where: { $0.id == doc.active })?.visible == false {
                        Button("Layer hidden") { panel = .layers }.font(.label(12)).foregroundStyle(Paint.blue)
                    } else {
                        Text(doc.format.notation).font(.meta()).foregroundStyle(Paint.secondary)
                    }
                }.frame(minHeight: 44)
            }.padding(.horizontal, 20)
            GeometryReader { area in
                let ratio = doc.format.ratio
                let width = min(max(1, area.size.width - 40), max(1, area.size.height - 32) * ratio)
                FingerCanvas(easel: easel).frame(width: width, height: width / ratio)
                    .clipped().shadow(color: Paint.ink.opacity(0.12), radius: 0, x: 3, y: 3)
                    .position(x: area.size.width / 2, y: area.size.height / 2)
            }.background(Paint.stage)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button {
                        panel = .brushes
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("CURRENT BRUSH").font(.meta(9)).foregroundStyle(Paint.secondary)
                            HStack {
                                Text(easel.erasing ? "Eraser" : doc.brush.rawValue).font(.editorial(28))
                                Glyph(name: "down", size: 15)
                            }
                        }
                    }
                    Spacer()
                    IconButton(icon: "undo", label: "Undo") { easel.undo() }.disabled(!easel.canUndo).opacity(
                        easel.canUndo ? 1 : 0.35)
                    IconButton(icon: "redo", label: "Redo") { easel.redo() }.disabled(!easel.canRedo).opacity(
                        easel.canRedo ? 1 : 0.35)
                }
                Rule()
                HStack(spacing: 3) {
                    IconButton(
                        icon: "brush", label: "Brush library", circle: false,
                        color: easel.erasing ? Paint.ink : Paint.blue
                    ) { panel = .brushes }
                    IconButton(
                        icon: "eraser", label: "Eraser", circle: false, color: easel.erasing ? Paint.blue : Paint.ink
                    ) { easel.erasing.toggle() }
                    .accessibilityValue(easel.erasing ? "Selected" : "Off")
                    IconButton(icon: "layers", label: "Layers", circle: false) { panel = .layers }
                    Divider().frame(height: 22)
                    Button {
                        panel = .palette
                    } label: {
                        HStack {
                            ForEach(Array(studioColors.prefix(5)), id: \.hex) { swatch in
                                Circle().fill(Color(rgb: swatch.hex)).frame(width: 18, height: 18)
                                    .padding(3).overlay {
                                        if doc.ink == swatch.hex { Circle().strokeBorder(Paint.ink) }
                                    }
                                if swatch.hex != studioColors[4].hex { Spacer(minLength: 0) }
                            }
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityLabel("Choose drawing color")
                }
                HStack(spacing: 12) {
                    Pill(
                        title: justSaved ? "Draft saved" : "Save draft", primary: false,
                        enabled: easel.hasVisibleArtwork || easel.dirty
                    ) {
                        if store.perform({ try store.saveDrawing() }) { justSaved = true }
                    }.frame(maxWidth: 140)
                    Pill(title: "Continue", icon: "next", enabled: easel.hasVisibleArtwork) {
                        if store.perform({ try store.saveDrawing() }) { route.open(.publish) }
                    }
                }
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .paperPage()
        .onChange(of: easel.dirty) { _, dirty in if dirty { justSaved = false } }
        .sheet(item: $panel) { choice in
            Group {
                switch choice {
                case .brushes: BrushesView(brush: doc.brush, size: doc.width)
                case .palette: PaletteView(ink: doc.ink)
                case .layers: LayersView()
                }
            }
            .presentationDetents([.fraction(choice == .layers ? 0.5 : 0.63), .large])
            .presentationDragIndicator(.visible).presentationBackground(Paint.paper)
        }
    }
}

struct BrushesView: View {
    @EnvironmentObject private var easel: Easel
    @Environment(\.dismiss) private var dismiss
    @State var brush: Brush
    @State var size: CGFloat

    var body: some View {
        VStack(spacing: 12) {
            SheetTitle(title: "Brush library")
            ScrollView {
                VStack(spacing: 5) {
                    ForEach(Brush.allCases, id: \.self) { item in
                        Button {
                            brush = item
                        } label: {
                            HStack(spacing: 18) {
                                BrushSample(brush: item).frame(width: 66, height: 30)
                                VStack(alignment: .leading) {
                                    Text(item.rawValue).bold()
                                    Text(item.detail).font(.label(12)).foregroundStyle(Paint.secondary)
                                }
                                Spacer()
                                if brush == item { Glyph(name: "check").foregroundStyle(Paint.blue) }
                            }
                            .padding(.horizontal, 12).frame(minHeight: 56).background(
                                brush == item ? Paint.wash : .clear, in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                Rule().padding(.vertical, 10)
                HStack {
                    Text("Brush size")
                    Spacer()
                    Text("\(Int(size)) PX").font(.meta())
                }
                Slider(value: $size, in: 1...80, step: 1).accessibilityLabel("Brush size")
            }
            Pill(title: "Apply brush") {
                easel.edit(history: false) {
                    $0.brush = brush
                    $0.width = size
                }
                easel.erasing = false
                dismiss()
            }
        }.padding(20).padding(.top, 4)
    }
}

private struct BrushSample: View {
    let brush: Brush
    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 2, y: size.height * 0.8))
            path.addCurve(
                to: CGPoint(x: size.width - 2, y: 5),
                control1: CGPoint(x: size.width * 0.5, y: -13),
                control2: CGPoint(x: size.width * 0.63, y: size.height + 8))
            let color: Color = brush == .gouache ? Paint.red : (brush == .watercolor ? Color(rgb: 0x648E95) : Paint.ink)
            context.stroke(path, with: .color(color), lineWidth: brush == .graphite ? 1 : brush == .ink ? 2.5 : 4.5)
        }
    }
}

struct PaletteView: View {
    @EnvironmentObject private var easel: Easel
    @Environment(\.dismiss) private var dismiss
    @State var ink: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetTitle(title: "Color palette")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("STUDIO COLORS").font(.meta()).foregroundStyle(Paint.secondary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(studioColors, id: \.hex) { color in
                            Button {
                                ink = color.hex
                            } label: {
                                Circle().fill(Color(rgb: color.hex)).frame(width: 38, height: 38)
                                    .overlay { Circle().stroke(Paint.rule, lineWidth: 0.6) }.padding(4)
                                    .overlay {
                                        if ink == color.hex {
                                            Circle().strokeBorder(Paint.ink)
                                            Glyph(name: "check").foregroundStyle(
                                                color.hex == 0xFBF9F3 ? Paint.ink : .white)
                                        }
                                    }
                            }.accessibilityLabel(color.name).accessibilityAddTraits(ink == color.hex ? .isSelected : [])
                        }
                    }
                    Rule()
                    HStack {
                        Text(studioColors.first { $0.hex == ink }?.name ?? "Color")
                        Spacer()
                        Text(String(format: "#%06X", ink)).font(.meta())
                    }
                }
            }
            Pill(title: "Use color") {
                easel.edit(history: false) { $0.ink = ink }
                easel.erasing = false
                dismiss()
            }
        }.padding(20).padding(.top, 4)
    }
}

struct LayersView: View {
    @EnvironmentObject private var easel: Easel
    @State private var adjustingOpacity: UUID?
    var body: some View {
        VStack(spacing: 12) {
            SheetTitle(title: "Layers")
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(easel.document.layers.reversed()) { layer in
                        HStack {
                            Button {
                                easel.edit(history: false) { $0.active = layer.id }
                            } label: {
                                HStack {
                                    if let base = layer.base {
                                        ArtImage(asset: base).frame(width: 42, height: 46).clipShape(
                                            RoundedRectangle(cornerRadius: 3))
                                    } else {
                                        Glyph(name: "brush").frame(width: 42, height: 46).background(Paint.white)
                                    }
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(layer.name)
                                        Text(layer.visible ? "\(layer.multiply == true ? "Multiply" : "Normal") · \(Int(((layer.opacity ?? 1) * 100).rounded()))%" : "Hidden").font(.label(12))
                                            .foregroundStyle(Paint.secondary)
                                    }
                                    Spacer()
                                }.contentShape(Rectangle())
                            }
                            IconButton(
                                icon: "eye", label: (layer.visible ? "Hide " : "Show ") + layer.name, circle: false,
                                color: layer.visible ? Paint.blue : Paint.secondary.opacity(0.45)
                            ) {
                                easel.edit { doc in
                                    if let i = doc.layers.firstIndex(where: { $0.id == layer.id }) {
                                        doc.layers[i].visible.toggle()
                                    }
                                }
                            }
                        }.padding(8).background(
                            easel.document.active == layer.id ? Paint.wash : Paint.white,
                            in: RoundedRectangle(cornerRadius: 6))
                    }
                    if let layer = easel.document.layers.first(where: { $0.id == easel.document.active }) {
                        Toggle("Multiply", isOn: Binding(get: { layer.multiply ?? false }, set: { value in
                            easel.edit { doc in
                                if let index = doc.layers.firstIndex(where: { $0.id == layer.id }) { doc.layers[index].multiply = value }
                            }
                        }))
                        HStack {
                            Text("Opacity")
                            Slider(value: Binding(get: { Double(layer.opacity ?? 1) }, set: { value in
                                guard let index = easel.document.layers.firstIndex(where: { $0.id == layer.id }),
                                      easel.document.layers[index].opacity ?? 1 != CGFloat(value) else { return }
                                easel.edit(history: adjustingOpacity != layer.id) { doc in
                                    doc.layers[index].opacity = CGFloat(value)
                                }
                                adjustingOpacity = layer.id
                            }), in: 0...1, step: 0.05, onEditingChanged: { editing in
                                if !editing { adjustingOpacity = nil }
                            })
                            .accessibilityLabel("Layer opacity")
                        }
                        if easel.document.layers.count > 1,
                           let index = easel.document.layers.firstIndex(where: { $0.id == layer.id }) {
                            HStack {
                                Button("Move down") { move(layer.id, by: -1) }
                                    .disabled(index == 0)
                                Spacer()
                                Button("Move up") { move(layer.id, by: 1) }
                                    .disabled(index == easel.document.layers.count - 1)
                            }.foregroundStyle(Paint.blue)
                        }
                    }
                    HStack {
                        Rectangle().fill(Color(rgb: easel.document.paper.hex)).frame(width: 42, height: 46)
                        VStack(alignment: .leading) {
                            Text("Paper")
                            Text(easel.document.paper.rawValue).font(.label(12))
                        }
                        Spacer()
                    }.padding(8).background(Paint.white)
                }
            }
            Pill(title: "Add layer", icon: "plus") {
                easel.edit { doc in
                    let layer = PaintLayer(name: "Layer \(doc.layers.count + 1)")
                    doc.layers.append(layer)
                    doc.active = layer.id
                }
            }
        }.padding(20).padding(.top, 4)
    }

    private func move(_ id: UUID, by offset: Int) {
        easel.edit { drawing in
            guard let index = drawing.layers.firstIndex(where: { $0.id == id }),
                  drawing.layers.indices.contains(index + offset) else { return }
            drawing.layers.swapAt(index, index + offset)
        }
    }
}
