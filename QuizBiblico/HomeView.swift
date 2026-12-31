import SwiftUI

struct HomeView: View {
    @Binding var tab: AppTab
    @StateObject private var vm = QuizViewModel()
    @StateObject private var readStore = DevotionalReadStore.shared
    @State private var showingChallenge = false
    @State private var showingStats = false

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 6) {
                        Image(systemName: "book.closed.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(.indigo)
                        Text("Bíblia e Ensino")
                            .font(.largeTitle.bold())
                        Text("Vamos lá?")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 20)

                    VStack(spacing: 12) {
                        areaCard(icon: "book.fill", title: "Leia a Bíblia",
                                 subtitle: "Bíblia completa, sem precisar de internet",
                                 colors: [Color(hex: 0x3F3CBB), Color(hex: 0x6366F1)]) { tab = .biblia }
                        areaCard(icon: "book.closed.fill", title: "Acompanhe seu devocional",
                                 subtitle: devotionalSubtitle,
                                 colors: [DevotionalTheme.navyFixed, Color(hex: 0x2E4AA8)]) { tab = .devocionais }
                        areaCard(icon: "map.fill", title: "Faça sua trilha do conhecimento",
                                 subtitle: "De Gênesis a Josué e os Evangelhos, etapa por etapa",
                                 colors: [Color(hex: 0x0A4D0A), Color(hex: 0x1A7A1A)]) { tab = .trilha }
                        areaCard(icon: "questionmark.circle.fill", title: "Treine seu conhecimento bíblico",
                                 subtitle: "Quiz com perguntas por categoria",
                                 colors: [Color(hex: 0x9A3412), Color(hex: 0xEA580C)]) { tab = .quiz }
                    }
                    .padding(.horizontal)

                    HStack(spacing: 12) {
                        smallCard(icon: "star.fill", color: .yellow, title: "Desafio de hoje") { showingChallenge = true }
                        smallCard(icon: "chart.bar.fill", color: .indigo, title: "Seu progresso") { showingStats = true }
                    }
                    .padding(.horizontal)

                    DailyVerseCard()
                    StreakCard(progress: vm.progress)
                }
                .padding(.bottom, 30)
            }
            .navigationBarHidden(true)
        }
        .sheet(isPresented: $showingChallenge) { DailyChallengeView().presentationDragIndicator(.visible) }
        .sheet(isPresented: $showingStats) { StatsView().presentationDragIndicator(.visible) }
    }

    private var devotionalSubtitle: String {
        guard let info = allDevotionals.first,
              let data = DevotionalStore.shared.data(for: info),
              let first = data.D.first, let last = data.D.last else { return "Leitura diária com reflexão" }
        let today = DevotionalDates.iso(Date())
        if today < first.d { return "\(info.title) começa em 1º de janeiro" }
        if today > last.d { return info.title }
        guard let day = data.D.first(where: { $0.d == today }) else { return info.title }
        let required = daySlots(day: day, week: data.W[day.w]).filter { !$0.id.hasPrefix("ho") }.map(\.id)
        let done = readStore.doneCount(info.id, today, slots: required)
        return done == required.count ? "Leituras de hoje feitas!" : "Hoje: \(done) de \(required.count) leituras"
    }

    private func areaCard(icon: String, title: String, subtitle: String, colors: [Color],
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline)
                    Text(subtitle).font(.subheadline).opacity(0.85)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.subheadline.bold()).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func smallCard(icon: String, color: Color, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(color)
                Text(title).font(.subheadline.bold()).foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color(.systemGray6))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct DailyVerseCard: View {
    private let verses: [(String, String)] = [
        ("\"Porque Deus tanto amou o mundo que deu o seu Filho Unigênito.\"", "João 3:16"),
        ("\"O Senhor é o meu pastor; nada me faltará.\"", "Salmos 23:1"),
        ("\"Tudo posso naquele que me fortalece.\"", "Filipenses 4:13"),
        ("\"Buscai primeiro o reino de Deus e sua justiça.\"", "Mateus 6:33"),
        ("\"Confia no Senhor de todo o teu coração.\"", "Provérbios 3:5")
    ]

    private var todayVerse: (String, String) {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1
        return verses[(day - 1) % verses.count]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Versículo do Dia", systemImage: "quote.bubble.fill")
                .font(.caption.bold())
                .foregroundStyle(.indigo)
            Text(todayVerse.0)
                .font(.body)
                .italic()
            Text(todayVerse.1)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.indigo.opacity(0.08))
        .cornerRadius(14)
        .padding(.horizontal)
    }
}

struct StreakCard: View {
    let progress: UserProgress

    var body: some View {
        HStack(spacing: 0) {
            statItem(value: "\(progress.currentStreak)", label: "Dias seguidos", icon: "flame.fill", color: .orange)
            Divider().frame(height: 40)
            statItem(value: "\(progress.totalCorrect)", label: "Acertos", icon: "checkmark.circle.fill", color: .green)
            Divider().frame(height: 40)
            statItem(value: String(format: "%.0f%%", progress.accuracy), label: "Precisão", icon: "target", color: .blue)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(14)
        .padding(.horizontal)
    }

    private func statItem(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.title2.bold())
            Text(label).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
