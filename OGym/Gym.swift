import Foundation

// Fakta z o-gym.cz (prosinec 2026). Nic navíc si appka nevymýšlí.

enum Tariff: String, Codable, CaseIterable, Identifiable {
    case base, reduced
    var id: String { rawValue }
    var title: String { self == .base ? "Základní" : "Student / senior" }
}

struct PassOffer: Identifiable, Hashable {
    enum Kind: Hashable { case entries(Int), months(Int) }

    let id: String
    let title: String
    let kind: Kind
    let base: Int
    let reduced: Int
    var best = false

    func price(_ tariff: Tariff) -> Int { tariff == .base ? base : reduced }

    /// Dílky kruhu: 10 vstupů = 10, čtvrtletní = 3.
    var segments: Int {
        switch kind {
        case .entries(let n): return n
        case .months(let m): return m
        }
    }

    /// Cena za jednotku, stejně jako ji počítá jejich web.
    func unitPrice(_ tariff: Tariff) -> String? {
        switch kind {
        case .entries(let n) where n > 1:
            return "\(cz(Double(price(tariff)) / Double(n))) Kč za vstup"
        case .months(let m) where m > 1:
            return "\(cz(Double(price(tariff)) / Double(m))) Kč za měsíc"
        default:
            return nil
        }
    }

    /// Věta, která pomůže vybrat. Počítá se z ceníku.
    func advice(_ tariff: Tariff) -> String {
        let ten = Gym.offers[1]
        switch kind {
        case .entries(1):
            return "Jeden trénink bez závazků."
        case .entries(let n):
            let saved = Gym.offers[0].price(tariff) * n - price(tariff)
            return "Proti jednorázovým ušetříš \(cz(saved)) Kč."
        case .months(let m):
            let perEntry = Double(ten.price(tariff)) / 10
            let from = Int((Double(price(tariff)) / Double(m) / perEntry).rounded(.down)) + 1
            return "Proti 10 vstupům se vyplatí od \(from) tréninků měsíčně."
        }
    }
}

enum Gym {
    static let offers: [PassOffer] = [
        PassOffer(id: "1", title: "Jednorázový vstup", kind: .entries(1), base: 165, reduced: 135),
        PassOffer(id: "10", title: "10 vstupů", kind: .entries(10), base: 1490, reduced: 1290),
        PassOffer(id: "1m", title: "Měsíční", kind: .months(1), base: 1350, reduced: 990),
        PassOffer(id: "3m", title: "Čtvrtletní", kind: .months(3), base: 3690, reduced: 2690),
        PassOffer(id: "6m", title: "Pololetní", kind: .months(6), base: 6490, reduced: 4990),
        PassOffer(id: "12m", title: "Roční", kind: .months(12), base: 12490, reduced: 9250, best: true)
    ]

    static func offer(_ id: String) -> PassOffer { offers.first { $0.id == id } ?? offers[1] }

    static let address = "Dr. M. Horákové 11/76, Liberec 7"
    static let phone = "+420 731 548 553"
    static let phoneURL = URL(string: "tel:+420731548553")
    static let mapURL = URL(string: "https://maps.apple.com/?q=O%27GYM&address=Dr.%20M.%20Hor%C3%A1kov%C3%A9%2011%2F76%2C%20Liberec")
    static let webURL = URL(string: "https://o-gym.cz")
    static let instagramURL = URL(string: "https://www.instagram.com/ogymliberec")

    /// Po až Pá 6 až 22, So a Ne 7 až 21. Poslední vstup hodinu před zavřením.
    static func hours(on date: Date) -> (open: Int, close: Int) {
        let weekday = CzDate.calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7 ? (7, 21) : (6, 22)
    }

    static func status(at date: Date) -> String {
        let cal = CzDate.calendar
        let hour = cal.component(.hour, from: date)
        let today = hours(on: date)
        if hour < today.open { return "Zavřeno, otevírá v \(today.open):00" }
        if hour < today.close { return "Otevřeno do \(today.close):00" }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: date) ?? date
        return "Zavřeno, otevírá zítra v \(hours(on: tomorrow).open):00"
    }
}
