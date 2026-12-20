import SwiftUI
import ClerkKit

/// Email verification stays entirely in Clerk; Firebase is backend infrastructure.
struct AccountVerificationView: View {
    @Environment(AppStore.self) private var store
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var emailCode = ""
    @State private var emailSent = false
    @State private var emailConfirmed = false
    @State private var emailOwner: String?
    @State private var resendAt = Date.distantPast
    private var address: EmailAddress? { ClerkBridge.instance?.user?.primaryEmailAddress }
    private var previewCode: Bool {
        #if DEBUG
        store.isScreenshotPreview && GalleryFixture.page == "email-code"
        #else
        false
        #endif
    }
    private var verified: Bool {
        emailConfirmed || address?.verification?.status == .verified || (store.isScreenshotPreview && !previewCode)
    }
    var body: some View {
        AppForm {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: verified ? "checkmark.shield.fill" : "envelope")
                    .font(.system(size: 32)).foregroundStyle(Theme.blue)
                    .frame(width: 72, height: 72).background(Theme.accentSurface, in: RoundedRectangle(cornerRadius: 23))
                Text(verified ? "Hesabın güvende." : "Son bir küçük adım.").font(.title.bold())
                Text(verified ? "E-posta adresin doğrulandı. Öğrenmeye hazırsın." : "Sana ait olduğunu doğrulamak için e-posta adresine bir kod gönderelim.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            AppSection("E-posta adresin") {
                HStack(spacing: 12) {
                    Image(systemName: "envelope").foregroundStyle(Theme.blue)
                    Text(address?.emailAddress ?? (store.isScreenshotPreview ? "zeynep@example.com" : "Clerk hesabındaki e-posta"))
                        .font(.subheadline.weight(.semibold)).textSelection(.enabled)
                    Spacer(minLength: 4)
                    if verified { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.blue) }
                }.padding(.vertical, 6)
                if verified {
                    Text("Doğrulandı").font(.caption.weight(.semibold)).foregroundStyle(Theme.blue)
                } else {
                    if emailSent || previewCode {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("E-posta kodu").font(.caption.weight(.semibold))
                            TextField("6 haneli kod", text: $emailCode).keyboardType(.numberPad).textContentType(.oneTimeCode)
                                .font(.title2.monospacedDigit())
                                .onChange(of: emailCode) { _, value in emailCode = String(value.filter(\.isNumber).prefix(6)) }
                        }
                        PrimaryButton(title: busy ? "Doğrulanıyor…" : "E-postamı doğrula", icon: "checkmark") { Task { await confirmEmail() } }
                            .disabled(busy || emailCode.count != 6 || store.isScreenshotPreview)
                    }
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let remaining = max(0, Int(ceil(resendAt.timeIntervalSince(context.date))))
                        Button { Task { await sendEmail() } } label: {
                            HStack {
                                if busy { AppProgress() }
                                Text(remaining > 0 ? "\(remaining) sn sonra yeniden gönder" : (emailSent || previewCode ? "Kodu yeniden gönder" : "Doğrulama kodu gönder"))
                                    .font(.subheadline.weight(.semibold))
                                Spacer(); Image(systemName: "arrow.up.right")
                            }.padding(.vertical, 12)
                        }.disabled(busy || remaining > 0 || store.isScreenshotPreview || address == nil)
                    }
                }
            }
            AppSection("Tek hesap. Sana ait.") {
                Label("Giriş ve e-posta doğrulaman Clerk ile korunur.", systemImage: "lock.shield").font(.subheadline)
                Text("Telefon numarası gerekmez. Şifreni veya doğrulama kodunu kimseyle paylaşma.").font(.subheadline).foregroundStyle(.secondary)
            }
            if let notice { Label(notice, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(Theme.blue).accessibilityAddTraits(.updatesFrequently) }
            if let error {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Tamamlayamadık", systemImage: "exclamationmark.circle").font(.headline)
                    Text(error).font(.subheadline)
                }.foregroundStyle(.red).padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
            }
            Text("E-posta adresin diğer öğrencilere gösterilmez. Doğrulama kodları doğrudan Clerk tarafından gönderilir.")
                .font(.caption).foregroundStyle(.secondary).layoutAuditID("last.verification")
        }
        .navigationTitle("Hesap doğrulama").navigationBarTitleDisplayMode(.inline)
    }
    @MainActor private func sendEmail() async {
        guard !busy, !store.isScreenshotPreview, Date() >= resendAt, let address, let owner = ClerkBridge.userID else { return }
        busy = true; error = nil; notice = nil; defer { busy = false }
        do {
            try await address.sendCode()
            guard ClerkBridge.userID == owner else { throw CancellationError() }
            emailOwner = owner; emailSent = true; resendAt = Date().addingTimeInterval(30)
            notice = "Kodunu gönderdik. Gelen kutuna bir göz at."
        } catch { self.error = error.localizedDescription }
    }
    @MainActor private func confirmEmail() async {
        guard !busy, !store.isScreenshotPreview, emailCode.count == 6, let address,
              let owner = emailOwner, owner == ClerkBridge.userID else { return }
        busy = true; error = nil; defer { busy = false }
        do {
            let result = try await address.verifyCode(emailCode)
            guard owner == ClerkBridge.userID else { throw CancellationError() }
            emailConfirmed = result.verification?.status == .verified
            if emailConfirmed { emailCode = ""; notice = "E-posta adresin doğrulandı. Hazırsın." }
        } catch { self.error = error.localizedDescription }
    }
}
