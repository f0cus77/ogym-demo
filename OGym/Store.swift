import Foundation
import Observation
import SwiftUI

// MARK: - Permanentka

struct GymPass: Codable, Equatable {
    var offerID: String
    var tariff: Tariff
    var entriesTotal: Int?
    var entriesUsed = 0
    var start: Date
    var end: Date?

    var isEntries: Bool { entriesTotal != nil }
    var entriesLeft: Int { max(0, (entriesTotal ?? 0) - entriesUsed) }

    private func days(from a: Date, to b: Date) -> Int {
        let cal = CzDate.calendar
        return cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    var daysTotal: Int { end.map { max(1, days(from: start, to: $0)) } ?? 0 }
    func daysLeft(_ now: Date) -> Int { end.map { max(0, days(from: now, to: $0)) } ?? 0 }

    func isValid(_ now: Date) -> Bool { isEntries ? entriesLeft > 0 : daysLeft(now) > 0 }

    func ring(_ now: Date) -> RingFill {
        if let total = entriesTotal { return .segments(total: total, filled: entriesLeft) }
        return .progress(Double(daysLeft(now)) / Double(max(1, daysTotal)))
    }

    /// Velké číslo a popisek pod ním.
    func reading(_ now: Date) -> (number: Int, of: String?, caption: String) {
        if let total = entriesTotal {
            let n = entriesLeft
            return (n, "z \(total)", plural(n, "vstup zbývá", "vstupy zbývají", "vstupů zbývá"))
        }
        let n = daysLeft(now)
        return (n, plural(n, "den", "dny", "dní"), end.map { "platí do \(CzDate.text($0, "d. M."))" } ?? "")
    }

    func line(_ now: Date) -> String {
        let n = isEntries ? entriesLeft : daysLeft(now)
        return isEntries
            ? "\(n) \(plural(n, "vstup zbývá", "vstupy zbývají", "vstupů zbývá"))"
            : "\(n) \(plural(n, "den zbývá", "dny zbývají", "dní zbývá"))"
    }
}

// MARK: - Jídlo

struct FoodItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var unit = "g"
    var amount: Double
    var kcal100: Double
    var protein100: Double
    var carbs100: Double = 0

    var kcal: Double { amount / 100 * kcal100 }
    var protein: Double { amount / 100 * protein100 }
    var isPieces: Bool { unit == "ks" }

    var amountText: String {
        let whole = amount.rounded() == amount
        return "\(cz(amount, whole ? 0 : 1)) \(unit)"
    }
}

struct Meal: Codable, Identifiable, Hashable {
    var id = UUID()
    var date: Date
    var items: [FoodItem]
    var comment = ""

    var title: String { items.map(\.name).joined(separator: ", ") }
    var kcal: Double { items.reduce(0) { $0 + $1.kcal } }
    var protein: Double { items.reduce(0) { $0 + $1.protein } }
}

struct Goals: Codable, Equatable {
    var kcal: Double = 2200
    var protein: Double = 140
}

// MARK: - Úložiště (jen v telefonu)

@MainActor
@Observable
final class AppStore {
    private(set) var pass: GymPass?
    private(set) var visits: [Date] = []
    private(set) var meals: [Meal] = []
    private(set) var saved: [Meal] = []
    private(set) var goals = Goals()
    private(set) var lastDeleted: Meal?

    private struct Snapshot: Codable {
        var pass: GymPass?
        var visits: [Date]
        var meals: [Meal]
        var saved: [Meal]
        var goals: Goals
    }

    private let key = "ogym.v1"

    init() {
        guard !AppClock.isDemo,
              let data = UserDefaults.standard.data(forKey: key),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        pass = snap.pass
        visits = snap.visits
        meals = snap.meals
        saved = snap.saved
        goals = snap.goals
    }

    private func persist() {
        guard !AppClock.isDemo else { return }
        let snap = Snapshot(pass: pass, visits: visits, meals: meals, saved: saved, goals: goals)
        if let data = try? JSONEncoder().encode(snap) { UserDefaults.standard.set(data, forKey: key) }
    }

    var isEmpty: Bool { pass == nil && meals.isEmpty && visits.isEmpty }

    // MARK: Permanentka

