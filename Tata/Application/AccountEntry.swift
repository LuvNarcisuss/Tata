import SwiftUI
import Supabase

struct WelcomeView: View {
    let enter: () -> Void

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                ArtImage(asset: "studio-light", anchor: UnitPoint(x: 0.6, y: 0.5))
                    .accessibilityHidden(true)
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: Paint.paper.opacity(0.94), location: 0),
                                .init(color: Paint.paper.opacity(0.85), location: 0.21),
                                .init(color: Paint.paper.opacity(0.04), location: 0.57),
                                .init(color: Paint.ink.opacity(0.16), location: 1)
                            ], startPoint: .top, endPoint: .bottom)
                    }
                    .ignoresSafeArea()
                Wordmark()
                    .foregroundStyle(Paint.ink)
                    .padding(.top, geometry.size.height * 0.095)
            }
            .safeAreaInset(edge: .bottom) {
                Pill(title: "Welcome to Tata", icon: "up-right", action: enter)
                    .padding(.horizontal, 24).padding(.bottom, 12)
            }
        }
        .preferredColorScheme(.light)
    }
}

struct AccountEntryView: View {
    let savedUser: User?
    let back: () -> Void
    let enter: (Session, Bool, String) throws -> Void
    private struct Offer: Identifiable { let id: UUID; let email: String }
    @State private var offer: Offer?
    @State private var email = ""
    @State private var password = ""
    @State private var signingUp = false
    @State private var busy = false
    @State private var acceptedRevision: String?
    @State private var reading: Agreement?
    @FocusState private var focus: Field?
    private enum Field { case email, password }

    var body: some View {
        GeometryReader { safe in
            GeometryReader { page in
                ScrollView {
                    VStack(spacing: 0) {
                        cover(topInset: safe.safeAreaInsets.top)
                        form
                    }
                    .frame(minHeight: page.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .disabled(offer != nil)
        .accessibilityHidden(offer != nil)
        .overlay {
            if let offer {
                RegistrationDialog(password: password, busy: busy, cancel: { self.offer = nil }) { revised in
                    register(offer, password: revised)
                }.id(offer.id)
            }
        }
        .background(Paint.paper.ignoresSafeArea()).font(.label(16))
        .foregroundStyle(Paint.ink).buttonStyle(.plain).tint(Paint.blue)
        .preferredColorScheme(.light).interactiveDismissDisabled(busy || offer != nil)
        .sheet(item: $reading) { AgreementReader(agreement: $0) }
        .onChange(of: savedUser?.id) { _, _ in acceptedRevision = nil }
    }

    private func cover(topInset: CGFloat) -> some View {
        let minimumHeight = topInset + (focus == nil ? 110 : 64)
        return Color.clear
            .frame(minHeight: minimumHeight, maxHeight: focus == nil ? .infinity : minimumHeight)
            .overlay {
                ArtImage(asset: "studio-light", anchor: UnitPoint(x: 0.56, y: 0.52))
                    .accessibilityHidden(true)
            }
            .overlay(alignment: .topLeading) {
                IconButton(icon: "back", label: "Back", circle: false, fill: Paint.paper, action: back)
                    .disabled(busy)
                    .padding(.leading, 14).padding(.top, topInset + 10)
            }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let user = savedUser, !user.isAnonymous {
                Text("Welcome back").font(.editorial(42)).accessibilityAddTraits(.isHeader)
                Rule(dark: true)
                if let email = user.email, !email.isEmpty {
                    Text(email).font(.label(16)).foregroundStyle(Paint.secondary)
                }
                consent
                VStack(spacing: 4) {
                    Pill(title: "Continue", enabled: !busy) { resume(user.id) }
                    Button(action: switchAccount) {
                        Text("Sign in with another account").underline()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.foregroundStyle(Paint.blue)
                }
            } else {
                Text(signingUp ? "Create an account" : "Sign in").font(.editorial(42)).accessibilityAddTraits(.isHeader)
                Rule(dark: true)
                credentials
            }
        }.disabled(busy).padding(24)
    }

    @ViewBuilder private var credentials: some View {
        TextField("Email", text: $email)
            .textContentType(.emailAddress).keyboardType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .focused($focus, equals: .email).submitLabel(.next)
            .onSubmit { focus = .password }.inputBox()
        SecureField("Password", text: $password)
            .textContentType(signingUp ? .newPassword : .password).focused($focus, equals: .password)
            .submitLabel(.go).onSubmit { submit() }.inputBox()
        consent
        VStack(spacing: 4) {
            Pill(title: signingUp ? "Create account" : "Sign in", enabled: !busy, action: submit)
            Button {
                focus = nil
                password = ""
                signingUp.toggle()
            } label: {
                (Text(signingUp ? "Already have an account? " : "Don’t have an account? ")
                    + Text(signingUp ? "Sign in" : "Sign up").underline().foregroundColor(Paint.blue))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("account.switchEntryMode")
        }
    }

    private var consent: some View {
        AgreementRow(checked: acceptedRevision != nil) {
            guard let revision = Agreement.revision else {
                Alerts.show("The agreements are unavailable. Please try again later.")
                return
            }
            acceptedRevision = acceptedRevision == nil ? revision : nil
        } open: { agreement in
            focus = nil
            reading = agreement
        }
    }

    private func consentForSubmission() -> String? {
        guard let revision = acceptedRevision, revision == Agreement.revision else {
            focus = nil
            Alerts.show("Please agree to the Terms of Service and Privacy Policy to continue.")
            return nil
        }
        return revision
    }

    private func resume(_ account: UUID) {
        guard !busy, let revision = consentForSubmission() else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let session = try await CommunityService.client.auth.session
                guard session.user.id == account else { throw Notice("The saved account has changed.") }
                try enter(session, false, revision)
            } catch is CancellationError {} catch is AuthError {
                Alerts.show("Your session could not be restored. Sign in again.")
            } catch { Alerts.show(error.localizedDescription) }
        }
    }

    private func switchAccount() {
        guard !busy else { return }
        acceptedRevision = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                try await CommunityService.client.auth.signOut(scope: .local)
            } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
        }
    }

    private func submit() {
        guard !busy, let revision = consentForSubmission() else { return }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil else {
            Alerts.show("Enter a valid email address.")
            return
        }
        guard !password.isEmpty else { Alerts.show("Enter your password."); return }
        focus = nil
        busy = true
        Task {
            defer { busy = false }
            do {
                if !signingUp {
                    do {
                        let session = try await CommunityService.client.auth.signIn(email: address, password: password)
                        try enter(session, false, revision)
                        return
                    } catch let error as AuthError where error.errorCode == .invalidCredentials {
                        // A new address can also start registration from the sign-in form.
                    }
                }
                let ticket = try await AccountRegistration.offer(for: address)
                offer = Offer(id: ticket, email: address)
            } catch AccountRegistration.OfferError.existingAccount where signingUp {
                Alerts.show("Try signing in with this email, or use a different email to create an account.")
            } catch is CancellationError {} catch { Alerts.show(error.localizedDescription) }
        }
    }

    private func register(_ offer: Offer, password revised: String) {
        guard !busy, let revision = consentForSubmission() else { return }
        busy = true
        password = revised
        Task {
            defer { busy = false }
            do {
                let id = try await AccountRegistration.create(email: offer.email, password: revised, ticket: offer.id)
                let session = try await CommunityService.client.auth.signIn(email: offer.email, password: revised)
                guard session.user.id == id else { throw Notice("Your account session could not be confirmed.") }
                self.offer = nil
                try enter(session, true, revision)
            } catch is CancellationError {} catch {
                self.offer = nil
                Alerts.show(error.localizedDescription)
            }
        }
    }
}

private struct RegistrationDialog: View {
    let busy: Bool
    let cancel: () -> Void
    let confirm: (String) -> Void
    @State private var editing = false
    @State private var first: String
    @State private var repeated = ""
    @FocusState private var field: PasswordField?
    private enum PasswordField { case first, repeated }

