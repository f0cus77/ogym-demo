import SwiftUI

/// Přepínače pro screenshoty z CI: `-demo -screen <název>`. V normálním běhu jsou všechny vypnuté.
struct DemoOptions {
    var showInfo = false
    var cardEntered = false
    var confirmPass = false
    var scrolled = false
    var regularGlass = false
    var compose: ComposeStart?
    var showGoals = false
    var showMeal = false
}

struct DemoRoot: View {
    var body: some View {
        let setup = Self.setup()
        RootView(store: setup.store, ui: setup.ui, options: setup.options)
    }

    @MainActor
    private static func setup() -> (store: AppStore, ui: UIState, options: DemoOptions) {
        let args = ProcessInfo.processInfo.arguments
        let screen = args.firstIndex(of: "-screen").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } ?? "home"
        let store = AppStore()
        let ui = UIState()
        var options = DemoOptions()

        switch screen {
        case "home-empty", "food-empty": break
        case "home-month": store.fillSample(offerID: "1m")
        case "home-used", "card-used": store.fillSample(offerID: "10", used: 10)
        default: store.fillSample()
        }

        switch screen {
        case "info": options.showInfo = true
        case "home-regular": options.regularGlass = true
        case "card", "card-used": ui.showCard = true
        case "card-entered": ui.showCard = true; options.cardEntered = true
        case "passes": ui.tab = .passes
        case "passes-quarter": ui.tab = .passes; ui.offerID = "3m"; ui.tariff = .reduced
        case "passes-year": ui.tab = .passes; ui.offerID = "12m"; options.scrolled = true
        case "passes-confirm": ui.tab = .passes; options.confirmPass = true
        case "food", "food-empty": ui.tab = .food
        case "goals": ui.tab = .food; options.showGoals = true
        case "meal": ui.tab = .food; options.showMeal = true
        case "compose": ui.tab = .food; options.compose = .text
        case "compose-photo": ui.tab = .food; options.compose = .photo
        case "compose-loading": ui.tab = .food; options.compose = .demoLoading
        case "compose-result": ui.tab = .food; options.compose = .demoResult
        case "compose-error": ui.tab = .food; options.compose = .demoError
        case "compose-missing": ui.tab = .food; options.compose = .demoMissing
        case "compose-live-text": ui.tab = .food; options.compose = .demoLiveText
        case "compose-live-code": ui.tab = .food; options.compose = .demoLiveCode
        default: break
        }
        return (store, ui, options)
    }
}
