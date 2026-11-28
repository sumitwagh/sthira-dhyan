import SwiftUI

/// Sign in / create account / signed-in status. Used in Settings and on the first onboarding screen.
struct AccountView: View {
    @Environment(Store.self) private var store
    var compact = false
    @State private var signUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var message = ""
    @State private var messageOK = false
    @State private var busy = false

    var body: some View {
        let cloud = store.cloud
        VStack(alignment: .leading, spacing: 12) {
            if let s = cloud.session {
                (Text(T("ac_signed_as") + " ") + Text(s.email).bold()).font(.ui(15))
                Text(cloud.statusLine).font(.ui(12)).foregroundStyle(Color.muted)
                HStack {
                    Button {
                        Task { await cloud.sync(loud: true) }
                    } label: {
                        if cloud.status == .busy { ProgressView() } else { Text(T("ac_sync_now")) }
                    }
                    .buttonStyle(SecondaryButton(small: true)).disabled(cloud.status == .busy)
                    Button(T("ac_out")) { cloud.signOut(); store.flash(T("ac_out_done")) }
                        .buttonStyle(.plain).font(.ui(15, .medium)).foregroundStyle(Color.sageDeep).padding(.horizontal, 8)
                }
                Text(T("ac_out_note")).font(.ui(12)).foregroundStyle(Color.muted)
            } else {
                if !compact { Text(T("ac_sub")).font(.ui(14)).foregroundStyle(Color.muted) }
                TextField(T("ac_email"), text: $email)
                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(12).background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
                SecureField(T("ac_pass"), text: $password)
                    .textContentType(signUp ? .newPassword : .password)
                    .padding(12).background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
                    .onSubmit(submit)
                if !message.isEmpty {
                    Text(message).font(.ui(14)).foregroundStyle(messageOK ? Color.sageDeep : Color.warn)
                }
                HStack(spacing: 10) {
                    Button(action: submit) {
                        if busy { ProgressView().tint(Color.onSage) } else { Text(signUp ? T("ac_signup") : T("ac_signin")) }
                    }
                    .buttonStyle(PrimaryButton(small: true)).disabled(busy)
                    Button(signUp ? T("ac_to_in") : T("ac_to_up")) { signUp.toggle(); message = "" }
                        .buttonStyle(.plain).font(.ui(14, .medium)).foregroundStyle(Color.sageDeep)
                }
                if !signUp {
                    Button(T("ac_forgot")) { forgot() }
                        .buttonStyle(.plain).font(.ui(14)).foregroundStyle(Color.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func submit() {
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.isEmpty, !password.isEmpty else { show(T("ac_need_email"), ok: false); return }
        if signUp && password.count < 6 { show(T("ac_err_weak"), ok: false); return }
        busy = true; message = ""
        Task {
            do {
                if signUp {
                    if try await store.cloud.signUp(email: e, password: password) == .confirmEmail {
                        signUp = false
                        show(T("ac_confirm"), ok: true)
                    }
                } else {
                    try await store.cloud.signIn(email: e, password: password)
                }
                password = ""
            } catch let err as CloudError {
                show(err.text, ok: false)
            } catch {
                show(T("ac_err") + " " + error.localizedDescription, ok: false)
            }
            busy = false
        }
    }

    private func forgot() {
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.isEmpty else { show(T("ac_need_email_only"), ok: false); return }
        Task {
            do { try await store.cloud.forgot(email: e); show(T("ac_forgot_sent"), ok: true) }
            catch let err as CloudError { show(err.text, ok: false) }
            catch { show(error.localizedDescription, ok: false) }
        }
    }

    private func show(_ m: String, ok: Bool) { message = m; messageOK = ok }
}
