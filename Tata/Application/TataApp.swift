import SwiftUI
import Supabase

enum Destination: String, CaseIterable {
    case films = "Films"
    case gallery = "Gallery"
    case studio = "Studio"
    case inbox = "Inbox"
    case profile = "Profile"
}

enum Page: Hashable {
    case art(Artwork)
    case artist(String)
    case connections(String, RelationshipList)
    case discover(String)
    case newCanvas, publish
    case chat(String)
    case compose, editProfile, wallet

    var showsTabs: Bool {
        switch self {
        case .discover: return true
        default: return false
        }
    }
}

@MainActor
final class Navigation: ObservableObject {
    enum ModerationReceipt: String, Identifiable {
        case reported = "Report submitted"
        case blocked = "Artist blocked"
        var id: Self { self }
    }
    @Published var moderationReceipt: ModerationReceipt?
    @Published var tab: Destination = .gallery
    @Published var path: [Page] = []
    @Published var filmID: String?
    @Published var portfolioSection: PortfolioSection = .works

    func open(_ page: Page) { path.append(page) }
    func back() { if !path.isEmpty { path.removeLast() } }
    func select(_ value: Destination) {
        path.removeAll()
        tab = value
    }
}

@main
struct TataApp: App {
    private enum Entry: Equatable { case welcome, signIn, workspace(UUID) }

    @State private var entry = Entry.welcome
    @StateObject private var wallet = DiamondWallet()
    @State private var savedUser: User?
    @State private var registeredAccount: UUID?
    var body: some Scene {
        WindowGroup {
            Group {
                switch entry {
                case .welcome:
                    WelcomeView {
                        savedUser = CommunityService.client.auth.currentUser
                        entry = .signIn
                    }
                case .signIn:
                    AccountEntryView(savedUser: savedUser, back: { entry = .welcome }, enter: enterWorkspace)
                case .workspace(let account):
                    AccountWorkspace(account: account).id(account)
                        .overlay(alignment: .top) {
                            if registeredAccount == account {
                                Label("Registration successful", systemImage: "checkmark.circle.fill")
                                    .font(.label(16)).padding(.horizontal, 18).padding(.vertical, 12)
                                    .foregroundStyle(.white).background(Paint.blue, in: Capsule())
                                    .padding(.top, 6).allowsHitTesting(false)
                                    .task {
                                        UIAccessibility.post(notification: .announcement, argument: "Registration successful")
                                        do { try await Task.sleep(for: .seconds(3)) } catch { return }
                                        registeredAccount = nil
                                    }
                            }
                        }
                }
            }
            .environmentObject(wallet)
            .onAppear { wallet.observe() }
            .tint(Paint.blue)
            .task {
                for await _ in CommunityService.client.auth.authStateChanges {
                    let current = CommunityService.client.auth.currentSession
                    if let savedUser, current?.user.id != savedUser.id { self.savedUser = nil }
                    if case .workspace(let account) = entry,
                       current?.user.id != account || current?.user.isAnonymous != false || current?.isExpired != false {
                        registeredAccount = nil
                        entry = .welcome
                    }
                }
            }
        }
    }

    private func enterWorkspace(_ session: Session, newlyRegistered: Bool, acceptedRevision: String) throws {
        guard entry == .signIn, !session.user.isAnonymous, !session.isExpired,
              CommunityService.client.auth.currentUser?.id == session.user.id else {
            throw Notice("Your session could not be confirmed. Sign in again.")
        }
        try Agreement.recordAcceptance(account: session.user.id, revision: acceptedRevision)
        registeredAccount = newlyRegistered ? session.user.id : nil
        entry = .workspace(session.user.id)
    }
}

private struct AccountWorkspace: View {
    @EnvironmentObject private var wallet: DiamondWallet
    @StateObject private var store: PortfolioStore
    @StateObject private var route = Navigation()
    let account: UUID
    init(account: UUID) {
        self.account = account
        _store = StateObject(wrappedValue: PortfolioStore(account: account))
    }
    var body: some View {
        RootView().environmentObject(store).environmentObject(route).environmentObject(store.easel)
            .onAppear { wallet.open(account: account, folder: store.folder) }
            .onDisappear { wallet.close(account: account) }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @Environment(\.scenePhase) private var phase
    @State private var reportedLoad = false

    private var pages: some View {
        NavigationStack(path: $route.path) {
            Group {
                switch route.tab {
                case .films: FilmsView()
                case .gallery: GalleryView()
                case .studio: StudioView()
                case .inbox: InboxView()
                case .profile: ProfileView()
                }
            }.toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Page.self) { page in
                    switch page {
                    case .art(let work): ArtworkView(work: work)
                    case .artist(let id): ArtistProfileView(artistID: id)
                    case .connections(let id, let list): ConnectionsView(artistID: id, list: list)
                    case .discover(let filter): DiscoverView(initial: filter)
                    case .newCanvas: NewCanvasView()
                    case .publish: PublishView()
                    case .chat(let thread): ConversationView(thread: thread)
                    case .compose: ContactsView()
                    case .wallet: WalletView()
                    case .editProfile: EditProfileView()
                    }
                }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            pages
            if route.path.last?.showsTabs ?? true {
                tabBar.fixedSize(horizontal: false, vertical: true)
            }
        }
        .ignoresSafeArea(.keyboard, edges: route.tab == .films && route.path.isEmpty ? .bottom : [])
        .preferredColorScheme(route.tab == .films && route.path.isEmpty ? .dark : .light)
        .font(.label()).buttonStyle(.plain).tint(Paint.blue)
        .onChange(of: store.blocks.union(store.hiddenItems)) { _, _ in
            if let index = route.path.firstIndex(where: { page in
                switch page {
                case .artist(let id), .chat(let id), .connections(let id, _): return !store.visible(id, id)
                case .art(let work): return !store.visible(work.artist, work.id)
                default: return false
                }
            }) {
                route.path.removeSubrange(index...)
            }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .background && store.easel.dirty { store.perform { try store.saveDrawing() } }
        }
        .sheet(isPresented: $store.showingSettings) {
            SettingsPanel().environmentObject(store).presentationDragIndicator(.visible)
        }
        .alert(item: $route.moderationReceipt) { receipt in
            Alert(title: Text(receipt.rawValue), dismissButton: .default(Text("OK")))
        }
        .task {
            do { try await store.refreshCommunity() }
            catch is CancellationError {}
            catch { Alerts.show(error.localizedDescription) }
            if !reportedLoad, let issue = store.loadIssue {
                reportedLoad = true
                Alerts.show(issue)
            }
        }
    }

