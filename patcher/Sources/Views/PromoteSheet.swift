// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI
import UIKit

/// 1.2.0 (owner): «перед публикацией беты в открытый патчер можно изменить версию и название (пример: 2.3.0 Epic
/// Style Update)» and «можно выбрать, с каких версий начинается чендж лог (а не только по последней бете)».
/// Owner-only: the beta release is moved into the public feed with the version, name and changelog set here.
struct PromoteSheet: View {
    @EnvironmentObject var model: PatcherModel
    @Environment(\.dismiss) private var dismiss
    let release: GHRelease

    @State private var version = ""
    @State private var name = ""
    @State private var startTag = ""
    @State private var notes = ""
    /// The composed changelog (all languages) for the chosen range; `notes` starts as its Russian text.
    @State private var composed: [String: String] = [:]
    @State private var confirm = false
    /// 1.2.5: when the release goes public — now, at a date and time, or after a number of hours.
    enum When: Int { case now, date, timer }
    @State private var when: When = .now
    @State private var date = Date().addingTimeInterval(3600)
    @State private var hours = 3

    private var releaseDate: Date? {
        switch when {
        case .now: return nil
        case .date: return date
        case .timer: return Date().addingTimeInterval(Double(hours) * 3600)
        }
    }

    /// Betas this release can start its changelog from: itself and the older ones.
    private var candidates: [GHRelease] {
        guard let i = model.betaReleases.firstIndex(where: { $0.tagName == release.tagName }) else { return [release] }
        return Array(model.betaReleases[i...])
    }

    private var editedByHand: Bool { notes.trimmingCharacters(in: .whitespacesAndNewlines) != (composed["ru"] ?? "") }

