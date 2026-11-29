// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI

struct SigningView: View {
    @EnvironmentObject var model: PatcherModel
    @State private var password = ""
    @State private var error: String?
    @State private var confirmDelete = false
    @State private var replacing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let id = model.identity, !replacing {
                    identityCard(id)
                } else {
                    importCard
                }
                privacyNote
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: model.identity)
        }
        .onChange(of: model.pendingP12) { f in if f != nil { error = nil; replacing = model.identity != nil } }
        .onChange(of: model.pendingProvision) { f in if f != nil { error = nil; replacing = model.identity != nil } }
        .confirmationDialog(T("Удалить сертификат с этого iPhone?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(T("Удалить"), role: .destructive) { model.removeCertificate() }
        }
    }

    private func identityCard(_ id: SigningIdentity) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "checkmark.seal.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(id.provision.teamName).font(Font2.rounded(18, .semibold)).foregroundColor(Palette.text)
                    Text(id.certificateName).font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(2)
                }
            }
            VStack(spacing: 0) {
                info(T("Команда"), id.provision.teamID)
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
                info("App ID", id.provision.appID)
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
                info(T("Профиль"), id.provision.name)
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
                info(T("Действует до"), Format.date(id.provision.expires),
                     tint: id.daysLeft < 7 ? Palette.warning : Palette.success)
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
                info(T("Устройства"), id.provision.deviceCount.map(String.init) ?? T("все (enterprise)"))
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
                info(T("Тип"), id.provision.isDevelopment ? "Development" : "Distribution")
            }
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Palette.surface2)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.accent.opacity(0.16), lineWidth: 1))
            )
            HStack {
                Button(T("Заменить")) {
                    Haptics.tap()
                    withAnimation(.spring()) { replacing = true }
                }
                .buttonStyle(SecondaryButtonStyle())
                Button(T("Удалить")) { confirmDelete = true }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.danger))
            }
        }
        .card()
    }

    private func info(_ k: String, _ v: String, tint: Color? = nil) -> some View {
        HStack {
            Text(k).font(Font2.rounded(14)).foregroundColor(Palette.muted)
            Spacer()
            Text(v).font(Font2.rounded(14, .medium)).foregroundColor(tint ?? Palette.text)
                .lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("Импорт сертификата")).font(Font2.rounded(18, .semibold)).foregroundColor(Palette.text)
            pickRow(icon: "doc.badge.ellipsis", title: model.pendingP12?.name ?? T("Файл .p12"), done: model.pendingP12 != nil) { model.requestImport(.p12) }
            HStack(spacing: 12) {
                SquircleIcon(systemName: "lock.fill", size: 34)
                SecureField(T("Пароль от .p12 (если есть)"), text: $password)
                    .font(Font2.rounded(15.5))
                    .foregroundColor(Palette.text)
                    .textContentType(.password)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.surface2)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.accent.opacity(0.22), lineWidth: 1))
            )
            pickRow(icon: "doc.text.fill", title: model.pendingProvision?.name ?? T("Профиль .mobileprovision"), done: model.pendingProvision != nil) { model.requestImport(.provision) }

            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(Font2.rounded(14)).foregroundColor(Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            Button(T("Проверить и сохранить"), action: save)
                .buttonStyle(PrimaryButtonStyle(enabled: model.pendingP12 != nil && model.pendingProvision != nil))
                .disabled(model.pendingP12 == nil || model.pendingProvision == nil)
            if replacing {
                Button(T("Отмена")) { withAnimation(.spring()) { replacing = false; error = nil } }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
        }
        .card()
    }

    private func pickRow(icon: String, title: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 12) {
                SparkIcon(systemName: icon, size: 34)
                Text(title).font(Font2.rounded(16)).foregroundColor(done ? Palette.text : Palette.muted).lineLimit(1)
                Spacer()
                Image(systemName: done ? "checkmark.circle.fill" : "plus.circle")
                    .foregroundColor(done ? Palette.success : Palette.sky)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface2))
        }
        .buttonStyle(.plain)
    }

    private var privacyNote: some View {
        Label(T("Сертификат, ключ и пароль хранятся только в Keychain этого iPhone и никуда не отправляются."),
              systemImage: "hand.raised.fill")
            .font(Font2.rounded(13)).foregroundColor(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .card(fill: Palette.surface.opacity(0.6))
    }

    private func save() {
        guard let p12 = model.pendingP12, let provision = model.pendingProvision else { return }
        do {
            try model.importCertificate(p12: p12.data, password: password, provision: provision.data)
            withAnimation(.spring()) {
                model.pendingP12 = nil
                model.pendingProvision = nil
                password = ""
                error = nil
                replacing = false
            }
        } catch {
            Haptics.error()
            withAnimation(.spring()) { self.error = error.localizedDescription }
        }
    }
}
