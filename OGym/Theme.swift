import SwiftUI
import UIKit

// Barvy: bílá, černá a jejich červená z webu o-gym.cz. Jediný akcent.
extension Color {
    static let ground = Color.white
    static let plate = Color(red: 0.957, green: 0.957, blue: 0.961)
    static let track = Color(red: 0.910, green: 0.910, blue: 0.922)
    static let ink = Color(red: 0.078, green: 0.078, blue: 0.086)
    static let muted = Color(red: 0.400, green: 0.400, blue: 0.424)
    static let brand = Color(red: 0.804, green: 0.082, blue: 0.169)
}

extension Font {
    /// Čísla a nadpisy. Kulaté O sedí k jejich nápisu.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("Outfit-Bold", size: size, relativeTo: style)
    }
}

enum Haptics {
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func error() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Čeština

/// Číslo po česku: 2 250 nebo 82,4
func cz(_ value: Double, _ fraction: Int = 0) -> String {
    value.formatted(.number.precision(.fractionLength(fraction)).locale(Locale(identifier: "cs_CZ")))
}

func cz(_ value: Int) -> String { cz(Double(value)) }

/// 1 vstup, 2 vstupy, 5 vstupů
func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
    switch abs(n) {
    case 1: return one
    case 2...4: return few
    default: return many
    }
}

enum CzDate {
    static let zone = TimeZone(identifier: "Europe/Prague") ?? .current

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "cs_CZ")
        c.timeZone = zone
        c.firstWeekday = 2
        return c
    }()

    static func text(_ date: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "cs_CZ")
        f.calendar = calendar
        f.timeZone = zone
        f.dateFormat = format
        return f.string(from: date)
    }

    /// Stejné, jen s velkým písmenem na začátku: Čtvrtek 17. 12.
    static func title(_ date: Date, _ format: String) -> String {
        let value = text(date, format)
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    static func inMonth(_ date: Date) -> String {
        let names = ["v lednu", "v únoru", "v březnu", "v dubnu", "v květnu", "v červnu",
                     "v červenci", "v srpnu", "v září", "v říjnu", "v listopadu", "v prosinci"]
        return names[calendar.component(.month, from: date) - 1]
    }

    static func week(of date: Date) -> [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}

/// Čas appky. Screenshoty z CI jedou s pevným datem, ať jsou vždycky stejné.
enum AppClock {
    static let isDemo = ProcessInfo.processInfo.arguments.contains("-demo")
    private static let fixed = CzDate.calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 18, minute: 0)) ?? Date()
    static var now: Date { isDemo ? fixed : Date() }
}
