import SwiftUI
import PhotosUI

struct InboxView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var search = ""
    @Environment(\.scenePhase) private var phase
    @State private var refreshing = false
    @State private var markingRead: Set<String> = []
    private func matches(_ text: String) -> Bool { search.isEmpty || text.localizedCaseInsensitiveContains(search) }
    private typealias Preview = (text: String, date: Date)

    var body: some View {
        let messages = store.library.messages.filter { store.visible($0.author, $0.receipt ?? $0.id.uuidString) }
        let latest = previews(for: messages)
        let matchingThreads = Set(messages.filter { matches($0.body) }.map(\.thread))
        let contacts = store.contacts.filter { artist in
            let recent = latest[artist.id]
            return (!store.service.available || recent != nil)
                && store.inboxPreference(for: artist.id).includes(latest: recent?.date)
                && (matches(artist.name) || matches("@" + artist.handle) || matches(recent?.text ?? "")
                    || matchingThreads.contains(artist.id))
        }.sorted { lhs, rhs in
            let leftPinned = store.inboxPreference(for: lhs.id).isPinned
            let rightPinned = store.inboxPreference(for: rhs.id).isPinned
            if leftPinned != rightPinned { return leftPinned }
            let leftDate = latest[lhs.id]?.date ?? .distantPast
            let rightDate = latest[rhs.id]?.date ?? .distantPast
            return leftDate == rightDate ? lhs.id < rhs.id : leftDate > rightDate
        }
        return List {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 2) {
                    HStack {
                        Text("Inbox").font(.editorial(53))
                        Spacer()
                        IconButton(icon: "plus", label: "New message") { route.open(.compose) }
                    }
                    Rule(dark: true)
                }
                SearchBox(hint: "Search conversations", text: $search)
                Text("Conversations").font(.editorial(27)).padding(.top, 5)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 8, trailing: 20))
            .listRowSeparator(.hidden).listRowBackground(Paint.paper)
            if contacts.isEmpty {
                EmptyNote(title: "No matching conversations.")
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    .listRowSeparator(.hidden).listRowBackground(Paint.paper)
            }
            ForEach(contacts) { artist in
                conversationRow(artist, preview: latest[artist.id])
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    .listRowSeparator(.hidden).listRowBackground(Paint.paper)
            }
        }.listStyle(.plain).buttonStyle(.automatic).scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively).paperPage()
            .task { await refreshInbox() }
            .task(id: phase) {
                if phase == .active { await store.service.observeMessages { await refreshInbox() } }
            }
            .refreshable { await refreshInbox() }
    }

    private func conversationRow(_ artist: Artist, preview: Preview?) -> some View {
        let thread = artist.id
        let preference = store.inboxPreference(for: thread)
        let count = store.unread[thread] ?? 0
        let isUnread = preference.isMarkedUnread || count > 0
        return ContactRow(artist: artist, subtitle: preview?.text ?? "Start a conversation", time: preview?.date,
                          unread: count, markedUnread: preference.isMarkedUnread, pinned: preference.isPinned) {
            route.open(.chat(thread))
        }
        .foregroundStyle(Paint.ink)
        .accessibilityIdentifier("inbox.thread." + thread)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Delete", role: .destructive) {
                store.perform {
                    try store.updateInboxPreference(thread) {
                        $0 = InboxPreference(hiddenThrough: preview?.date ?? .distantPast)
                    }
                }
            }.tint(Paint.red)
            Button(isUnread ? "Mark as read" : "Mark as unread") {
                if isUnread {
                    guard markingRead.insert(thread).inserted else { return }
                    Task { @MainActor in
                        defer { markingRead.remove(thread) }
                        do { try await store.markInboxRead(thread) }
                        catch { Alerts.show(error.localizedDescription) }
                    }
                } else {
                    store.perform { try store.updateInboxPreference(thread) { $0.isMarkedUnread = true } }
                }
            }.tint(Paint.blue).disabled(markingRead.contains(thread))
            Button(preference.isPinned ? "Unpin" : "Pin") {
                store.perform { try store.updateInboxPreference(thread) { $0.isPinned.toggle() } }
            }.tint(Paint.secondary)
        }
    }

    private func refreshInbox() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do { try await store.refreshInbox() }
        catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
    }

    private func previews(for messages: [ChatEntry]) -> [String: Preview] {
        var latest: [String: Preview] = [:]
        for entry in messages where entry.time >= (latest[entry.thread]?.date ?? .distantPast) {
            latest[entry.thread] = (preview(entry), entry.time)
        }
        for (thread, remote) in store.messagePreviews where store.visible(remote.author, remote.id)
            && remote.created_at >= (latest[thread]?.date ?? .distantPast) {
            latest[thread] = (remote.text, remote.created_at)
        }
        return latest
    }

    private func preview(_ entry: ChatEntry) -> String {
        (entry.status == .unsent ? "Unsent · " : "")
            + (entry.body.isEmpty ? entry.attachment?.title ?? "Artwork" : entry.body)
    }

}

