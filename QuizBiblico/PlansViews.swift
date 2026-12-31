import SwiftUI

// MARK: - Planos de leitura (Bíblia em 1 ano, Novo Testamento)

struct ReadingPlan: Identifiable, Hashable {
    let id: String          // chave do progresso salvo no aparelho: não mudar
    let key: String         // chave em planos.json
    let title: String
    let subtitle: String
    let icon: String
    let colors: [Color]
}

let bibleYearPlan = ReadingPlan(
    id: "plano-biblia-1-ano", key: "biblia1ano",
    title: "Bíblia em 1 ano",
    subtitle: "De Gênesis a Apocalipse, um pouco por dia",
    icon: "book.fill",
    colors: [Color(red: 0.29, green: 0.33, blue: 0.85), Color(red: 0.42, green: 0.25, blue: 0.80)])

let newTestamentPlan = ReadingPlan(
    id: "plano-novo-testamento", key: "nt260",
    title: "Novo Testamento",
    subtitle: "Um capítulo por dia, de Mateus a Apocalipse",
    icon: "text.book.closed.fill",
    colors: [Color(red: 0.05, green: 0.55, blue: 0.55), Color(red: 0.10, green: 0.62, blue: 0.38)])

/// Os dias de cada plano, em capítulos inteiros e em ordem (arquivo planos.json, no próprio app).
final class ReadingPlanStore {
    static let shared = ReadingPlanStore()
    private var cache: [String: [[ChapterTarget]]] = [:]

    private init() {
        guard let url = Bundle.main.url(forResource: "planos", withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let json = try? JSONDecoder().decode([String: [[[Int]]]].self, from: raw) else { return }
        for (k, days) in json {
            cache[k] = days.map { $0.compactMap { $0.count == 2 ? ChapterTarget(bookID: $0[0], chapter: $0[1]) : nil } }
        }
    }

    func days(_ plan: ReadingPlan) -> [[ChapterTarget]] { cache[plan.key] ?? [] }
}

func planDayKey(_ index: Int) -> String { String(format: "dia-%03d", index + 1) }

/// Leituras do dia agrupadas por livro: "Gênesis 1–3".
struct PlanSlot: Identifiable {
    let id: String
    let reference: String
    let targets: [ChapterTarget]
}

func planSlots(_ chapters: [ChapterTarget]) -> [PlanSlot] {
    var groups: [[ChapterTarget]] = []
    for c in chapters {
        if let last = groups.last?.last, last.bookID == c.bookID, last.chapter + 1 == c.chapter {
            groups[groups.count - 1].append(c)
        } else {
            groups.append([c])
        }
    }
    return groups.map { g in
        let name = g[0].book?.name ?? ""
        let single = (g[0].book?.chapters ?? 2) == 1
        let ref = single ? name
            : g.count == 1 ? "\(name) \(g[0].chapter)" : "\(name) \(g[0].chapter)–\(g.last!.chapter)"
        return PlanSlot(id: "\(g[0].bookID)-\(g[0].chapter)", reference: ref, targets: g)
    }
}

/// Primeiro dia ainda não lido (ou o último, se o plano todo foi lido).
func planCurrentIndex(_ plan: ReadingPlan, store: DevotionalReadStore) -> Int {
    let total = ReadingPlanStore.shared.days(plan).count
    guard total > 0 else { return 0 }
    return (0..<total).first { !store.isRead(plan.id, planDayKey($0)) } ?? total - 1
}

// MARK: - Cartão na lista

struct ReadingPlanCard: View {
    let plan: ReadingPlan
    let readCount: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: plan.icon)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(.white.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.title)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text("\(total) dias")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(LinearGradient(colors: plan.colors, startPoint: .topLeading, endPoint: .bottomTrailing))

