import Foundation
import SwiftUI
import UIKit

// MARK: - Catálogo de devocionais
// Para incluir outro devocional: adicionar o JSON (mesmo formato) ao app e uma entrada aqui.

struct DevotionalInfo: Identifiable, Hashable {
    let id: String
    let title: String
    let author: String
    let coverAsset: String
    let resource: String
    let siteURL: URL
}

let allDevotionals: [DevotionalInfo] = [
    DevotionalInfo(
        id: "devocional2027",
        title: "Devocional 2027",
        author: "Fellowship Jesus in Us",
        coverAsset: "Devocional2027Capa",
        resource: "devocional2027",
        siteURL: URL(string: "https://devocional2027-fellowship-jesusinus.netlify.app")!
    )
]

enum DevotionalTheme {
    /// Azul do devocional; no modo escuro vira um azul claro legível.
    static let navy = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0xb9 / 255, green: 0xc5 / 255, blue: 0xe2 / 255, alpha: 1)
            : UIColor(red: 0x1b / 255, green: 0x2d / 255, blue: 0x73 / 255, alpha: 1)
    })
    static let gold = Color(red: 0xe0 / 255, green: 0xb6 / 255, blue: 0x4f / 255)
}

// MARK: - Dados (formato do data.json)

struct DevotionalData: Decodable {
    let W: [String: DevotionalWeek]
    let D: [DevotionalDay]
}

struct DevotionalDay: Decodable, Identifiable {
    let d: String            // data
    let w: String            // semana (chave em W)
    let t: [String]          // Parashá: [hebraica, Almeida?]
    let k: String?           // Profetas e Escritos
    let p: String?           // Salmos e Provérbios
    let b: String?           // Brit Chadashá
    let h: [String]?         // Haftará: [hebraica, Almeida?]
    let ho: [[String]]?      // Haftará em outros ritos: [rito, referência]
    let m: [String]?         // Maftir
    let q: String            // pergunta do dia
    let f: [[String]]?       // festas: [nome, tipo]
    var id: String { d }
}

struct DevotionalWeek: Decodable {
    let n: String            // nome
    let t: [String]          // parashá completa: [hebraica, Almeida?]
    let bc: String           // leitura ligada à reflexão
    let x: String            // reflexão
    let s: Int?
    let m: String?           // significado do nome
    let B: String?           // Brit Chadashá da semana
    let h: [String]?         // Haftará do Shabat: [hebraica, Almeida?]
}

final class DevotionalStore {
    static let shared = DevotionalStore()
    private var cache: [String: DevotionalData] = [:]

    func data(for info: DevotionalInfo) -> DevotionalData? {
        if let cached = cache[info.id] { return cached }
        guard let url = Bundle.main.url(forResource: info.resource, withExtension: "json"),
              let raw = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(DevotionalData.self, from: raw) else { return nil }
        cache[info.id] = decoded
        return decoded
    }
}

// MARK: - Dias lidos (salvos só no aparelho)

final class DevotionalReadStore: ObservableObject {
    static let shared = DevotionalReadStore()
    private let key = "devocionaisLidos"
    @Published private(set) var read: Set<String>

    private init() {
        read = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    private func id(_ devotional: String, _ day: String) -> String { "\(devotional)|\(day)" }

    func isRead(_ devotional: String, _ day: String) -> Bool { read.contains(id(devotional, day)) }

    func toggle(_ devotional: String, _ day: String) {
        let k = id(devotional, day)
        if read.contains(k) { read.remove(k) } else { read.insert(k) }
        UserDefaults.standard.set(Array(read), forKey: key)
    }

    func count(_ devotional: String) -> Int { read.filter { $0.hasPrefix(devotional + "|") }.count }
}

// MARK: - Referências bíblicas → capítulos do app

struct ChapterTarget: Hashable {
    let bookID: Int
    let chapter: Int
    var book: BibleBook? { allBibleBooks.first { $0.id == bookID } }
    var label: String { "\(book?.name ?? "") \(chapter)" }
}

enum BibleReferenceParser {
    private static let aliases: [String: String] = [
        "cantico dos canticos": "cantares",
        "cantico": "cantares",
        "canticos": "cantares",
    ]

    private static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .trimmingCharacters(in: .whitespaces)
    }

    private static func book(named name: String) -> BibleBook? {
        var key = fold(name)
        if let alias = aliases[key] { key = alias }
        return allBibleBooks.first { fold($0.name) == key }
    }

    /// Capítulos citados, na ordem, sem repetição. Ex.: "Isaías 6:1–7:6; 9:5–6" → Isaías 6, 7, 9.
    static func chapters(in reference: String) -> [ChapterTarget] {
        var result: [ChapterTarget] = []
        var currentBook: BibleBook?
        for rawSegment in reference.split(separator: ";") {
            // ", 34–35" depois de um trecho são versículos do mesmo capítulo
            let segment = rawSegment.split(separator: ",").first.map(String.init)?
                .trimmingCharacters(in: .whitespaces) ?? ""
            guard !segment.isEmpty else { continue }

            var numbers = segment
            if let firstChar = segment.first, !firstChar.isNumber || segment.range(of: #"^\d \D"#, options: .regularExpression) != nil {
                // começa com nome de livro (ou "1 Reis", "2 João"...)
                if let r = segment.range(of: #"\s\d[\d:–\-]*$"#, options: .regularExpression) {
                    currentBook = book(named: String(segment[..<r.lowerBound]))
                    numbers = String(segment[r]).trimmingCharacters(in: .whitespaces)
                } else {
                    currentBook = book(named: segment)   // livro de um capítulo só: "Judas"
                    numbers = "1"
                }
            }
            guard let bk = currentBook else { continue }

            let parts = numbers.components(separatedBy: CharacterSet(charactersIn: "–-"))
            let startPart = parts[0]
            guard let start = Int(startPart.split(separator: ":")[0]) else { continue }
            var end = start
            if parts.count > 1 {
                let endPart = parts[1]
                if endPart.contains(":") {
                    end = Int(endPart.split(separator: ":")[0]) ?? start
                } else if !startPart.contains(":") {
                    end = Int(endPart) ?? start   // "1–4" = capítulos 1 a 4
                }
            }
            for c in start...max(start, end) where c >= 1 && c <= bk.chapters {
                let target = ChapterTarget(bookID: bk.id, chapter: c)
                if !result.contains(target) { result.append(target) }
            }
        }
        return result
    }
}

// MARK: - Datas

enum DevotionalDates {
    static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static let longFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "EEEE, d 'de' MMMM 'de' yyyy"
        return f
    }()

    static func date(_ iso: String) -> Date? { isoFormatter.date(from: iso) }
    static func iso(_ date: Date) -> String { isoFormatter.string(from: date) }
    static func long(_ iso: String) -> String {
        guard let d = date(iso) else { return iso }
        let s = longFormatter.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