    private var tabBar: some View {
        let dark = route.tab == .films
        return VStack(spacing: 0) {
            Rule()
            HStack(spacing: 0) {
                ForEach(Destination.allCases, id: \.self) { item in
                    let selected = route.tab == item
                    let suffix = dark ? "paper" : (selected ? "active" : "ink")
                    Button {
                        if route.tab == .studio && store.easel.dirty && !store.perform({ try store.saveDrawing() }) {
                            return
                        }
                        route.select(item)
                    } label: {
                        VStack(spacing: 2) {
                            Image(item.rawValue.lowercased() + "-" + suffix).resizable().scaledToFit().frame(
                                width: 20, height: 20
                            )
                            .frame(width: 44, height: 29)
                            .background(selected ? (dark ? Color(rgb: 0x393E60) : Paint.wash) : .clear, in: Capsule())
                            Text(item.rawValue).font(.label(10.5)).fontWeight(selected ? .bold : .regular)
                        }
                        .foregroundStyle(dark ? .white : (selected ? Paint.blue : Paint.ink))
                        .frame(maxWidth: .infinity).frame(minHeight: 53).contentShape(Rectangle())
                    }.accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }.background((dark ? Paint.film : Paint.paper).ignoresSafeArea(edges: .bottom))
    }
}

private struct SettingsPanel: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var signingOut = false
    @State private var deleting = false
    @State private var deletionPassword = ""
    @State private var blockedArtists = false
    @State private var reportedContent = false
    @State private var reading: Agreement?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SheetTitle(title: "Settings")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    settingsSection("Privacy")
                    settingsLink("Blocked artists") { blockedArtists = true }
                    settingsLink("Reported content") { reportedContent = true }
                    settingsSection("Agreements")
                    ForEach(Agreement.allCases) { agreement in
                        settingsLink(agreement.title) { reading = agreement }
                    }
                    settingsSection("Account")
                    Pill(title: "Sign out", primary: false, enabled: !signingOut) {
                        guard !signingOut else { return }
                        signingOut = true
                        Task {
                            defer { signingOut = false }
                            do {
                                if store.easel.dirty { try store.saveDrawing() }
                                try await CommunityService.client.auth.signOut(scope: .local)
                            } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
                        }
                    }
                    Button(role: .destructive) { deleting = true } label: {
                        Text("Delete account").frame(minHeight: 44)
                    }.foregroundStyle(Paint.red)
                        .frame(maxWidth: .infinity, alignment: .center)
                }.frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(Paint.blue)
            }
        }.padding(20).padding(.top, 12).background(Paint.paper).foregroundStyle(Paint.ink)
            .disabled(signingOut)
            .interactiveDismissDisabled(signingOut)
            .sheet(isPresented: $reportedContent) { ReportedContentView() }
            .sheet(isPresented: $blockedArtists) {
                VStack(alignment: .leading, spacing: 14) {
                    SheetTitle(title: "Blocked artists")
                    if store.blocks.isEmpty { Text("No blocked artists.") }
                    List(store.blocks.sorted(), id: \.self) { target in
                        HStack {
                            Text(store.library.blockedNames?[target] ?? store.artist(target).name)
                            Spacer()
                            Button("Unblock") {
                                Task {
                                    do { try await store.setRelationship(target, blocking: true, enabled: false) }
                                    catch { Alerts.show(error.localizedDescription) }
                                }
                            }
                        }
                    }.listStyle(.plain)
                }.padding(20)
            }
            .alert("Permanently delete your account?", isPresented: $deleting) {
                SecureField("Password", text: $deletionPassword)
                Button("Cancel", role: .cancel) { deletionPassword = "" }
                Button("Delete account", role: .destructive) {
                    let password = deletionPassword
                    deletionPassword = ""
                    signingOut = true
                    Task {
                        defer { signingOut = false }
                        do {
                            try await store.service.deleteAccount(password: password)
                            do { try FileManager.default.removeItem(at: store.folder) }
                            catch { Alerts.show("Your account was deleted. Local files could not be removed.") }
                            try await CommunityService.client.auth.signOut(scope: .local)
                        } catch { Alerts.show(error.localizedDescription) }
                    }
                }.disabled(deletionPassword.isEmpty)
            } message: {
                Text("Your published work, messages, profile and drawings on this iPhone will be deleted. Enter your password to confirm.")
            }
            .sheet(item: $reading) { AgreementReader(agreement: $0) }
    }

    private func settingsLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Glyph(name: "next", size: 16)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
    }

    private func settingsSection(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.editorial(26)).accessibilityAddTraits(.isHeader)
            Rule()
        }.foregroundStyle(Paint.ink).padding(.top, 6)
    }
}
