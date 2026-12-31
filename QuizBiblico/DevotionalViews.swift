import SwiftUI

// MARK: - Aba Devocionais (lista)

struct DevotionalsView: View {
    @StateObject private var readStore = DevotionalReadStore.shared
    @State private var path: [DevotionalRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    planLink(bibleYearPlan)
                    ForEach(allDevotionals) { info in
                        NavigationLink(value: DevotionalRoute.devotional(info)) {
                            DevotionalCard(info: info, readCount: readStore.count(info.id),
                                           total: DevotionalStore.shared.data(for: info)?.D.count ?? 0)
                        }
                        .buttonStyle(.plain)
                    }
                    planLink(newTestamentPlan)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Planos")
            .onAppear {
                guard path.isEmpty else { return }
                let ud = UserDefaults.standard
                if let p = ud.string(forKey: "devoPlan") {
                    let plan = p == "nt" ? newTestamentPlan : bibleYearPlan
                    path = [.plan(plan)]
                    if let ref = ud.string(forKey: "devoChapter"), let t = BibleReferenceParser.chapters(in: ref).first {
                        let day = planDayKey(ud.integer(forKey: "planDay") - 1)
                        path.append(.chapter(t, ReadingContext(devotional: plan.id, day: day, slot: "\(t.bookID)-\(t.chapter)", targets: [t], allSlots: ["\(t.bookID)-\(t.chapter)"])))
                    }
                } else if ud.bool(forKey: "devoOpen") {
                    path = [.devotional(allDevotionals[0])]
                }
            }
            .navigationDestination(for: DevotionalRoute.self) { route in
                switch route {
                case .devotional(let info):
                    DevotionalReaderView(info: info, path: $path)
                case .plan(let plan):
                    ReadingPlanView(plan: plan, path: $path)
                case .chapter(let target, let context):
                    if let book = target.book {
                        BibleChapterView(book: book, chapter: target.chapter,
                                         onReachEnd: context.map { c in
                                             { bookID, chapter in
                                                 DevotionalReadStore.shared.chapterFinished(c, bookID: bookID, chapter: chapter)
                                             }
                                         })
                    }
                }
            }
        }
    }

    private func planLink(_ plan: ReadingPlan) -> some View {
        NavigationLink(value: DevotionalRoute.plan(plan)) {
            ReadingPlanCard(plan: plan, readCount: readStore.count(plan.id),
                            total: ReadingPlanStore.shared.days(plan).count)
        }
        .buttonStyle(.plain)
    }
}

enum DevotionalRoute: Hashable {
    case devotional(DevotionalInfo)
    case plan(ReadingPlan)
    case chapter(ChapterTarget, ReadingContext?)
}

/// Capa desenhada no app (sem data): fundo azul, logo branco, título e frase.
struct DevotionalCover: View {
    let info: DevotionalInfo

    /// "Ciclo da Torá 2027/2028" → "Ciclo da Torá" / "2027/2028"
    private var coverTitle: String {
        guard let r = info.title.range(of: " ", options: .backwards) else { return info.title }
        return info.title.replacingCharacters(in: r, with: "\n")
    }

