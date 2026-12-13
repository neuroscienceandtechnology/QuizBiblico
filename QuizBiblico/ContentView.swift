import SwiftUI

struct ContentView: View {
    // Aba inicial: 0 por padrão; o argumento -startTab N só é usado para gerar as capturas da loja.
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Início", systemImage: "house.fill") }.tag(0)
            TrailSelectionView()
                .tabItem { Label("Trilha", systemImage: "map.fill") }.tag(1)
            QuizMenuView()
                .tabItem { Label("Quiz", systemImage: "questionmark.circle.fill") }.tag(2)
            BibleView()
                .tabItem { Label("Bíblia", systemImage: "book.fill") }.tag(3)
            // Bíblia em áudio fica escondida na 1.0: exige chave da FCBH (volta numa atualização).
            DailyChallengeView()
                .tabItem { Label("Desafio", systemImage: "star.fill") }.tag(4)
            StatsView()
                .tabItem { Label("Progresso", systemImage: "chart.bar.fill") }.tag(5)
        }
        .tint(.indigo)
    }
}
