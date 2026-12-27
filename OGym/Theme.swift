import SwiftUI
import UIKit

// Barvy: bílá, skoro černá a antracit z jejich loga. Žádný barevný akcent.
extension Color {
    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let (day, night) = (ui(light), ui(dark))
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? night : day })
    }

    static let ground = pair(0xFFFFFF, 0x101211)
    static let plate = pair(0xF3F4F3, 0x1F2321)
    static let track = pair(0xE3E5E4, 0x2C302E)
    static let ink = pair(0x1A1C1B, 0xF1F3F2)
    static let muted = pair(0x616664, 0x9DA3A0)
    /// Barva loga, plných dílků a hlavního tlačítka.
    static let brand = pair(0x464A49, 0xDDE1DF)
    /// Text na hlavním tlačítku.
    static let onBrand = pair(0xFFFFFF, 0x101211)
    /// Karta na vstup zůstává tmavá v obou režimech.
    static let card = pair(0x3A3E3D, 0x262A28)
}

extension Font {
    /// Čísla a nadpisy. Kulaté O sedí k jejich nápisu.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("Outfit-Bold", size: size, relativeTo: style)
    }
}

/// Zpomalení animací pro natáčení v simulátoru (`-ogym.pomalu 6`). Bez parametru 1.
enum Slow {
    static let factor: Double = max(1, UserDefaults.standard.double(forKey: "ogym.pomalu"))
}

enum Haptics {
    static func tick(_ strength: Double) { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: strength) }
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
