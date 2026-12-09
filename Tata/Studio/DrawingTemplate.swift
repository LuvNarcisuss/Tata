import SwiftUI

struct DrawingTemplate: Identifiable, Equatable {
    let id: String
    let title: String
    let format: CanvasFormat
    let price: Int

    static let catalog = [
        Self(id: "orchard-pear", title: "Orchard pear", format: .square, price: 0),
        Self(id: "harbor-sail", title: "Harbor sail", format: .landscape, price: 0),
        Self(id: "tulip-pitcher", title: "Tulip pitcher", format: .portrait, price: 80),
        Self(id: "glasshouse", title: "Glasshouse", format: .landscape, price: 160)
    ]

    private struct StrokeLayer: Decodable {
        let name: String
        let marks: [Mark]
    }

    func drawing(format target: CanvasFormat, paper: Stock) throws -> Drawing {
        guard let data = NSDataAsset(name: "template-" + id)?.data,
              let layers = try? JSONDecoder().decode([StrokeLayer].self, from: data), !layers.isEmpty else {
            throw Notice("This template could not be opened.")
        }
        var document = Drawing(format: target, paper: paper)
        let workingLayer = PaintLayer(name: "My marks")
        let scaleX = min(1, format.ratio / target.ratio)
        let scaleY = min(1, target.ratio / format.ratio)
        document.title = title
        document.layers = layers.map { layer in
            let marks = layer.marks.map { source in
                var mark = source
                mark.size *= scaleX
                mark.points = source.points.map {
                    CGPoint(x: 0.5 + ($0.x - 0.5) * scaleX, y: 0.5 + ($0.y - 0.5) * scaleY)
                }
                return mark
            }
            return PaintLayer(name: layer.name, marks: marks)
        } + [workingLayer]
        document.active = workingLayer.id
        return document
    }

    static let previews: [String: UIImage] = Dictionary(uniqueKeysWithValues: catalog.compactMap { template in
        guard let drawing = try? template.drawing(format: template.format, paper: .warm) else { return nil }
        return (template.id, Painting.image(drawing, width: 380))
    })
}

struct TemplatePicker: View {
    @EnvironmentObject private var wallet: DiamondWallet
    let selected: DrawingTemplate?
    let choose: (DrawingTemplate?) -> Void

    var body: some View {
        VStack(spacing: 12) {
            SheetTitle(title: "Drawing templates")
            ScrollView {
                VStack(spacing: 16) {
                    Button { choose(nil) } label: {
                        HStack {
                            Text("Blank canvas").font(.label(16))
                            Spacer()
                            if selected == nil { Glyph(name: "check", size: 18) }
                        }.padding(.horizontal, 14).frame(minHeight: 48)
                            .background(Paint.white, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .accessibilityAddTraits(selected == nil ? .isSelected : [])
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 12)], spacing: 18) {
                        ForEach(DrawingTemplate.catalog) { template in
                            Button { choose(template) } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    ZStack {
                                        Color(rgb: Stock.warm.hex)
                                        if let thumbnail = DrawingTemplate.previews[template.id] {
                                            Image(uiImage: thumbnail).resizable().scaledToFit()
                                        }
                                    }
                                    .aspectRatio(1.25, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 7)
                                            .strokeBorder(selected == template ? Paint.blue : Paint.rule, lineWidth: selected == template ? 2 : 1)
                                    }
                                    Text(template.title).font(.editorial(21))
                                    Text(wallet.templatePriceLabel(template)).font(.label(14)).foregroundStyle(Paint.blue)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                            .accessibilityLabel(template.title)
                            .accessibilityValue(wallet.templatePriceLabel(template))
                            .accessibilityAddTraits(selected == template ? .isSelected : [])
                            .accessibilityIdentifier("template." + template.id)
                        }
                    }
                }
            }
        }
        .padding(20).padding(.top, 8).background(Paint.paper)
        .foregroundStyle(Paint.ink).buttonStyle(.plain).presentationDragIndicator(.visible)
    }
}
