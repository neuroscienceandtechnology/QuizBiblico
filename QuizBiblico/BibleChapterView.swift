import SwiftUI

struct BibleChapterView: View {
    let book: BibleBook
    let chapter: Int
    /// Chamado quando a pessoa rola até o fim do capítulo (usado pelo devocional).
    var onReachEnd: ((Int, Int) -> Void)? = nil
    @State private var reachedEnd = false

    @StateObject private var vm = BibleReaderViewModel()
    @State private var fontSize: CGFloat = 17
    @AppStorage("bibleFontSize") private var savedFontSize: Double = 17
    @State private var showingAudio = false

    var body: some View {
        Group {
            if vm.isLoading {
                VStack(spacing: 16) {
                    SwiftUI.ProgressView()
                    Text("Carregando \(book.name) \(chapter)...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = vm.errorMessage {
                VStack(spacing: 16) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 50))
                        .foregroundStyle(.secondary)
                    Text(error)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    Button("Tentar novamente") {
                        Task { await vm.loadChapter(book: book, chapter: chapter) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(vm.verses) { verse in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(verse.verse)")
                                    .font(.system(size: fontSize - 4, weight: .bold))
                                    .foregroundStyle(.indigo)
                                    .frame(minWidth: 24, alignment: .trailing)
                                Text(verse.text)
                                    .font(.system(size: fontSize))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        // Último item do LazyVStack: só aparece quando a pessoa rola até o fim.
                        if onReachEnd != nil {
                            Group {
                                if reachedEnd {
                                    Label("Leitura marcada no devocional", systemImage: "checkmark.circle.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(.green)
                                } else {
                                    Color.clear.frame(height: 1)
                                }
                            }
                            .padding(.top, 8)
                            .onAppear {
                                guard !vm.verses.isEmpty, !reachedEnd else { return }
                                reachedEnd = true
                                onReachEnd?(book.id, chapter)
                            }
                        }
                    }
                    .padding()

                    HStack(spacing: 24) {
                        if chapter > 1 {
                            NavigationLink(destination: BibleChapterView(book: book, chapter: chapter - 1, onReachEnd: onReachEnd)) {
                                Label("Anterior", systemImage: "chevron.left")
                            }
                        }
                        Spacer()
                        if chapter < book.chapters {
                            NavigationLink(destination: BibleChapterView(book: book, chapter: chapter + 1, onReachEnd: onReachEnd)) {
                                Label("Próximo", systemImage: "chevron.right")
                                    .labelStyle(.titleAndIcon)
                            }
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle("\(book.name) \(chapter)")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if showingAudio {
                BibleAudioBar(book: book, chapter: chapter) {
                    withAnimation { showingAudio = false }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            if BibleAudioPlayer.shared.isCurrent(book.id, chapter) { showingAudio = true }
            if UserDefaults.standard.bool(forKey: "audioAuto"), !showingAudio {
                showingAudio = true
                BibleAudioPlayer.shared.play(book: book, chapter: chapter)
            }
        }
        .onDisappear {
            if BibleAudioPlayer.shared.isCurrent(book.id, chapter) { BibleAudioPlayer.shared.stop() }
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    if showingAudio {
                        BibleAudioPlayer.shared.toggle()
                    } else {
                        withAnimation { showingAudio = true }
                        BibleAudioPlayer.shared.play(book: book, chapter: chapter)
                    }
                } label: {
                    Image(systemName: "headphones")
                }
                .accessibilityLabel("Ouvir este capítulo")
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { savedFontSize = max(13, savedFontSize - 2); fontSize = savedFontSize } label: {
                        Label("Texto menor", systemImage: "textformat.size.smaller")
                    }
                    Button { savedFontSize = min(28, savedFontSize + 2); fontSize = savedFontSize } label: {
                        Label("Texto maior", systemImage: "textformat.size.larger")
                    }
                } label: {
                    Image(systemName: "textformat.size")
                }
            }
        }
        .task {
            fontSize = CGFloat(savedFontSize)
            await vm.loadChapter(book: book, chapter: chapter)
        }
    }
}