    init(password: String, busy: Bool, cancel: @escaping () -> Void, confirm: @escaping (String) -> Void) {
        _first = State(initialValue: password)
        self.busy = busy
        self.cancel = cancel
        self.confirm = confirm
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.32).ignoresSafeArea()
                .onTapGesture { if !busy { cancel() } }
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                if editing {
                    VStack(spacing: 10) {
                        SecureField("Password", text: $first)
                            .textContentType(.newPassword).focused($field, equals: .first)
                            .submitLabel(.next).onSubmit { field = .repeated }.inputBox()
                        SecureField("Confirm password", text: $repeated)
                            .textContentType(.newPassword).focused($field, equals: .repeated)
                            .submitLabel(.go).onSubmit { submit() }.inputBox()
                    }.padding(16)
                } else {
                    Text("Register with this email and password?")
                        .font(.label(16)).multilineTextAlignment(.center).padding(.horizontal, 12).padding(.vertical, 22)
                }
                Rule()
                Button {
                    if editing { submit() } else { editing = true; field = .repeated }
                } label: {
                    Text(editing ? (busy ? "Registering…" : "Confirm") : "OK")
                        .font(.label(17)).fontWeight(.semibold).foregroundStyle(Paint.blue)
                        .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                }
            }
            .disabled(busy).frame(maxWidth: 334)
            .background(Paint.paper, in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal, 18).shadow(color: .black.opacity(0.14), radius: 18, y: 5)
            .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { if !busy { cancel() } }
        }
    }

    private func submit() {
        guard !busy else { return }
        guard !first.isEmpty, !repeated.isEmpty else { Alerts.show("Enter your password in both fields."); return }
        guard first == repeated else { Alerts.show("The passwords do not match."); return }
        guard first.count >= 6, first.utf8.count <= 72 else {
            Alerts.show("Choose a password with at least six characters and up to 72 bytes.")
            return
        }
        field = nil
        confirm(first)
    }
}