struct ContactRow: View {
    let artist: Artist
    let subtitle: String
    var time: Date?
    var unread = 0
    var markedUnread = false
    var pinned = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Portrait(artist: artist, size: 48)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(artist.name).font(.label(16)).fontWeight(.medium)
                        if pinned {
                            Image(systemName: "pin.fill").font(.caption).foregroundStyle(Paint.secondary)
                                .accessibilityLabel("Pinned")
                        }
                        Spacer()
                        if let time { Text(time, style: .time).font(.meta()) }
                        if unread > 0 {
                            Text(String(unread)).font(.meta()).foregroundStyle(.white).padding(5).background(Paint.blue, in: Capsule())
                                .accessibilityLabel("\(unread) unread messages")
                        } else if markedUnread {
                            Circle().fill(Paint.blue).frame(width: 10, height: 10)
                                .accessibilityLabel("Unread")
                        }
                    }
                    Text(subtitle).font(.label(13)).foregroundStyle(Paint.secondary).lineLimit(2)
                    Rule().padding(.top, 12)
                }
            }.padding(.vertical, 4).contentShape(Rectangle())
        }
    }
}

struct ContactsView: View {
    @EnvironmentObject private var store: PortfolioStore
    @State private var search = ""
    @EnvironmentObject private var route: Navigation
    var body: some View {
        let mutualIDs = store.mutualContactIDs
        let contacts = store.contacts.filter { mutualIDs.contains($0.id) }
        let matches = contacts.filter {
            search.isEmpty || ($0.name + " @" + $0.handle).localizedCaseInsensitiveContains(search)
        }
        return VStack(spacing: 16) {
            PageHeader(title: "New message")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SearchBox(hint: "Find an artist or group", text: $search)
                    if search.isEmpty || "Sketch circle".localizedCaseInsensitiveContains(search) {
                        Button("Sketch circle") { route.open(.chat("circle")) }
                            .font(.label(16)).foregroundStyle(Paint.blue)
                            .frame(minHeight: 44)
                    }
                    Text("Mutual follows").font(.editorial(27)).padding(.top, 12)
                    ForEach(matches) { artist in
                        ContactRow(artist: artist, subtitle: "@" + artist.handle) { route.open(.chat(artist.id)) }
                    }
                    if matches.isEmpty { EmptyNote(title: contacts.isEmpty ? "Follow each other to start a conversation." : "No matching artists.") }
                }.padding(.horizontal, 20)
            }.scrollDismissesKeyboard(.interactively)
        }.paperPage()
            .task { await refreshContacts() }
            .refreshable { await refreshContacts() }
    }

    private func refreshContacts() async {
        do { try await store.refreshMessageContacts() }
        catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
    }
}

