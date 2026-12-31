import SwiftUI

enum AppTab: Int {
    case inicio, biblia, devocionais, trilha, quiz
}

struct ContentView: View {
    @State private var tab: AppTab = AppTab(rawValue: UserDefaults.standard.integer(forKey: "startTab")) ?? .inicio

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .tabItem { Label("Início", systemImage: "house.fill") }
                .tag(AppTab.inicio)
            BibleView()
                .tabItem { Label("Bíblia", systemImage: "book.fill") }
                .tag(AppTab.biblia)
            DevotionalsView()
                .tabItem { Label("Devocional", systemImage: "book.closed.fill") }
                .tag(AppTab.devocionais)
            TrailSelectionView()
                .tabItem { Label("Trilha", systemImage: "map.fill") }
                .tag(AppTab.trilha)
            QuizMenuView()
                .tabItem { Label("Quiz", systemImage: "questionmark.circle.fill") }
                .tag(AppTab.quiz)
            // Bíblia em áudio fica escondida: exige chave da FCBH (volta numa atualização).
            // Desafio de hoje e Progresso abrem pela tela de Início.
        }
        .tint(.indigo)
    }
}
