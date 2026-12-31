import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Início", systemImage: "house.fill") }
            DevotionalsView()
                .tabItem { Label("Devocionais", systemImage: "book.closed.fill") }
            TrailSelectionView()
                .tabItem { Label("Trilha", systemImage: "map.fill") }
            QuizMenuView()
                .tabItem { Label("Quiz", systemImage: "questionmark.circle.fill") }
            BibleView()
                .tabItem { Label("Bíblia", systemImage: "book.fill") }
            // Bíblia em áudio fica escondida na 1.0: exige chave da FCBH (volta numa atualização).
            DailyChallengeView()
                .tabItem { Label("Desafio", systemImage: "star.fill") }
            StatsView()
                .tabItem { Label("Progresso", systemImage: "chart.bar.fill") }
        }
        .tint(.indigo)
    }
}
