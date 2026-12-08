import SwiftUI

enum Paint {
    static let paper = Color(rgb: 0xFBF7EE)
    static let ink = Color(rgb: 0x21211F)
    static let secondary = Color(rgb: 0x68645C)
    static let rule = Color(rgb: 0xD6D0C2)
    static let blue = Color(rgb: 0x243AB2)
    static let red = Color(rgb: 0xC93D29)
    static let wash = Color(rgb: 0xE9E9F5)
    static let white = Color(rgb: 0xFFFDF7)
    static let stage = Color(rgb: 0xE4DFD5)
    static let film = Color(rgb: 0x191B24)
}

extension Color { init(rgb: Int) { self.init(uiColor: UIColor(rgb: rgb)) } }

extension Font {
    static func editorial(_ size: CGFloat) -> Font { .custom("Baskerville", size: size, relativeTo: .title) }
    static func label(_ size: CGFloat = 14) -> Font { .custom("HelveticaNeue", size: size, relativeTo: .body) }
    static func meta(_ size: CGFloat = 10) -> Font { .custom("Menlo", size: size, relativeTo: .caption) }
}

struct Glyph: View {
    let name: String
    var size: CGFloat = 20
    var body: some View {
        Image("action-" + name).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct IconButton: View {
    let icon: String
    let label: String
    var circle = true
    var color = Paint.ink
    var fill = Color.clear
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Glyph(name: icon).foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(fill, in: Circle())
                .overlay { if circle { Circle().strokeBorder(Paint.rule, lineWidth: 0.8) } }
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(label)
    }
}

struct ArtImage: View {
    var asset: String
    var data: Data? = nil
    var fit = false
    var anchor = UnitPoint.center

    var body: some View {
        GeometryReader { geometry in
            if let image = data.flatMap({ UIImage(data: $0) }) ?? (asset.isEmpty ? nil : UIImage(named: asset)) {
                let frame = geometry.size
                let horizontal = frame.width / max(1, image.size.width)
                let vertical = frame.height / max(1, image.size.height)
                let scale = fit ? min(horizontal, vertical) : max(horizontal, vertical)
                let width = image.size.width * scale
                let height = image.size.height * scale
                Image(uiImage: image).resizable().frame(width: width, height: height)
                    .offset(x: (frame.width - width) * anchor.x, y: (frame.height - height) * anchor.y)
            }
        }.background(Paint.stage).clipped()
    }
}

struct Portrait: View {
    let artist: Artist
    var size: CGFloat = 44
    var body: some View {
        ArtImage(asset: artist.portrait, data: artist.portraitData).frame(width: size, height: size).clipShape(Circle())
            .accessibilityHidden(true)
    }
}

struct Rule: View {
    var dark = false
    var body: some View { Rectangle().fill(dark ? Paint.ink : Paint.rule).frame(height: dark ? 1 : 0.75) }
}

struct PageHeader: View {
    let title: String
    var trailingIcon: String? = nil
    var trailingLabel = ""
    var action: () -> Void = {}
    @EnvironmentObject private var route: Navigation
    var body: some View {
        HStack {
            IconButton(icon: "back", label: "Back") { route.back() }
            Spacer()
            if let trailingIcon { IconButton(icon: trailingIcon, label: trailingLabel, action: action) }
        }
        .overlay { Text(title).font(.label(17)).bold().allowsHitTesting(false) }
        .padding(.horizontal, 12).frame(minHeight: 50)
    }
}

struct Pill: View {
    let title: String
    var primary = true
    var icon: String? = nil
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.label(15)).fontWeight(.medium)
                .frame(maxWidth: .infinity).frame(minHeight: 46)
                .overlay(alignment: .trailing) { if let icon { Glyph(name: icon, size: 17).padding(.trailing, 15) } }
                .foregroundStyle(enabled ? (primary ? Color.white : Paint.ink) : Paint.secondary)
                .background(enabled ? (primary ? Paint.blue : .clear) : Paint.rule.opacity(0.46), in: Capsule())
                .overlay { if !primary && enabled { Capsule().strokeBorder(Paint.rule, lineWidth: 1) } }
        }.disabled(!enabled)
    }
}

struct Chips: View {
    let names: [String]
    let selected: String
    let choose: (String) -> Void
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 7) {
                ForEach(names, id: \.self) { name in
                    Button {
                        choose(name)
                    } label: {
                        Text(name).font(.label(12)).fontWeight(.medium).padding(.horizontal, 15).frame(minHeight: 30)
                            .foregroundStyle(selected == name ? .white : Paint.ink)
                            .background(selected == name ? Paint.blue : .clear, in: Capsule())
                            .overlay { if selected != name { Capsule().strokeBorder(Paint.rule, lineWidth: 1) } }
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }.accessibilityAddTraits(selected == name ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden).fixedSize(horizontal: false, vertical: true)
    }
}

struct SearchBox: View {
    let hint: String
    @Binding var text: String
    var body: some View {
        HStack {
            Glyph(name: "search", size: 18)
            TextField(hint, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
            if !text.isEmpty { IconButton(icon: "close", label: "Clear search", circle: false) { text = "" } }
        }
        .padding(.horizontal, 14).frame(minHeight: 44).background(Paint.white, in: Capsule())
        .overlay { Capsule().strokeBorder(Paint.rule, lineWidth: 1) }
    }
}

extension View {
    func paperPage() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Paint.paper.ignoresSafeArea()).foregroundStyle(Paint.ink)
            .toolbar(.hidden, for: .navigationBar)
    }
    func inputBox() -> some View {
        self.padding(13).frame(maxWidth: .infinity, alignment: .leading)
            .background(Paint.white, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Paint.rule) }
    }
}

struct SheetTitle: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title).font(.editorial(34))
                Spacer()
                IconButton(icon: "close", label: "Close") { dismiss() }
            }
            Rule()
        }
    }
}

struct EmptyNote: View {
    let title: String
    var body: some View {
        Text(title).font(.label()).foregroundStyle(Paint.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 20)
    }
}
