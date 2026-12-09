// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI

struct LibraryView: View {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var engine = MeowPatcherEngine.shared
    @State private var shareItem: BuiltIPAItem?

    var body: some View {
        NavigationView {
            ZStack {
                MeowPalette.bgGradient.ignoresSafeArea()
                if engine.library.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 44))
                            .foregroundColor(MeowPalette.textSecondary)
                        Text(L("Пока нет собранных IPA"))
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(MeowPalette.textPrimary)
                        Text(L("Собранные файлы появятся здесь и в приложении «Файлы» → MeowPatcher."))
                            .font(.system(size: 13))
                            .foregroundColor(MeowPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 36)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(engine.library) { item in
                                HStack(spacing: 12) {
                                    Image(systemName: "app.gift.fill")
                                        .font(.system(size: 24))
                                        .foregroundColor(MeowPalette.accent)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.name)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(MeowPalette.textPrimary)
                                            .lineLimit(1)
                                        Text(ByteCountFormatter.string(fromByteCount: item.sizeBytes, countStyle: .file))
                                            .font(.system(size: 12))
                                            .foregroundColor(MeowPalette.textSecondary)
                                    }
                                    Spacer()
                                    Button {
                                        shareItem = item
                                    } label: {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundColor(MeowPalette.accent)
                                            .padding(8)
                                            .background(Circle().fill(MeowPalette.accent.opacity(0.14)))
                                    }
                                    Button {
                                        engine.deleteBuiltIPA(item)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(MeowPalette.danger)
                                            .padding(8)
                                            .background(Circle().fill(MeowPalette.danger.opacity(0.14)))
                                    }
                                }
                                .meowCard(padding: 14)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(L("Готовые IPA"))
            .onAppear { engine.refreshLibrary() }
            .sheet(item: $shareItem) { item in
                MeowShareSheet(items: [item.url])
            }
        }
        .navigationViewStyle(.stack)
    }
}