            VStack(alignment: .leading, spacing: 4) {
                Text(plan.subtitle).font(.subheadline)
                if total > 0 {
                    ProgressView(value: Double(readCount), total: Double(total))
                        .tint(plan.colors[0])
                        .padding(.top, 6)
                    Text(readCount == 0 ? "Comece pelo dia 1" : "\(readCount) de \(total) dias lidos")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}

// MARK: - Leitura do plano

struct ReadingPlanView: View {
    let plan: ReadingPlan
    @Binding var path: [DevotionalRoute]

    @StateObject private var readStore = DevotionalReadStore.shared
    @State private var index = 0
    @State private var didSetInitial = false
    @State private var showingPicker = false
    @State private var pickerDay = 1

    private var days: [[ChapterTarget]] { ReadingPlanStore.shared.days(plan) }

    var body: some View {
        Group {
            if !days.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        progressCard
                        dayHeader
                        readingsCard
                        readButton
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
            } else {
                Text("Não foi possível abrir o plano.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle(plan.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !didSetInitial else { return }
            didSetInitial = true
            index = planCurrentIndex(plan, store: readStore)
            let d = UserDefaults.standard.integer(forKey: "planDay")
            if d > 0 { index = min(d - 1, days.count - 1) }
            if UserDefaults.standard.bool(forKey: "planPicker") { pickerDay = index + 1; DispatchQueue.main.asyncAfter(deadline: .now() + 1) { showingPicker = true } }
        }
        .sheet(isPresented: $showingPicker) { pickerSheet }
    }

    private var progressCard: some View {
        let done = readStore.count(plan.id)
        let pct = Int((Double(done) / Double(max(days.count, 1)) * 100).rounded())
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(done) de \(days.count) dias lidos").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(pct)%").font(.subheadline.bold()).foregroundStyle(plan.colors[0])
            }
            ProgressView(value: Double(done), total: Double(days.count)).tint(plan.colors[0])
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var dayHeader: some View {
        HStack {
            Button { index = max(0, index - 1) } label: {
                Image(systemName: "chevron.left").font(.title3.bold())
            }
            .disabled(index == 0)
            Spacer()
            Button {
                pickerDay = index + 1
                showingPicker = true
            } label: {
                VStack(spacing: 2) {
                    Text("Dia \(index + 1)").font(.title3.bold()).foregroundStyle(.primary)
                    Text("de \(days.count) · toque para escolher").font(.caption).foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button { index = min(days.count - 1, index + 1) } label: {
                Image(systemName: "chevron.right").font(.title3.bold())
            }
            .disabled(index == days.count - 1)
        }
        .tint(plan.colors[0])
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var readingsCard: some View {
        let day = planDayKey(index)
        let slots = planSlots(days[index])
        let required = slots.map(\.id)
        return VStack(alignment: .leading, spacing: 12) {
            Text("LEITURA DO DIA").font(.caption.bold()).foregroundStyle(plan.colors[0])
            ForEach(slots) { slot in
                let context = ReadingContext(devotional: plan.id, day: day, slot: slot.id,
                                             targets: slot.targets, allSlots: required)
                let done = readStore.isReadingDone(context)
                HStack(spacing: 12) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { readStore.toggleReading(context) }
                    } label: {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(done ? Color.green : Color.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(done ? "Lido: \(slot.reference)" : "Marcar \(slot.reference) como lido")
                    openRow(slot, context: context)
                }
            }
            let done = readStore.doneCount(plan.id, day, slots: required)
            Text(done == required.count ? "Leitura do dia feita!" :
                    "Toque na bolinha ou leia o capítulo até o fim")
                .font(.caption)
                .foregroundStyle(done == required.count ? Color.green : Color.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private func openRow(_ slot: PlanSlot, context: ReadingContext) -> some View {
        let content = HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.reference).font(.body.weight(.semibold)).foregroundStyle(.primary)
                Text(slot.targets.count == 1 ? "1 capítulo" : "\(slot.targets.count) capítulos")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: slot.targets.count > 1 ? "list.bullet" : "book")
                .foregroundStyle(plan.colors[0])
        }
        .contentShape(Rectangle())

        if slot.targets.count == 1 {
            Button { path.append(.chapter(slot.targets[0], context)) } label: { content }
                .buttonStyle(.plain)
        } else {
            Menu {
                ForEach(slot.targets, id: \.self) { t in
                    Button(t.label) { path.append(.chapter(t, context)) }
                }
            } label: { content }
            .buttonStyle(.plain)
        }
    }

    private var readButton: some View {
        let day = planDayKey(index)
        let done = readStore.isRead(plan.id, day)
        return Button {
            readStore.toggle(plan.id, day)
        } label: {
            Label(done ? "Dia lido" : "Marcar dia como lido",
                  systemImage: done ? "checkmark.circle.fill" : "circle")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(done ? .green : plan.colors[0])
    }

    private var pickerSheet: some View {
        NavigationStack {
            Picker("Dia", selection: $pickerDay) {
                ForEach(1...max(days.count, 1), id: \.self) { d in
                    Text("Dia \(d)").tag(d)
                }
            }
            .pickerStyle(.wheel)
            .padding()
            .navigationTitle("Escolher dia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { showingPicker = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Abrir") {
                        index = min(max(pickerDay - 1, 0), days.count - 1)
                        showingPicker = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
