import SwiftUI
import Observation

enum AppTab: Hashable { case home, passes, food }

@MainActor
@Observable
final class UIState {
    var tab: AppTab = .home
    var showCard = false
    var cardSource = "dot"
    var offerID = "10"
    var tariff: Tariff = .base

    func openCard(from source: String) {
        cardSource = source
        Haptics.light()
        showCard = true
    }
}

@main
struct OGymApp: App {
    var body: some Scene {
        WindowGroup {
            Group {
                if AppClock.isDemo { DemoRoot() } else { RootView(store: AppStore(), ui: UIState()) }
            }
            .tint(Color.brand)
            .environment(\.locale, Locale(identifier: "cs_CZ"))
        }
    }
}

struct RootView: View {
    @State private var store: AppStore
    @State private var ui: UIState
    @Namespace private var cardSpace
    private let options: DemoOptions

    init(store: AppStore, ui: UIState, options: DemoOptions = DemoOptions()) {
        _store = State(initialValue: store)
        _ui = State(initialValue: ui)
        self.options = options
    }

    var body: some View {
        TabView(selection: $ui.tab) {
            Tab("Domů", systemImage: "circle.circle", value: AppTab.home) {
                HomeView(cardSpace: cardSpace, options: options)
            }
            Tab("Permanentky", systemImage: "wallet.pass", value: AppTab.passes) {
                PassesView(cardSpace: cardSpace, options: options)
            }
            Tab("Jídlo", systemImage: "fork.knife", value: AppTab.food) {
                FoodView(cardSpace: cardSpace, options: options)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: $ui.showCard) {
            CardView(startEntered: options.cardEntered)
                .navigationTransition(.zoom(sourceID: ui.cardSource, in: cardSpace))
        }
        .background(ThemeAnchor().accessibilityHidden(true))
        .environment(store)
        .environment(ui)
    }
}

/// Pruh nad tab barem: kolik zbývá a cesta ke kartě. Na hlavní straně ji otevírá tečka v logu.
/// Patří obrazovce, ne tab baru: se systémovým `tabViewBottomAccessory` jen na některých záložkách
/// měnil tab bar při přepnutí šířku a ikony poskočily.
struct PassBar: View {
    /// Každá záložka má vlastní zdroj pro otevření karty.
    let source: String
    let cardSpace: Namespace.ID
    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui

    var body: some View {
        if let pass = store.pass {
            Button { ui.openCard(from: source) } label: {
                HStack(spacing: 12) {
                    LogoRings(size: 28, outer: pass.ring(AppClock.now), inner: 0) { DotMark(on: true) }
                    Text(pass.line(AppClock.now))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Image(systemName: "barcode")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .matchedTransitionSource(id: source, in: cardSpace)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .accessibilityLabel("Karta na vstup, \(pass.line(AppClock.now))")
        }
    }
}