    var body: some View {
        HStack(spacing: 18) {
            Image(info.coverAsset)
                .resizable()
                .scaledToFit()
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 8) {
                Text("תּוֹרָה")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(DevotionalTheme.goldLight)
                    .accessibilityLabel("Torá")
                Text(coverTitle)
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Rectangle().fill(DevotionalTheme.gold).frame(width: 60, height: 2)
                Text(info.tagline)
                    .font(.footnote)
                    .foregroundStyle(DevotionalTheme.goldLight)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(DevotionalTheme.navyFixed)
    }
}

struct DevotionalCard: View {
    let info: DevotionalInfo
    let readCount: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DevotionalCover(info: info)
            VStack(alignment: .leading, spacing: 4) {
                Label("Devocional hebraico", systemImage: "flame.fill")
                    .font(.caption.bold())
                    .foregroundStyle(DevotionalTheme.gold)
                Text(info.title).font(.title3.bold())
                Text(info.tagline).font(.subheadline)
                Text("Por \(info.author)").font(.subheadline).foregroundStyle(.secondary)
                if total > 0 {
                    ProgressView(value: Double(readCount), total: Double(total))
                        .tint(DevotionalTheme.gold)
                        .padding(.top, 6)
                    Text("\(readCount) de \(total) dias lidos")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}

// MARK: - Leitura do dia

struct DevotionalReaderView: View {
    let info: DevotionalInfo
    @Binding var path: [DevotionalRoute]

    @StateObject private var readStore = DevotionalReadStore.shared
    @State private var index = 0
    @State private var showingPicker = false
    @State private var pickerDate = Date()
    @State private var didSetInitial = false

    private var data: DevotionalData? { DevotionalStore.shared.data(for: info) }

    var body: some View {
        Group {
            if let data, !data.D.isEmpty {
                let day = data.D[index]
                let week = data.W[day.w]
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        dayHeader(data: data, day: day)
                        if let festas = day.f, !festas.isEmpty { festasView(festas) }
                        readingsCard(day: day, week: week)
                        questionCard(day.q)
                        if let week { weekCard(week) }
                        readButton(day: day)
                        Link(destination: info.siteURL) {
                            Label("Abrir o site do devocional", systemImage: "safari")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(DevotionalTheme.navy)
                        Text("Por \(info.author)")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
                .scrollPositionCompat(UserDefaults.standard.bool(forKey: "devoBottom"))
            } else {
                Text("Não foi possível abrir o devocional.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(info.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { openPicker() } label: { Image(systemName: "calendar") }
                    .accessibilityLabel("Escolher dia")
            }
        }
        .sheet(isPresented: $showingPicker) { pickerSheet }
        .onAppear(perform: setInitialDay)
    }

    // MARK: Partes

    private func dayHeader(data: DevotionalData, day: DevotionalDay) -> some View {
        VStack(spacing: 6) {
            HStack {
                Button { index = max(0, index - 1) } label: {
                    Image(systemName: "chevron.left").font(.title3.bold())
                }
                .disabled(index == 0)
                .accessibilityLabel("Dia anterior")
                Spacer()
                VStack(spacing: 2) {
                    Text(DevotionalDates.long(day.d))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    if day.d == todayIndexISO(data) {
                        Text("Hoje").font(.caption.bold()).foregroundStyle(DevotionalTheme.gold)
                    }
                }
                Spacer()
                Button { index = min(data.D.count - 1, index + 1) } label: {
                    Image(systemName: "chevron.right").font(.title3.bold())
                }
                .disabled(index == data.D.count - 1)
                .accessibilityLabel("Próximo dia")
            }
            .tint(DevotionalTheme.navy)
            if let todayIdx = todayIndex(data), todayIdx != index {
                Button("Voltar para hoje") { index = todayIdx }
                    .font(.caption.bold())
                    .tint(DevotionalTheme.navy)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func festasView(_ festas: [[String]]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(festas.indices, id: \.self) { i in
                if let nome = festas[i].first {
                    Label(nome, systemImage: "sparkles")
                        .font(.subheadline.bold())
                        .foregroundStyle(DevotionalTheme.navy)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DevotionalTheme.gold.opacity(0.25))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func readingsCard(day: DevotionalDay, week: DevotionalWeek?) -> some View {
        let slots = daySlots(day: day, week: week)
        // Haftará de outros ritos é alternativa: não conta para completar o dia
        let required = slots.filter { !$0.id.hasPrefix("ho") }.map(\.id)
        return card(title: "Leituras do dia") {
            ForEach(slots) { slot in
                let targets = slot.openWith.map { BibleReferenceParser.chapters(in: $0) } ?? []
                let context = ReadingContext(devotional: info.id, day: day.d, slot: slot.id,
                                             targets: targets, allSlots: required)
                HStack(alignment: .center, spacing: 12) {
                    let done = readStore.isReadingDone(context)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { readStore.toggleReading(context) }
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(done ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(done ? "Lido: \(slot.reference)" : "Marcar \(slot.reference) como lido")
                    referenceRow(slot.label, slot.reference, openWith: slot.openWith, note: slot.note, context: context,
                                 linkable: slot.openWith != nil)
                }
            }
            let done = readStore.doneCount(info.id, day.d, slots: required)
            Text(done == required.count ? "Todas as leituras de hoje feitas!" :
                    "\(done) de \(required.count) \(required.count == 1 ? "leitura" : "leituras") · toque na bolinha ou leia o capítulo até o fim")
                .font(.caption)
                .foregroundStyle(done == required.count ? Color.green : Color.secondary)
        }
    }

    private func questionCard(_ q: String) -> some View {
        card(title: "Pergunta do dia") {
            Text(q).font(.body).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func weekCard(_ week: DevotionalWeek) -> some View {
        card(title: "Semana") {
            VStack(alignment: .leading, spacing: 2) {
                Text(week.n).font(.title3.bold()).foregroundStyle(DevotionalTheme.navy)
                if let m = week.m, !m.isEmpty {
                    Text(m).font(.subheadline.italic()).foregroundStyle(.secondary)
                }
            }
            referenceRow("Parashá completa", numbered: week.t)
            if let h = week.h { referenceRow("Haftará do Shabat", numbered: h) }
            if let bigB = week.B { referenceRow("Brit Chadashá da semana", bigB) }
            Divider()
            Text(week.th ?? "Reflexão").font(.headline)
            Text(week.x).font(.body).fixedSize(horizontal: false, vertical: true)
            referenceRow("Leitura ligada à reflexão", week.bc)
        }
    }

    private func readButton(day: DevotionalDay) -> some View {
        let done = readStore.isRead(info.id, day.d)
        return Button {
            readStore.toggle(info.id, day.d)
        } label: {
            Label(done ? "Lido" : "Marcar como lido",
                  systemImage: done ? "checkmark.circle.fill" : "circle")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(done ? .green : DevotionalTheme.navy)
        .foregroundStyle(done ? Color.white : Color(.systemBackground))
    }

    // MARK: Referências

    /// Parashá e Haftará: o primeiro item é a numeração hebraica; o segundo, se houver, a da Almeida (usada para abrir).
    private func referenceRow(_ label: String, numbered refs: [String], subtitle: String? = nil) -> some View {
        let shown = refs.first ?? ""
        let almeida = refs.count > 1 ? refs[1] : shown
        let title = subtitle.map { "\(label) · \($0)" } ?? label
        return referenceRow(title, shown, openWith: almeida, note: refs.count > 1 ? "Alm. \(refs[1])" : nil)
    }

    @ViewBuilder
    private func referenceRow(_ label: String, _ reference: String, openWith: String? = nil, note: String? = nil,
                              context: ReadingContext? = nil, linkable: Bool = true) -> some View {
        let targets = linkable ? BibleReferenceParser.chapters(in: openWith ?? reference) : []
        let content = HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(reference).font(.body.weight(.semibold)).foregroundStyle(DevotionalTheme.navy)
                    .multilineTextAlignment(.leading)
                if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if !targets.isEmpty {
                Image(systemName: targets.count > 1 ? "list.bullet" : "book")
                    .foregroundStyle(DevotionalTheme.gold)
            }
        }
        .contentShape(Rectangle())

        if targets.count == 1 {
            Button { path.append(.chapter(targets[0], context)) } label: { content }
                .buttonStyle(.plain)
        } else if targets.count > 1 {
            Menu {
                ForEach(targets, id: \.self) { t in
                    Button(t.label) { path.append(.chapter(t, context)) }
                }
            } label: { content }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private func card<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(DevotionalTheme.gold)
            content()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Escolha do dia

    private var pickerSheet: some View {
        NavigationStack {
            VStack {
                if let data, let first = DevotionalDates.date(data.D.first!.d),
                   let last = DevotionalDates.date(data.D.last!.d) {
                    DatePicker("Dia", selection: $pickerDate, in: first...last, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.locale, Locale(identifier: "pt_BR"))
                        .tint(DevotionalTheme.navy)
                        .padding()
                }
                Spacer()
            }
            .navigationTitle("Escolher dia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showingPicker = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Abrir") {
                        if let data, let i = data.D.firstIndex(where: { $0.d == DevotionalDates.iso(pickerDate) }) {
                            index = i
                        }
                        showingPicker = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func openPicker() {
        if let data, let d = DevotionalDates.date(data.D[index].d) { pickerDate = d }
        showingPicker = true
    }

    // MARK: Hoje

    private func todayIndex(_ data: DevotionalData) -> Int? {
        let today = DevotionalDates.iso(Date())
        return data.D.firstIndex { $0.d == today }
    }

    private func todayIndexISO(_ data: DevotionalData) -> String? {
        todayIndex(data).map { data.D[$0].d }
    }

    private func setInitialDay() {
        guard !didSetInitial, let data, !data.D.isEmpty else { return }
        didSetInitial = true
        if let d = UserDefaults.standard.string(forKey: "devoDay"), let i = data.D.firstIndex(where: { $0.d == d }) {
            index = i
        } else if let i = todayIndex(data) {
            index = i
        } else if DevotionalDates.iso(Date()) > data.D.last!.d {
            index = data.D.count - 1
        } else {
            index = 0   // antes do início: abre no primeiro dia
        }
    }
}

extension View {
    @ViewBuilder func scrollPositionCompat(_ bottom: Bool) -> some View {
        if #available(iOS 17.0, *), bottom { self.defaultScrollAnchor(.bottom) } else { self }
    }
}
