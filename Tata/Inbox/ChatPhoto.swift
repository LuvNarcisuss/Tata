import CoreTransferable
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct ChatPhoto: Transferable {
    let jpeg: Data
    static let importError = Notice("This photo could not be opened. Choose another photo.")

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 900
            ]
            guard let source = CGImageSourceCreateWithURL(file.file as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.86) else {
                throw importError
            }
            return ChatPhoto(jpeg: jpeg)
        }
    }

    func attachment(owner: String) -> Artwork {
        Artwork(id: "photo-" + UUID().uuidString.lowercased(), title: "Photo", medium: "Photography",
                category: "Photography", artist: owner, image: "", caption: "", preview: jpeg)
    }
}

extension Artwork {
    var isChatPhoto: Bool {
        id.hasPrefix("photo-") && UUID(uuidString: String(id.dropFirst(6))) != nil
    }
}

struct ChatPhotoView: View {
    let data: Data
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Photo")
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
                    .background(.black.opacity(0.55), in: Circle())
            }
            .foregroundStyle(.white).accessibilityLabel("Close photo").padding()
        }
    }
}
