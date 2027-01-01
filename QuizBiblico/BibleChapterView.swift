import SwiftUI

struct BibleChapterView: View {
    /// Capítulo mostrado. Começa no capítulo aberto e acompanha o áudio quando ele passa sozinho para o próximo.
    @State private var book: BibleBook
    @State private var chapter: Int
    /// Chamado quando a pessoa rola até o fim do capítulo (usado pelo devocional).
    var onReachEnd: ((Int, Int) -> Void)? = nil
    @State private var reachedEnd = false

    @StateObject private var vm = BibleReaderViewModel()
    @State private var fontSize: CGFloat = 17
    @AppStorage("bibleFontSize") private var savedFontSize: Double = 17
    @State private var showingAudio = false

    init(book: BibleBook, chapter: Int, onReachEnd: ((Int, Int) -> Void)? = nil) {
        _book = State(initialValue: book)
        _chapter = State(initialValue: chapter)
        self.onReachEnd = onReachEnd
    }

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
                .id("\(book.id)-\(chapter)")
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
        .onReceive(BibleAudioPlayer.shared.$advance) { adv in
            // O áudio terminou este capítulo e começou o seguinte: a tela vai junto.
            guard let adv, adv.fromBook == book.id, adv.fromChapter == chapter,
                  BibleAudioPlayer.shared.isCurrent(adv.to.id, adv.toChapter) else { return }
            book = adv.to
            chapter = adv.toChapter
            reachedEnd = false
            showingAudio = true
            Task { await vm.loadChapter(book: adv.to, chapter: adv.toChapter) }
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