    /// Stejný druh se přičte (7 vstupů + 10 = 17, měsíc na konec platnosti), jiný druh nahradí starou.
    func activate(_ offer: PassOffer, tariff: Tariff) {
        let now = AppClock.now
        switch offer.kind {
        case .entries(let n):
            if var current = pass, let total = current.entriesTotal, current.entriesLeft > 0 {
                current.entriesTotal = total + n
                current.offerID = offer.id
                current.tariff = tariff
                pass = current
            } else {
                pass = GymPass(offerID: offer.id, tariff: tariff, entriesTotal: n, start: now)
            }
        case .months(let m):
            let running = pass?.end.flatMap { $0 > now ? $0 : nil }
            let end = CzDate.calendar.date(byAdding: .month, value: m, to: running ?? now)
            pass = GymPass(offerID: offer.id, tariff: tariff, entriesTotal: nil,
                           start: running == nil ? now : (pass?.start ?? now), end: end)
        }
        persist()
    }

    /// Co se stane s tou současnou, když si vybere tuhle.
    func effect(of offer: PassOffer) -> String {
        let now = AppClock.now
        switch offer.kind {
        case .entries(let n):
            if let pass, pass.isEntries, pass.entriesLeft > 0 {
                let sum = pass.entriesLeft + n
                return "Přičte se k tvým \(pass.entriesLeft). Budeš mít \(sum) \(plural(sum, "vstup", "vstupy", "vstupů"))."
            }
            if let pass, let end = pass.end, pass.isValid(now) {
                return "Nahradí permanentku, která platí do \(CzDate.text(end, "d. M. yyyy"))."
            }
            return n == 1 ? "Platí na jeden trénink." : "Každý vstup ubere jeden dílek kruhu."
        case .months(let m):
            if let pass, pass.isEntries, pass.entriesLeft > 0 {
                return "Nahradí \(pass.entriesLeft) \(plural(pass.entriesLeft, "zbývající vstup", "zbývající vstupy", "zbývajících vstupů"))."
            }
            let from = pass?.end.flatMap { $0 > now ? $0 : nil } ?? now
            let end = CzDate.calendar.date(byAdding: .month, value: m, to: from) ?? now
            return "Platí do \(CzDate.text(end, "d. M. yyyy")), vstupy bez omezení."
        }
    }

    @discardableResult
    func enterGym() -> Bool {
        let now = AppClock.now
        guard var current = pass, current.isValid(now) else { return false }
        if current.isEntries { current.entriesUsed += 1 }
        pass = current
        visits.insert(now, at: 0)
        persist()
        return true
    }

    func trained(on day: Date) -> Bool { visits.contains { CzDate.calendar.isDate($0, inSameDayAs: day) } }
    var visitsThisMonth: Int { visits.filter { CzDate.calendar.isDate($0, equalTo: AppClock.now, toGranularity: .month) }.count }

    // MARK: Jídlo

    func meals(on day: Date) -> [Meal] {
        meals.filter { CzDate.calendar.isDate($0.date, inSameDayAs: day) }.sorted { $0.date > $1.date }
    }

    func kcal(on day: Date) -> Double { meals(on: day).reduce(0) { $0 + $1.kcal } }
    func protein(on day: Date) -> Double { meals(on: day).reduce(0) { $0 + $1.protein } }

