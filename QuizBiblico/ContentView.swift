import SwiftUI

struct ContentView: View {
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")
    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Início", systemImage: "house.fill") }
                .tag(0)
            DevotionalsView()
                .tabItem { Label("Devocionais", systemImage: "book.closed.fill") }
                .tag(1)
            TrailSelectionView()
                .tabItem { Label("Trilha", systemImage: "map.fill") }
                .tag(2)
            QuizMenuView()
                .tabItem { Label("Quiz", systemImage: "questionmark.circle.fill") }
                .tag(3)
            BibleView()
                .tabItem { Label("Bíblia", systemImage: "book.fill") }
                .tag(4)
            // Bíblia em áudio fica escondida na 1.0: exige chave da FCBH (volta numa atualização).
            DailyChallengeView()
                .tabItem { Label("Desafio", systemImage: "star.fill") }
                .tag(5)
            StatsView()
                .tabItem { Label("Progresso", systemImage: "chart.bar.fill") }
                .tag(6)
        }
        .tint(.indigo)
    }
}
