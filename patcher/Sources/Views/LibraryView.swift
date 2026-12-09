// MeowPatcher — © 2026 m3owmeres (@m3owmeres). GNU GPL v3.
import SwiftUI

struct LibraryView: View {
    @ObservedObject private var l10n = MeowL10n.shared
    @ObservedObject private var theme = MeowThemeStore.shared
    @ObservedObject private var engine = MeowPatcherEngine.shared
    @State private var shareItem: BuiltIPAItem?

    var body: some View {
        NavigationView {
            ZStack {
                MeowAmbientBackground()
                if engine.library.isEmpty {
                    VStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(MeowPalette.accent.opacity(0.12))
                                .frame(width: 82, height: 82)
                            Image(systemName: "shippingbox.fill")
                                .font(.system(size: 34))
                                .foregroundColor(MeowPalette.accent)
                        }
                        Text(L("Пока нет собранных IPA"))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .foregroundColor(MeowPalette.textPrimary)
                        Text(L("Собранные файлы появятся здесь и в приложении «Файлы» → MeowPatcher."))
                            .font(.system(size: 13))
                            .foregroundColor(MeowPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 38)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            ForEach(engine.library) { item in
                                HStack(spacing: 14) {
                                    MeowAppArtwork(size: 46, cornerRadius: 12)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.name)
                                            .font(.system(size: 15, weight: .bold, design: .rounded))
                                            .foregroundColor(MeowPalette.textPrimary)
                                            .lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text(ByteCountFormatter.string(fromByteCount: item.sizeBytes, countStyle: .file))
                                            Text("·")
                                            Text(L("Собрано на устройстве"))
                                        }
                                        .font(.system(size: 12))
                                        .foregroundColor(MeowPalette.textSecondary)
                                        .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        shareItem = item
                                    } label: {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(MeowPalette.accent)
                                            .padding(10)
                                            .background(Circle().fill(MeowPalette.accent.opacity(0.15)))
                                    }
                                    Button {
                                        engine.deleteBuiltIPA(item)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(MeowPalette.danger)
                                            .padding(10)
                                            .background(Circle().fill(MeowPalette.danger.opacity(0.14)))
                                    }
                                }
                                .meowCard(padding: 14, radius: 22)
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