private struct MessageFrames: PreferenceKey {
    static var defaultValue: [String:CGRect] { [:] }
    static func reduce(value: inout [String:CGRect], nextValue: () -> [String:CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct ConversationPosition: Equatable {
    let lastID: UUID?
    let nearEnd: Bool
    let viewportHeight: CGFloat
}

private struct ConversationPositionKey: PreferenceKey {
    static var defaultValue: ConversationPosition? { nil }
    static func reduce(value: inout ConversationPosition?, nextValue: () -> ConversationPosition?) {
        value = nextValue() ?? value
    }
}

struct ConversationView: View {
    let thread: String
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var previousPosition: ConversationPosition?
    @State private var choosing = false
    @State private var pickingPhoto = false
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var displayedPhoto: Artwork?
    @State private var call: ChatCallMode?
    private var coversMessages: Bool {
        members || choosing || pickingPhoto || call != nil || displayedPhoto != nil
    }
    @FocusState private var typing: Bool
    @State private var members = false
    @State private var peerReadAt: Date?
    @State private var visibleReceipt: String?
    @State private var refreshing = false
    @State private var acknowledgedDate: Date?
    @Environment(\.scenePhase) private var phase
    private var group: Bool { thread == "circle" }
    private var canSend: Bool { store.canSend(to: thread) }
    private var name: String { group ? "Sketch circle" : store.artist(thread).name }
    private var visibleMembers: [Artist] { store.directory.filter { store.visible($0.id, $0.id) } }
    private var entries: [ChatEntry] {
        store.library.messages.filter { $0.thread == thread && store.visible($0.author, $0.receipt ?? $0.id.uuidString) }.sorted { $0.time < $1.time }
    }
    private var draft: MessageDraft? { store.messageDrafts[thread] }
    private var draftText: Binding<String> {
        Binding(get: { draft?.text ?? "" }, set: { text in
            store.perform { try store.editMessageDraft(thread) { $0.text = text } }
        })
    }
    private var trimmed: String { (draft?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let messages = entries
        return VStack(spacing: 8) {
            HStack {
                IconButton(icon: "back", label: "Back") { route.back() }
                if group {
                    ArtImage(asset: "studio-light").frame(width: 42, height: 42).clipShape(Circle())
                } else {
                    Button { route.open(.artist(thread)) } label: {
                        Portrait(artist: store.artist(thread), size: 42)
                    }.accessibilityLabel("View " + name + "'s profile")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.label(17)).bold()
                    Text(group ? "\(visibleMembers.count) artists" : "@" + store.artist(thread).handle).font(.label(12)).foregroundStyle(
                        Paint.secondary)
                }
                Spacer()
                if group { Button("Members") { members = true } }
                else { CommunityMenu(kind: "artist", subject: thread, author: thread) }
            }.padding(.horizontal, 12)
            Rule(dark: true).padding(.horizontal, 20)
            GeometryReader { viewport in
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 18) {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, entry in
                            if index == 0 || (messages[index - 1].status == .archive) != (entry.status == .archive) {
                                Text(entry.status == .archive ? "STUDIO ARCHIVE" : "MESSAGES").font(.meta())
                                    .foregroundStyle(Paint.secondary)
                            }
                            bubble(entry).id(entry.id).background {
                                if entry.hasServerTime == true, let receipt = entry.receipt {
                                    GeometryReader { bounds in
                                        Color.clear.preference(key: MessageFrames.self, value: [receipt: bounds.frame(in: .named("messages"))])
                                    }
                                }
                            }
                        }
                        Color.clear.frame(height: 1).id("end")
                    }.padding(.horizontal, 20).padding(.vertical, 8)
                    .background {
                        GeometryReader { bounds in
                            Color.clear.preference(key: ConversationPositionKey.self, value: ConversationPosition(
                                lastID: messages.last?.id,
                                nearEnd: bounds.frame(in: .named("messages")).maxY <= viewport.size.height + 44,
                                viewportHeight: viewport.size.height))
                        }
                    }
                }
                .coordinateSpace(name: "messages")
                .onPreferenceChange(MessageFrames.self) { frames in
                    let screen = CGRect(origin: .zero, size: viewport.size)
                    visibleReceipt = messages.last(where: { entry in
                        guard let receipt = entry.receipt, let frame = frames[receipt] else { return false }
                        return screen.intersection(frame).height >= min(30, frame.height)
                    })?.receipt
                }
                .scrollDismissesKeyboard(.interactively)
                .onPreferenceChange(ConversationPositionKey.self) { position in
                    guard let position else { return }
                    let old = previousPosition
                    previousPosition = position
                    guard let last = messages.last else { return }
                    if let old {
                        if old.nearEnd && (old.lastID != position.lastID || old.viewportHeight > position.viewportHeight) {
                            reader.scrollTo("end", anchor: .bottom)
                        }
                    } else if last.status != .archive {
                        reader.scrollTo("end", anchor: .bottom)
                    }
                }
                .refreshable { await refresh() }
            }
            }
            .task(id: phase == .active && !coversMessages ? visibleReceipt : nil) {
                guard phase == .active, !coversMessages, let receipt = visibleReceipt,
                      let entry = entries.first(where: { $0.receipt == receipt }), entry.time > (acknowledgedDate ?? .distantPast) else { return }
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    try await store.readThread(thread, message: receipt)
                    acknowledgedDate = max(acknowledgedDate ?? .distantPast, entry.time)
                } catch is CancellationError {} catch { if !Task.isCancelled { Alerts.show(error.localizedDescription) } }
            }
            VStack(alignment: .leading, spacing: 6) {
                Rule()
                if canSend {
                    composer
                } else {
                    Text(DirectMessageRestriction.mutualFollowRequired.localizedDescription)
                        .font(.label(14)).foregroundStyle(Paint.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
            }.padding(.horizontal, 16).padding(.bottom, 6)
        }.paperPage()
            .onChange(of: canSend) { _, allowed in
                if !allowed {
                    typing = false
                    choosing = false
                    pickingPhoto = false
                    selectedPhoto = nil
                    call = nil
                }
            }
            .task(id: phase == .active ? thread : nil) {
                if phase == .active { await store.service.observeMessages { await refresh() } }
            }
            .task(id: thread) {
                store.perform { try store.updateInboxPreference(thread) { $0.isMarkedUnread = false } }
                await refresh()
                while store.service.available && !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(12)) } catch { break }
                    if !Task.isCancelled && UIApplication.shared.applicationState == .active { await refresh() }
                }
            }
            .sheet(isPresented: $members) {
                VStack(alignment: .leading) {
                    SheetTitle(title: "Sketch circle")
                    List(visibleMembers) { artist in
                        Button { members = false; route.open(.artist(artist.id)) } label: {
                            Label { Text(artist.name) } icon: { Portrait(artist: artist, size: 32) }
                        }
                    }.listStyle(.plain)
                }.padding()
            }
            .photosPicker(isPresented: $pickingPhoto, selection: $selectedPhoto, matching: .images)
            .task(id: selectedPhoto) {
                guard let item = selectedPhoto else { return }
                let owner = store.library.profile.id
                do {
                    guard let photo = try await item.loadTransferable(type: ChatPhoto.self) else {
                        throw ChatPhoto.importError
                    }
                    try Task.checkCancellation()
                    guard selectedPhoto == item, canSend, owner == store.library.profile.id else { return }
                    try store.editMessageDraft(thread) { $0.attachment = photo.attachment(owner: owner) }
                } catch {
                    if !Task.isCancelled { Alerts.show(error.localizedDescription) }
                }
                if selectedPhoto == item { selectedPhoto = nil }
            }
            .fullScreenCover(item: $call) { mode in
                ChatCallScreen(mode: mode)
            }
            .fullScreenCover(item: $displayedPhoto) { photo in
                if store.visible(photo.artist, photo.id), let bytes = photo.preview {
                    ChatPhotoView(data: bytes)
                } else {
                    Button("Close") { displayedPhoto = nil }
                }
            }
    }

    @ViewBuilder
    private var composer: some View {
        if let attachment = draft?.attachment {
            HStack {
                ArtImage(asset: attachment.image, data: attachment.preview).frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(attachment.title)
                Spacer()
                IconButton(icon: "close", label: "Remove attachment", circle: false) {
                    store.perform { try store.editMessageDraft(thread) { $0.attachment = nil } }
                }
            }
        }
        if !store.service.available {
            Button("Sign in for community messaging") { store.showingSettings = true }.foregroundStyle(Paint.blue)
            Text("Messages here stay on this iPhone.").font(.label(12)).foregroundStyle(
                Paint.secondary)
        }
        HStack(spacing: 5) {
            IconButton(icon: choosing ? "close" : "plus", label: "Chat actions") {
                typing = false
                choosing.toggle()
            }
            TextField(
                group
                    ? "Message Sketch circle…" : "Message \(name.components(separatedBy: " ").first ?? name)…",
                text: draftText, axis: .vertical
            )
            .lineLimit(1...4).focused($typing).padding(.horizontal, 14).padding(.vertical, 12)
            .accessibilityIdentifier("chat.composer")
            .background(Paint.white, in: RoundedRectangle(cornerRadius: 21))
            .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(Paint.rule) }
            IconButton(
                icon: "send", label: store.service.available ? "Send message" : "Keep unsent message",
                circle: false, color: .white, fill: Paint.blue
            ) { submit() }
            .disabled((trimmed.isEmpty && draft?.attachment == nil) || selectedPhoto != nil)
        }
        if selectedPhoto != nil {
            ProgressView().accessibilityLabel("Loading photo")
        }
        if choosing {
            HStack(alignment: .top, spacing: 8) {
                chatAction("Photo", icon: "photo") { pickingPhoto = true }
                chatAction(ChatCallMode.voice.rawValue, icon: "mic.fill") { call = .voice }
                chatAction(ChatCallMode.video.rawValue, icon: "video.fill") { call = .video }
            }
            .padding(.vertical, 8)
        }
    }

    private func chatAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            guard canSend else { return }
            choosing = false
            action()
        } label: {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.title3)
                    .frame(width: 48, height: 44)
                    .background(Paint.wash, in: RoundedRectangle(cornerRadius: 13))
                Text(title).font(.label(13))
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(Paint.blue)
    }

    private func bubble(_ entry: ChatEntry) -> some View {
        let mine = entry.author == store.library.profile.id
        return HStack(alignment: .top, spacing: 8) {
            if mine { Spacer(minLength: 38) }
            if group && !mine {
                Button { route.open(.artist(entry.author)) } label: {
                    Portrait(artist: store.artist(entry.author), size: 34)
                }.accessibilityLabel("View " + store.artist(entry.author).name + "'s profile")
            }
            VStack(alignment: .leading, spacing: 6) {
                if group && !mine { Text(store.artist(entry.author).name).font(.label(13)).bold() }
                VStack(alignment: .leading, spacing: 7) {
                    if let work = entry.attachment, store.visible(work.artist, work.id) {
                        if work.isChatPhoto, let bytes = work.preview, let image = UIImage(data: bytes) {
                            Button { displayedPhoto = work } label: {
                                Image(uiImage: image).resizable().scaledToFit()
                                    .frame(maxHeight: 300)
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                            }.accessibilityLabel("Open photo")
                        } else {
                            Button {
                                route.open(.art(work))
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    ArtImage(
                                        asset: work.image, data: work.preview,
                                        anchor: UnitPoint(x: 0.5, y: work.image == "poppy-underdrawing" ? 0.38 : 0.5)
                                    ).aspectRatio(work.image == "poppy-underdrawing" ? 229 / 183 : 1.32, contentMode: .fit)
                                        .clipShape(RoundedRectangle(cornerRadius: 6))
                                    Text(work.title).font(.label(15)).bold()
                                }
                            }.accessibilityLabel("View " + work.title)
                        }
                    }
                    if !entry.body.isEmpty { Text(entry.body).textSelection(.enabled) }
                    HStack(spacing: 6) {
                        Text(entry.time, style: .time).font(.meta(9))
                        if mine && entry.status != .archive {
                            Text(
                                entry.status == .unsent ? "Unsent" : (!group && entry.hasServerTime == true && (peerReadAt ?? .distantPast) >= entry.time ? "Read" : (entry.status == .delivered ? "Delivered" : "Sent"))
                            ).font(.meta(9))
                        }
                        if !mine, let receipt = entry.receipt { CommunityMenu(kind: "message", subject: receipt, author: entry.author) }
                        if entry.status == .unsent && store.service.available && canSend {
                            Button(store.sending.contains(entry.id) ? "Sending…" : "Retry") {
                                Task { await send(entry.id) }
                            }
                            .disabled(store.sending.contains(entry.id)).foregroundStyle(Paint.blue)
                        }
                    }.foregroundStyle(Paint.secondary)
                }.padding(11).background(
                    mine ? Paint.wash : Color(rgb: 0xEDE8DC), in: RoundedRectangle(cornerRadius: 12))
            }.frame(maxWidth: entry.attachment != nil ? 260 : nil, alignment: mine ? .trailing : .leading)
            if !mine { Spacer(minLength: 30) }
        }
    }

    private func submit() {
        guard !trimmed.isEmpty || draft?.attachment != nil else { return }
        do {
            let id = try store.enqueueMessageDraft(thread)
            if store.service.available { Task { await send(id) } }
        } catch { Alerts.show(error.localizedDescription) }
    }

    private func send(_ id: UUID) async {
        do { try await store.send(id) }
        catch let restriction as DirectMessageRestriction {
            try? await store.refreshMessageRelationship(with: thread)
            Alerts.show(restriction.localizedDescription)
        } catch { Alerts.show(error.localizedDescription) }
    }

    private func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            try await store.refresh(thread)
            guard !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            if !group, UUID(uuidString: thread) != nil {
                try await store.refreshMessageRelationship(with: thread)
                peerReadAt = try await store.service.read("rpc/tata_peer_read_at", [.init(name: "p_peer", value: thread)])
            }
        } catch {
            if !Task.isCancelled { Alerts.show(error.localizedDescription) }
        }
    }
}