    func add(_ items: [FoodItem], comment: String = "", to day: Date) {
        let kept = items.filter { $0.amount > 0 }
        guard !kept.isEmpty else { return }
        let now = AppClock.now
        // zápis do minulého dne dostane poledne, do dneška skutečný čas
        let date = CzDate.calendar.isDate(day, inSameDayAs: now)
            ? now
            : (CzDate.calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
        meals.append(Meal(date: date, items: kept, comment: comment))
        persist()
    }

    func update(_ meal: Meal) {
        guard let i = meals.firstIndex(where: { $0.id == meal.id }) else { return }
        var changed = meal
        changed.items = meal.items.filter { $0.amount > 0 }
        if changed.items.isEmpty { delete(meals[i]) } else { meals[i] = changed; persist() }
    }

    func delete(_ meal: Meal) {
        meals.removeAll { $0.id == meal.id }
        lastDeleted = meal
        persist()
    }

    func undoDelete() {
        if let meal = lastDeleted { meals.append(meal) }
        lastDeleted = nil
        persist()
    }

    func forgetDeleted() { lastDeleted = nil }

    func repeatToday(_ meal: Meal) {
        add(meal.items.map { item in var copy = item; copy.id = UUID(); return copy }, comment: meal.comment, to: AppClock.now)
    }

    func isSaved(_ meal: Meal) -> Bool { saved.contains { $0.title == meal.title } }

    func toggleSaved(_ meal: Meal) {
        if isSaved(meal) { saved.removeAll { $0.title == meal.title } } else { saved.insert(meal, at: 0) }
        persist()
    }

    func set(_ goals: Goals) {
        self.goals = goals
        persist()
    }

    // MARK: Ukázka

    func clear() {
        pass = nil; visits = []; meals = []; saved = []; goals = Goals(); lastDeleted = nil
        persist()
    }

    /// Ukázková data. Hodnoty jídel jsou běžné tabulkové průměry na 100 g.
    func fillSample(offerID: String = "10", used: Int = 3) {
        let cal = CzDate.calendar
        let now = AppClock.now
        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date {
            let day = cal.date(byAdding: .day, value: dayOffset, to: now) ?? now
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        let offer = Gym.offer(offerID)
        switch offer.kind {
        case .entries(let n):
            pass = GymPass(offerID: offerID, tariff: .base, entriesTotal: n, entriesUsed: min(used, n), start: at(-9, 17, 0))
        case .months(let m):
            let start = at(-12, 17, 0)
            pass = GymPass(offerID: offerID, tariff: .base, entriesTotal: nil, start: start,
                           end: cal.date(byAdding: .month, value: m, to: start))
        }
        visits = [at(-1, 17, 42), at(-3, 6, 35), at(-6, 18, 10)]

        let oats = FoodItem(name: "Ovesné vločky", amount: 60, kcal100: 370, protein100: 13, carbs100: 59)
        let banana = FoodItem(name: "Banán", amount: 120, kcal100: 89, protein100: 1.1, carbs100: 20)
        let milk = FoodItem(name: "Polotučné mléko", unit: "ml", amount: 200, kcal100: 47, protein100: 3.3, carbs100: 4.8)
        let chicken = FoodItem(name: "Kuřecí prsa pečená", amount: 180, kcal100: 165, protein100: 31)
        let rice = FoodItem(name: "Rýže vařená", amount: 200, kcal100: 130, protein100: 2.7, carbs100: 28)
        let curd = FoodItem(name: "Polotučný tvaroh", amount: 250, kcal100: 110, protein100: 12, carbs100: 4)
        let eggs = FoodItem(name: "Míchaná vejce", amount: 180, kcal100: 150, protein100: 11, carbs100: 1.5)
        let bread = FoodItem(name: "Žitný chléb", amount: 100, kcal100: 225, protein100: 6, carbs100: 45)
        let salmon = FoodItem(name: "Losos pečený", amount: 170, kcal100: 206, protein100: 22)
        let potatoes = FoodItem(name: "Vařené brambory", amount: 300, kcal100: 77, protein100: 1.9, carbs100: 17)

        func fresh(_ items: [FoodItem], _ factor: Double = 1) -> [FoodItem] {
            items.map { item in
                var copy = item
                copy.id = UUID()
                copy.amount = (item.amount * factor / 5).rounded() * 5
                return copy
            }
        }

        meals = [
            Meal(date: at(0, 7, 40), items: fresh([oats, banana, milk])),
            Meal(date: at(0, 12, 20), items: fresh([chicken, rice])),
            Meal(date: at(0, 15, 30), items: fresh([curd]))
        ]
        for (day, factor) in [(-1, 1.15), (-2, 0.8), (-3, 1.05)] {
            meals.append(Meal(date: at(day, 8, 10), items: fresh([eggs, bread], factor)))
            meals.append(Meal(date: at(day, 12, 45), items: fresh([chicken, rice], factor)))
            meals.append(Meal(date: at(day, 19, 5), items: fresh([salmon, potatoes], factor)))
        }
        saved = [
            Meal(date: now, items: fresh([oats, banana, milk])),
            Meal(date: now, items: fresh([curd]))
        ]
        goals = Goals()
        lastDeleted = nil
        persist()
    }
}
