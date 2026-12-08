import CryptoKit
import PDFKit
import SwiftUI

enum Agreement: String, CaseIterable, Identifiable {
    case terms = "TermsOfService"
    case privacy = "PrivacyPolicy"

    var id: Self { self }
    var title: String { self == .terms ? "Terms of Service" : "Privacy Policy" }

    var url: URL? {
        Bundle.main.url(forResource: "Tata" + rawValue, withExtension: "pdf")
    }

    var publicationURL: URL? {
        // A release pins both the hosted edition and its approved bundled bytes.
        guard let edition = Bundle.main.object(forInfoDictionaryKey: "TataAgreementEdition") as? String,
              !edition.isEmpty, edition.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil,
              url?.lastPathComponent == "Tata" + rawValue + ".pdf" else { return nil }
        return CommunityService.url.appendingPathComponent("storage/v1/object/public/tata-legal/" + edition + "/" + rawValue + ".pdf")
    }

    func verifiedHostedDocument() async -> PDFDocument? {
        guard let remote = publicationURL, remote.scheme == "https",
              let url, let bundled = try? Data(contentsOf: url) else { return nil }
        do {
            let request = URLRequest(url: remote, timeoutInterval: 8)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard response.url == remote, (response as? HTTPURLResponse)?.statusCode == 200,
                  response.mimeType == "application/pdf", data.starts(with: "%PDF-".utf8),
                  SHA256.hash(data: data) == SHA256.hash(data: bundled),
                  let document = PDFDocument(data: data), document.pageCount > 0
            else { return nil }
            return document
        } catch { return nil }
    }

    static let revision: String? = {
        var digest = SHA256()
        for document in allCases {
            guard let url = document.url, let bytes = try? Data(contentsOf: url),
                  let pdf = PDFDocument(data: bytes), pdf.pageCount > 0 else { return nil }
            guard let remote = document.publicationURL else { return nil }
            digest.update(data: Data(remote.absoluteString.utf8))
            digest.update(data: Data(document.rawValue.utf8))
            digest.update(data: Data(SHA256.hash(data: bytes)))
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }()

    static func recordAcceptance(account: UUID, revision: String) throws {
        struct Receipt: Codable {
            let account: UUID
            let revision: String
            let acceptedAt: Date
        }
        guard revision == Self.revision else { throw Notice("Review the current agreements to continue.") }
        let folder = URL.applicationSupportDirectory
            .appendingPathComponent("Tata/Accounts").appendingPathComponent(account.uuidString)
            .appendingPathComponent("AgreementReceipts", isDirectory: true)
        let file = folder.appendingPathComponent(revision).appendingPathExtension("json")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                let receipt = try JSONDecoder().decode(Receipt.self, from: Data(contentsOf: file))
                if receipt.account == account && receipt.revision == revision { return }
                throw Notice("This agreement record could not be verified.")
            }
            let receipt = Receipt(account: account, revision: revision, acceptedAt: Date())
            try JSONEncoder().encode(receipt).write(to: file, options: .atomic)
        } catch {
            throw Notice("Your agreement choice could not be saved on this iPhone. Try again.")
        }
    }
}

struct AgreementRow: View {
    let checked: Bool
    let toggle: () -> Void
    let open: (Agreement) -> Void

    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 13
    @Environment(\.dynamicTypeSize) private var typeSize

    private var sentence: AttributedString {
        var text = AttributedString("I agree to the ")
        for agreement in Agreement.allCases {
            if agreement == .privacy { text += AttributedString(" and ") }
            let title = typeSize.isAccessibilitySize ? agreement.title
                : agreement.title.replacingOccurrences(of: " ", with: "\u{00A0}")
            var link = AttributedString(title)
            link.link = agreement.publicationURL
            link.underlineStyle = .single
            text += link
        }
        return text + AttributedString(".")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Button(action: toggle) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(checked ? Paint.blue : Paint.white)
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(checked ? Paint.blue : Paint.secondary) }
                    .frame(width: 22, height: 22)
                    .overlay { if checked { Glyph(name: "check", size: 16).foregroundStyle(.white) } }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Agree to the Terms of Service and Privacy Policy")
            .accessibilityValue(checked ? "Checked" : "Unchecked")
            .accessibilityAddTraits(checked ? .isSelected : [])
            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + fontSize * 0.35 }

            Text(sentence)
                .font(.label(13))
                .tint(Paint.blue)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.openURL, OpenURLAction { url in
                    guard let agreement = Agreement.allCases.first(where: { $0.publicationURL == url })
                    else { return .discarded }
                    open(agreement)
                    return .handled
                })
        }
    }
}

struct AgreementReader: View {
    let agreement: Agreement
    @Environment(\.dismiss) private var dismiss
    @State private var document: PDFDocument?
    @State private var usingSavedCopy = false

    init(agreement: Agreement) {
        self.agreement = agreement
        _document = State(initialValue: agreement.url.flatMap { PDFDocument(url: $0) })
    }

    var body: some View {
        NavigationStack {
            Group {
                if let document, document.pageCount > 0 {
                    AgreementPDF(document: document)
                        .safeAreaInset(edge: .bottom) {
                            if usingSavedCopy {
                                Text("Saved copy").font(.footnote).foregroundStyle(.secondary)
                                    .padding(6).frame(maxWidth: .infinity).background(.bar)
                            }
                        }
                } else {
                    Text("This document is unavailable.").foregroundStyle(Paint.secondary)
                }
            }
            .navigationTitle(agreement.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }.tint(Paint.blue).preferredColorScheme(.light)
            .task(id: agreement.id) {
                let hosted = await agreement.verifiedHostedDocument()
                guard !Task.isCancelled else { return }
                if let hosted { document = hosted } else { usingSavedCopy = true }
            }
    }
}

private struct AgreementPDF: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let reader = PDFView()
        reader.document = document
        reader.autoScales = true
        reader.displayMode = .singlePageContinuous
        reader.backgroundColor = UIColor(Paint.paper)
        reader.accessibilityIdentifier = "agreement.pdf"
        return reader
    }

    func updateUIView(_ reader: PDFView, context: Context) {
        guard reader.document !== document else { return }
        let previousPage = reader.currentPage.flatMap { reader.document?.index(for: $0) }
        let point = reader.currentDestination?.point
        let scale = reader.scaleFactor
        reader.document = document
        if let previousPage, previousPage < document.pageCount,
           let page = document.page(at: previousPage), let point {
            reader.scaleFactor = scale
            reader.go(to: PDFDestination(page: page, at: point))
        }
    }
}
