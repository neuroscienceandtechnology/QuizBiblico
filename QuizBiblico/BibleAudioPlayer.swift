import AVFoundation
import MediaPlayer
import SwiftUI

// MARK: - Bíblia em áudio (voz gerada por IA, texto da Bíblia Livre)

enum BibleAudio {
    /// Um MP3 por capítulo, hospedado nas Releases do repositório (AT e NT em releases separadas).
    static func url(book: Int, chapter: Int) -> URL {
        let tag = book <= 39 ? "audio-at-v1" : "audio-nt-v1"
        let file = String(format: "%02d-%03d.mp3", book, chapter)
        return URL(string: "https://github.com/neuroscienceandtechnology/QuizBiblico/releases/download/\(tag)/\(file)")!
    }

    static let credit = "Voz gerada por IA · Texto: Bíblia Livre"

    /// O servidor entrega o MP3 sem tipo de áudio, e o AVPlayer não toca direto do link.
    /// Por isso o capítulo é baixado (≈1 MB) e tocado do aparelho; fica guardado para a próxima vez.
    static func localFile(book: Int, chapter: Int) async throws -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BibliaAudio", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(String(format: "%02d-%03d.mp3", book, chapter))
        if let size = try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 10_000 { return dest }
        let (tmp, response) = try await URLSession.shared.download(from: url(book: book, chapter: chapter))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: tmp, to: dest)
        return dest
    }
}

/// Capítulo que terminou e o capítulo seguinte, que o player começou a tocar sozinho.
struct AudioAdvance: Equatable {
    let fromBook: Int
    let fromChapter: Int
    let to: BibleBook
    let toChapter: Int
    static func == (a: AudioAdvance, b: AudioAdvance) -> Bool {
        a.fromBook == b.fromBook && a.fromChapter == b.fromChapter && a.to.id == b.to.id && a.toChapter == b.toChapter
    }
}

@MainActor
final class BibleAudioPlayer: ObservableObject {
    static let shared = BibleAudioPlayer()

    @Published private(set) var bookID: Int?
    @Published private(set) var chapter: Int?
    @Published private(set) var title = ""
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var failed = false
    @Published private(set) var finished = false
    @Published private(set) var time: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var rate: Float = UserDefaults.standard.object(forKey: "audioRate") as? Float ?? 1.0
    /// Avisa a tela do capítulo para acompanhar quando o áudio passa sozinho para o capítulo seguinte.
    @Published private(set) var advance: AudioAdvance?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var remoteReady = false

    static let rates: [Float] = [0.75, 1.0, 1.25, 1.5, 2.0]

    func isCurrent(_ book: Int, _ chapter: Int) -> Bool { bookID == book && self.chapter == chapter }

    /// Capítulo seguinte na ordem da Bíblia (passa para o próximo livro no último capítulo; nil depois de Apocalipse 22).
    static func next(after book: Int, _ chapter: Int) -> (BibleBook, Int)? {
        guard let i = allBibleBooks.firstIndex(where: { $0.id == book }) else { return nil }
        if chapter < allBibleBooks[i].chapters { return (allBibleBooks[i], chapter + 1) }
        return i + 1 < allBibleBooks.count ? (allBibleBooks[i + 1], 1) : nil
    }

    /// Fim do capítulo: começa o próximo sozinho, como nos apps de Bíblia em áudio.
    private func playNext() {
        guard let b = bookID, let c = chapter, let n = Self.next(after: b, c) else {
            isPlaying = false
            finished = true
            updateNowPlaying()
            return
        }
        play(book: n.0, chapter: n.1)
        advance = AudioAdvance(fromBook: b, fromChapter: c, to: n.0, toChapter: n.1)
    }

    func play(book: BibleBook, chapter: Int) {
        if isCurrent(book.id, chapter), player != nil, !failed {
            if finished { seek(to: 0) }
            resume()
            return
        }
        stop()
        bookID = book.id
        self.chapter = chapter
        title = book.id == 19 ? "Salmo \(chapter)" : "\(book.name) \(chapter)"
        failed = false
        finished = false
        isLoading = true
        time = 0
        duration = 0

        setupRemoteCommands()

        let requested = (book.id, chapter)
        Task { @MainActor in
            do {
                // Ativar a sessão de áudio pode demorar: fora da thread principal, para não travar a tela.
                await Task.detached(priority: .userInitiated) {
                    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                    try? AVAudioSession.sharedInstance().setActive(true)
                }.value
                let file = try await BibleAudio.localFile(book: book.id, chapter: chapter)
                guard self.bookID == requested.0, self.chapter == requested.1 else { return }
                self.start(file)
            } catch {
                guard self.bookID == requested.0, self.chapter == requested.1 else { return }
                self.isLoading = false
                self.isPlaying = false
                self.failed = true
            }
        }
    }