    private var cleanVersion: String {
        version.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    }
    private var versionOK: Bool { cleanVersion.range(of: #"^\d+(\.\d+){0,3}$"#, options: .regularExpression) != nil }

    var body: some View {
        ZStack {
            Palette.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(T("В открытый патчер")).font(Font2.rounded(22, .bold)).foregroundColor(Palette.text)
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 26)).foregroundColor(Palette.muted)
                        }
                    }
                    .padding(.top, 20)
                    Text(T("Бета %@ станет доступна всем. Здесь можно поменять номер и название, которые увидят пользователи.", release.title))
                        .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    field(T("Версия"), text: $version, placeholder: release.baseVersion, keyboard: .numbersAndPunctuation)
                    if !cleanVersion.isEmpty && !versionOK {
                        Text(T("Только цифры и точки, например 2.3.0.")).font(Font2.rounded(12)).foregroundColor(Palette.warning)
                    } else if cleanVersion != release.baseVersion && !cleanVersion.isEmpty {
                        Text(T("Патчер впишет %@ в собранный IPA: мод покажет этот номер, по нему же проверит обновления и деактивацию.", cleanVersion))
                            .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    field(T("Название обновления"), text: $name, placeholder: "Epic Style Update", keyboard: .default)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(T("Чендж-лог начиная с версии")).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
                        Picker("", selection: $startTag) {
                            ForEach(candidates) { r in
                                Text(r.title + (model.isPublic(r) ? " · " + T("в открытом") : "")).tag(r.tagName)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.sky)
                        Text(T("В список войдут изменения всех бета-версий от выбранной до %@.", release.baseVersion))
                            .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(T("Чендж-лог")).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
                            Spacer()
                            CopyNotesButton(text: notes)
                                .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
                                .buttonStyle(.plain)
                        }
                        TextEditor(text: $notes)
                            .font(Font2.rounded(14)).foregroundColor(Palette.text)
                            .frame(minHeight: 180)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.surface2))
                        Text(translationNote)
                            .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    whenPicker

                    if let err = model.betaError {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .font(Font2.rounded(13)).foregroundColor(Palette.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button { confirm = true } label: {
                        Label(when == .now ? T("Выложить") : T("Запланировать"),
                              systemImage: when == .now ? "paperplane.fill" : "calendar.badge.clock")
                    }
                    .buttonStyle(PrimaryButtonStyle(enabled: versionOK && model.promotingTag == nil))
                    .disabled(!versionOK || model.promotingTag != nil)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            // TextEditor draws its own opaque background; the toolchain's SDK has no scrollContentBackground.
            UITextView.appearance().backgroundColor = .clear
            setUp()
        }
        .onChange(of: startTag) { _ in recompose() }
        .alert(T("Выложить в открытый патчер?"), isPresented: $confirm) {
            Button(T("Отмена"), role: .cancel) {}
            Button(when == .now ? T("Выложить") : T("Запланировать")) {
                let edit = BetaAccess.PromoteEdit(
                    version: cleanVersion,
                    name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                    notes: notesToSend)
                let at = releaseDate
                Task {
                    let ok: Bool
                    if let at { ok = await model.scheduleRelease(release, at: at, edit: edit) } else { ok = await model.promote(release, edit: edit) }
                    if ok { dismiss() }
                }
            }
        } message: {
            if let at = releaseDate {
                Text(T("%@ со списком изменений станет доступна всем %@. Сервер выложит её сам, патчер можно закрыть.",
                       displayTitle, Format.dateTime(at)))
            } else {
                Text(T("%@ со списком изменений станет доступна всем в MeowPatcher.", displayTitle))
            }
        }
    }

    private var whenPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(T("Когда выложить")).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            Picker("", selection: $when) {
                Text(T("Сейчас")).tag(When.now)
                Text(T("В дату")).tag(When.date)
                Text(T("Через время")).tag(When.timer)
            }
            .pickerStyle(.segmented)
            switch when {
            case .now:
                EmptyView()
            case .date:
                DatePicker(T("Дата и время"), selection: $date, in: Date().addingTimeInterval(60)...,
                           displayedComponents: [.date, .hourAndMinute])
                    .font(Font2.rounded(15)).foregroundColor(Palette.text)
                    .environment(\.locale, L10n.language.locale)
            case .timer:
                Stepper(value: $hours, in: 1...168) {
                    Text(T("Через %@ ч", String(hours))).font(Font2.rounded(15)).foregroundColor(Palette.text)
                }
            }
            if let at = releaseDate {
                Text(T("Выйдет %@. Сервер выложит сам, даже если патчер закрыт.", Format.dateTime(at)))
                    .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var displayTitle: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "MeowTok \(cleanVersion)" : "MeowTok \(cleanVersion) · \(n)"
    }

    /// Russian as typed; the translations only if the text is still the composed one (else they'd say something else).
    private var notesToSend: [String: String] {
        let ru = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if editedByHand { return ru.isEmpty ? [:] : ["ru": ru] }
        var out = composed
        out["ru"] = ru
        return out.filter { !$0.value.isEmpty }
    }

    private var translationNote: String {
        if editedByHand { return T("Текст изменён вручную. Сервер переведёт строки по словарю переводов; новые строки сначала покажутся по-русски, пока их не переведут.") }
        let langs = composed.keys.filter { $0 != "ru" }.sorted()
        return langs.isEmpty
            ? T("Перевода у этих версий нет — пользователи увидят чендж-лог по-русски.")
            : T("Переводы (%@) уйдут вместе с текстом: патчер покажет чендж-лог на языке пользователя.", langs.joined(separator: ", "))
    }

    private func setUp() {
        // 1.2.5: the public feed counts on its own (3.0 → 3.1 even after betas 3.1…3.4).
        version = model.scheduled(release) == nil ? (model.nextPublicVersion ?? release.baseVersion) : release.baseVersion
        // «MeowTok 2.1.3 · Glow Up Update» → «Glow Up Update»
        name = release.updateName ?? release.name.flatMap { n in n.range(of: " · ").map { String(n[$0.upperBound...]) } } ?? ""
        // Default start: the oldest beta not yet public — everything since the last public release.
        let unpublished = candidates.filter { !model.isPublic($0) }
        startTag = unpublished.last?.tagName ?? release.tagName
        recompose()
    }

    private func recompose() {
        guard let start = candidates.first(where: { $0.tagName == startTag }) else { return }
        composed = model.composeNotes(model.betaRange(from: start, to: release))
        notes = composed["ru"] ?? ""
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Font2.rounded(12, .semibold)).foregroundColor(Palette.muted)
            TextField(placeholder, text: text)
                .font(Font2.rounded(16)).foregroundColor(Palette.text)
                .keyboardType(keyboard)
                .disableAutocorrection(true)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.surface2))
        }
    }
}
