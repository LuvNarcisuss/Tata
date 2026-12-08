import SwiftUI

struct InboxView: View {
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var search = ""
    @Environment(\.scenePhase) private var phase
    @State private var refreshing = false
    private func matches(_ text: String) -> Bool { search.isEmpty || text.localizedCaseInsensitiveContains(search) }
    private typealias Preview = (text: String, date: Date)

    var body: some View {
        let messages = store.library.messages.filter { store.visible($0.author, $0.receipt ?? $0.id.uuidString) }
        let latest = previews(for: messages)
        let matchingThreads = Set(messages.filter { matches($0.body) }.map(\.thread))
        let contacts = store.contacts.filter { artist in
            let recent = latest[artist.id]
            return (!store.service.available || recent != nil)
                && (matches(artist.name) || matches("@" + artist.handle) || matches(recent?.text ?? "")
                    || matchingThreads.contains(artist.id))
        }.sorted { (latest[$0.id]?.date ?? .distantPast) > (latest[$1.id]?.date ?? .distantPast) }
        let groupPreview = latest["circle"]?.text ?? "Community group"
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 2) {
                    HStack {
                        Text("Inbox").font(.editorial(53))
                        Spacer()
                        IconButton(icon: "new-message", label: "New message") { route.open(.compose) }
                    }
                    Rule(dark: true)
                }
                SearchBox(hint: "Search conversations", text: $search)
                if matches("Sketch circle")
                    || matches(groupPreview)
                    || matchingThreads.contains("circle")
                {
                    Text("PINNED").font(.meta()).foregroundStyle(Paint.secondary)
                    Button {
                        route.open(.chat("circle"))
                    } label: {
                        GeometryReader { area in
                            HStack(spacing: 0) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Glyph(name: "pin", size: 15)
                                        Text("Group chat").font(.label(12))
                                    }.foregroundStyle(Paint.blue)
                                    Text("Sketch circle").font(.editorial(31))
                                    Text(groupPreview + ((store.unread["circle"] ?? 0) > 0 ? " · \(store.unread["circle"] ?? 0) unread" : "")).font(.label(13)).lineLimit(2)
                                    HStack(spacing: -4) {
                                        ForEach(Array(store.directory.filter { store.visible($0.id, $0.id) }.prefix(4))) { artist in
                                            Portrait(artist: artist, size: 24).overlay { Circle().stroke(Paint.paper) }
                                        }
                                    }
                                }.padding(13).frame(maxWidth: .infinity, alignment: .leading)
                                ArtImage(asset: "studio-light", anchor: UnitPoint(x: 0.65, y: 0.5)).frame(
                                    width: area.size.width * 0.35)
                            }
                        }.frame(height: 150).background(Paint.wash).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                Text("Conversations").font(.editorial(27)).padding(.top, 5)
                if contacts.isEmpty { EmptyNote(title: "No matching conversations.") }
                ForEach(contacts) { artist in
                    ContactRow(artist: artist, subtitle: latest[artist.id]?.text ?? "Start a conversation", time: latest[artist.id]?.date, unread: store.unread[artist.id] ?? 0) {
                        route.open(.chat(artist.id))
                    }
                }
            }.padding(.horizontal, 20).padding(.bottom)
        }.scrollDismissesKeyboard(.interactively).paperPage()
            .task { await refreshInbox() }
            .task(id: phase) {
                if phase == .active { await store.service.observeMessages { await refreshInbox() } }
            }
            .refreshable { await refreshInbox() }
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
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Portrait(artist: artist, size: 48)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(artist.name).font(.label(16)).fontWeight(.medium)
                        Spacer()
                        if let time { Text(time, style: .time).font(.meta()) }
                        if unread > 0 {
                            Text(String(unread)).font(.meta()).foregroundStyle(.white).padding(5).background(Paint.blue, in: Capsule())
                                .accessibilityLabel("\(unread) unread messages")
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
                    SearchBox(hint: "Find an artist", text: $search)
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

struct ConversationView: View {
    let thread: String
    @EnvironmentObject private var store: PortfolioStore
    @EnvironmentObject private var route: Navigation
    @State private var text = ""
    @State private var attachment: Artwork?
    @State private var choosing = false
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
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 8) {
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
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            if index == 0 || (entries[index - 1].status == .archive) != (entry.status == .archive) {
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
                }
                .coordinateSpace(name: "messages")
                .onPreferenceChange(MessageFrames.self) { frames in
                    let screen = CGRect(origin: .zero, size: viewport.size)
                    visibleReceipt = entries.last(where: { entry in
                        guard let receipt = entry.receipt, let frame = frames[receipt] else { return false }
                        return screen.intersection(frame).height >= min(30, frame.height)
                    })?.receipt
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: entries.count) { _, _ in reader.scrollTo("end", anchor: .bottom) }
                .onChange(of: typing) { _, active in
                    if active { withAnimation { reader.scrollTo("end", anchor: .bottom) } }
                }
                .onAppear { if entries.last?.status != .archive { reader.scrollTo("end", anchor: .bottom) } }
                .refreshable { await refresh() }
            }
            }
            .task(id: phase == .active && !members && !choosing ? visibleReceipt : nil) {
                guard phase == .active, !members, !choosing, let receipt = visibleReceipt,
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
                if !allowed { typing = false; choosing = false }
            }
            .task(id: phase == .active ? thread : nil) {
                if phase == .active { await store.service.observeMessages { await refresh() } }
            }
            .task(id: thread) {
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
            .sheet(isPresented: $choosing) {
                AttachmentPicker { work in
                    attachment = work
                    choosing = false
                }
                .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
            }
    }

    @ViewBuilder
    private var composer: some View {
        if let attachment {
            HStack {
                ArtImage(asset: attachment.image, data: attachment.preview).frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(attachment.title)
                Spacer()
                IconButton(icon: "close", label: "Remove attachment", circle: false) { self.attachment = nil }
            }
        }
        if !store.service.available {
            Button("Sign in for community messaging") { store.showingSettings = true }.foregroundStyle(Paint.blue)
            Text("Messages here stay on this iPhone.").font(.label(12)).foregroundStyle(
                Paint.secondary)
        }
        HStack(spacing: 5) {
            IconButton(icon: "plus", label: "Attach artwork") {
                typing = false
                choosing = true
            }
            TextField(
                group
                    ? "Message Sketch circle…" : "Message \(name.components(separatedBy: " ").first ?? name)…",
                text: $text, axis: .vertical
            )
            .lineLimit(1...4).focused($typing).padding(.horizontal, 14).padding(.vertical, 12)
            .background(Paint.white, in: RoundedRectangle(cornerRadius: 21))
            .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(Paint.rule) }
            IconButton(
                icon: "send", label: store.service.available ? "Send message" : "Keep unsent message",
                circle: false, color: .white, fill: Paint.blue
            ) { submit() }
            .disabled(trimmed.isEmpty && attachment == nil)
        }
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
        guard !trimmed.isEmpty || attachment != nil else { return }
        do {
            let id = try store.holdMessage(thread: thread, body: trimmed, attachment: attachment)
            text = ""
            attachment = nil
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

struct AttachmentPicker: View {
    let choose: (Artwork) -> Void
    @EnvironmentObject private var store: PortfolioStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SheetTitle(title: "Attach artwork")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    Text("Drawings").font(.editorial(24))
                    ForEach(store.drawings) { drawing in
                        row(drawing.attachment(owner: store.library.profile.id))
                    }
                    Text("Works").font(.editorial(24))
                    ForEach(store.works) { work in row(work) }
                }
            }
        }.padding(20).padding(.top, 4).background(Paint.paper)
    }

    private func row(_ work: Artwork) -> some View {
        Button {
            choose(work)
        } label: {
            HStack {
                ArtImage(asset: work.image, data: work.preview).frame(width: 54, height: 60).clipShape(
                    RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading) {
                    Text(work.title)
                    Text(work.medium).font(.label(12)).foregroundStyle(Paint.secondary)
                }
                Spacer()
                Glyph(name: "plus", size: 16)
            }.contentShape(Rectangle())
        }
    }
}