    private func start(_ file: URL) {
        let item = AVPlayerItem(url: file)
        let p = AVPlayer(playerItem: item)
        p.automaticallyWaitsToMinimizeStalling = true
        player = p

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                switch item.status {
                case .readyToPlay:
                    self.isLoading = false
                    let d = item.duration.seconds
                    if d.isFinite { self.duration = d }
                    self.updateNowPlaying()
                case .failed:
                    self.isLoading = false
                    self.isPlaying = false
                    self.failed = true
                default: break
                }
            }
        }
        timeObserver = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                                 queue: .main) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                self.time = t.seconds
                if self.duration == 0, let d = self.player?.currentItem?.duration.seconds, d.isFinite { self.duration = d }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                             object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.playNext() }
        }
        resume()
    }

    func resume() {
        guard let player else { return }
        player.playImmediately(atRate: rate)
        isPlaying = true
        finished = false
        updateNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : resume() }

    func seek(by seconds: Double) { seek(to: max(0, min(duration > 0 ? duration : .infinity, time + seconds))) }

    func seek(to seconds: Double) {
        time = seconds
        if seconds < duration { finished = false }
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        updateNowPlaying()
    }

    func cycleRate() {
        let i = Self.rates.firstIndex(of: rate) ?? 1
        rate = Self.rates[(i + 1) % Self.rates.count]
        UserDefaults.standard.set(rate, forKey: "audioRate")
        if isPlaying { player?.rate = rate }
        updateNowPlaying()
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        statusObservation = nil
        player = nil
        isPlaying = false
        isLoading = false
        bookID = nil
        chapter = nil
        advance = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Tela bloqueada e fones

    private func setupRemoteCommands() {
        guard !remoteReady else { return }
        remoteReady = true
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.resume() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.seek(by: -15) }; return .success }
        c.skipForwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.seek(by: 15) }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent {
                Task { @MainActor in self?.seek(to: e.positionTime) }
            }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard bookID != nil else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: "Bíblia e Ensino",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0.0,
        ]
    }
}

// MARK: - Barra do player na tela do capítulo

struct BibleAudioBar: View {
    let book: BibleBook
    let chapter: Int
    var onClose: () -> Void

    @ObservedObject private var audio = BibleAudioPlayer.shared
    @State private var dragging: Double?

    private var isThis: Bool { audio.isCurrent(book.id, chapter) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "headphones").foregroundStyle(.indigo)
                Text(book.id == 19 ? "Salmo \(chapter)" : "\(book.name) \(chapter)")
                    .font(.subheadline.bold())
                Spacer()
                Button {
                    audio.stop()
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Fechar o áudio")
            }

            if isThis && audio.failed {
                VStack(spacing: 6) {
                    Label("Não foi possível carregar o áudio. Ele precisa de internet.", systemImage: "wifi.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Tentar novamente") { audio.stop(); audio.play(book: book, chapter: chapter) }
                        .font(.footnote.bold())
                }
            } else {
                let total = max(audio.duration, 1)
                Slider(value: Binding(get: { dragging ?? (isThis ? audio.time : 0) },
                                      set: { dragging = $0 }),
                       in: 0...total) { editing in
                    if !editing, let d = dragging { audio.seek(to: d); dragging = nil }
                }
                .tint(.indigo)
                .disabled(!isThis || audio.duration == 0)
                HStack {
                    Text(format(dragging ?? (isThis ? audio.time : 0)))
                    Spacer()
                    Text(isThis && audio.duration > 0 ? format(audio.duration) : "--:--")
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)

                HStack(spacing: 34) {
                    Button { audio.cycleRate() } label: {
                        Text(rateLabel(audio.rate))
                            .font(.subheadline.bold().monospacedDigit())
                            .frame(width: 46)
                    }
                    .accessibilityLabel("Velocidade \(rateLabel(audio.rate))")
                    Button { audio.seek(by: -15) } label: {
                        Image(systemName: "gobackward.15").font(.title2)
                    }
                    .disabled(!isThis)
                    Button {
                        if isThis { audio.isPlaying ? audio.pause() : audio.play(book: book, chapter: chapter) }
                        else { audio.play(book: book, chapter: chapter) }
                    } label: {
                        ZStack {
                            if isThis && audio.isLoading {
                                SwiftUI.ProgressView().tint(.white)
                            } else {
                                Image(systemName: isThis && audio.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(Color.indigo))
                    }
                    .accessibilityLabel(isThis && audio.isPlaying ? "Pausar" : "Ouvir")
                    Button { audio.seek(by: 15) } label: {
                        Image(systemName: "goforward.15").font(.title2)
                    }
                    .disabled(!isThis)
                    Color.clear.frame(width: 46, height: 1)
                }
                .tint(.indigo)
            }

            Text(BibleAudio.credit)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    private func format(_ s: Double) -> String {
        guard s.isFinite else { return "--:--" }
        let t = Int(s)
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    private func rateLabel(_ r: Float) -> String {
        r == 1 ? "1x" : String(format: "%gx", r).replacingOccurrences(of: ".", with: ",")
    }
}
