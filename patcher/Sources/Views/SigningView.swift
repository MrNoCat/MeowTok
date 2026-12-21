// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI

struct SigningView: View {
    @EnvironmentObject var model: PatcherModel
    @State private var password = ""
    @State private var showPassword = false
    @State private var p12Probe: CertificateStore.P12Probe?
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
        .onAppear {
            if model.pendingP12 != nil || model.pendingProvision != nil {
                error = nil
                replacing = model.identity != nil
            }
            refreshProbe()
        }
        .onChange(of: model.pendingP12) { f in
            if f != nil { error = nil; replacing = model.identity != nil }
            refreshProbe()
        }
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
                info("App ID", id.provision.appID)
                info(T("Профиль"), id.provision.name)
                info(T("Действует до"), Format.date(id.provision.expires),
                     tint: id.daysLeft < 7 ? Palette.warning : Palette.success)
                info(T("Устройства"), id.provision.deviceCount.map(String.init) ?? T("все (enterprise)"))
                info(T("Тип"), id.provision.isDevelopment ? "Development" : "Distribution", divider: false)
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

    private func info(_ k: String, _ v: String, tint: Color? = nil, divider: Bool = true) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(k).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                Spacer()
                Text(v).font(Font2.rounded(14, .medium)).foregroundColor(tint ?? Palette.text)
                    .lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            if divider {
                Divider().background(Color.white.opacity(0.06)).padding(.leading, 14)
            }
        }
    }

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("Импорт сертификата")).font(Font2.rounded(18, .semibold)).foregroundColor(Palette.text)
            pickRow(icon: "doc.badge.ellipsis", title: model.pendingP12?.name ?? T("Файл .p12"), done: model.pendingP12 != nil) { model.requestImport(.p12) }
            if case .needsPassword = p12Probe {
                HStack(spacing: 12) {
                    SquircleIcon(systemName: "lock.fill", size: 34)
                    Group {
                        if showPassword {
                            TextField(T("Пароль от .p12 (если есть)"), text: $password)
                        } else {
                            SecureField(T("Пароль от .p12 (если есть)"), text: $password)
                        }
                    }
                    .font(Font2.rounded(15.5))
                    .foregroundColor(Palette.text)
                    .disableAutocorrection(true)
                    .textInputAutocapitalization(.never)
                    Button {
                        Haptics.selection()
                        showPassword.toggle()
                    } label: {
                        Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Palette.muted)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Palette.surface2)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Palette.accent.opacity(0.22), lineWidth: 1))
                )
                .transition(.opacity)
            }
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
                Button(T("Отмена")) {
                    withAnimation(.spring()) {
                        model.pendingP12 = nil
                        model.pendingProvision = nil
                        password = ""
                        showPassword = false
                        p12Probe = nil
                        replacing = false
                        error = nil
                    }
                }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
        }
        .card()
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: p12Probe)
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

    private func refreshProbe() {
        guard let p12 = model.pendingP12 else {
            p12Probe = nil
            password = ""
            showPassword = false
            return
        }
        let res = CertificateStore.probeP12(p12.data)
        p12Probe = res
        switch res {
        case .unlocked:
            password = ""
            showPassword = false
            error = nil
        case .needsPassword:
            error = nil
        case .invalid(let why):
            password = ""
            error = SigningError.badP12(why).localizedDescription
        }
    }

    private func save() {
        guard let p12 = model.pendingP12, let provision = model.pendingProvision else { return }
        let pw: String
        if case .unlocked = p12Probe { pw = "" } else { pw = password }
        do {
            try model.importCertificate(p12: p12.data, password: pw, provision: provision.data)
            withAnimation(.spring()) {
                model.pendingP12 = nil
                model.pendingProvision = nil
                p12Probe = nil
                password = ""
                showPassword = false
                error = nil
                replacing = false
            }
        } catch {
            Haptics.error()
            withAnimation(.spring()) { self.error = error.localizedDescription }
        }
    }
}
