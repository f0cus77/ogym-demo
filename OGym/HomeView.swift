import SwiftUI

struct HomeView: View {
    let cardSpace: Namespace.ID
    let options: DemoOptions

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var width: CGFloat = 390
    /// Start: nejdřív celé logo jako na jejich profilovce, pak se rozloží na ukazatel.
    @State private var live = false
    @State private var landed = false
    @State private var lettersUp = false
    @State private var ringFrame = CGRect.zero
    @State private var markFrame = CGRect.zero
    @State private var showInfo = false
    @State private var confirmClear = false

    private var ringSize: CGFloat { min(width - 36, 360) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    hero
                    if !store.isEmpty {
                        visits
                            .opacity(live ? 1 : 0)
                            .offset(y: live ? 0 : 48)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
            .background(Color.ground)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .toolbar { barItems }
            .toolbarVisibility(live ? .visible : .hidden, for: .tabBar)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showInfo) { InfoView() }
            .confirmationDialog("Vymazat permanentku, vstupy i jídla?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Vymazat všechno", role: .destructive) {
                    withAnimation(.snappy) { store.clear() }
                }
            }
        }
        .overlay { if !landed { lockup } }
        .task { await start() }
    }

    // MARK: Start

    private static let small: CGFloat = 0.62
    private static let drop: CGFloat = 78

    private func start() async {
        guard !live else { return }
        guard !reduceMotion else {
            live = true
            landed = true
            showInfo = options.showInfo
            return
        }
        try? await Task.sleep(for: .milliseconds(180 * Slow.factor))
        lettersUp = true
        try? await Task.sleep(for: .milliseconds(820 * Slow.factor))
        withAnimation(.spring(duration: 0.72 * Slow.factor, bounce: 0.12)) { live = true } completion: { landed = true }
        showInfo = options.showInfo
    }

    /// Nápis pod kruhy. Po startu odletí na svoje místo v liště.
    private var lockup: some View {
        let ring = ringSize * Self.small
        let y = ringFrame.midY + Self.drop + ring * 0.69 + ring * 1.24 * WordmarkShapes.ratio / 2
        return GeometryReader { proxy in
            // Lišta je ve vlastním okně a svoje místo nemusí hlásit. Pak se bere, kde nápis v liště vždycky je.
            let guess = CGRect(x: 20, y: proxy.safeAreaInsets.top + 4, width: 19 / WordmarkShapes.ratio, height: 19)
            let target = markFrame.width > 0 && markFrame.minY > 16 ? markFrame : guess
            // Letí jako celek přes měřítko. Přepočet šířky by v letu ořízl poslední písmena.
            RisingWordmark(shown: lettersUp, width: ring * 1.24)
                .scaleEffect(live ? target.width / max(1, ring * 1.24) : 1)
                .foregroundStyle(live ? Color.ink : Color.brand)
                .position(x: live ? target.midX : ringFrame.midX, y: live ? target.midY : y)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Kruhy

    private var outer: RingFill { store.pass?.ring(AppClock.now) ?? .progress(0) }
    private var eaten: Double { store.kcal(on: AppClock.now) }
    private var inner: Double { eaten / max(1, store.goals.kcal) }

    private var hero: some View {
        VStack(spacing: 22) {
            ZStack {
                PlateView(size: ringSize, outer: outer, inner: inner, dot: .button, whole: !live, hero: true,
                          paused: ui.tab != .home || ui.showCard)
                dotButton
            }
            .frame(width: ringSize, height: ringSize)
            .scaleEffect(live ? 1 : Self.small)
            .offset(y: live ? 0 : Self.drop)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !landed { ringFrame = $0 } }
            Group {
                if store.isEmpty { emptyPanel } else { readings }
            }
            .opacity(live ? 1 : 0)
            .offset(y: live ? 0 : 36)
        }
    }

    private var dotButton: some View {
        let side = ringSize * LogoGeometry.dot
        let active = store.pass?.isValid(AppClock.now) == true
        return Button {
            if active { ui.openCard(from: "dot") } else { ui.tab = .passes }
        } label: {
            Image(systemName: active ? "barcode" : "plus")
                .font(.system(size: side * 0.4, weight: .semibold))
                .foregroundStyle(Color.onBrand)
                .contentTransition(.symbolEffect(.replace))
                .opacity(live ? 1 : 0)
                .scaleEffect(live ? 1 : 0.6)
                .frame(width: side, height: side)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Color.brand).interactive(), in: .circle)
        .matchedTransitionSource(id: "dot", in: cardSpace)
        .allowsHitTesting(live)
        .accessibilityLabel(active ? "Ukázat kartu na vstup" : "Vybrat permanentku")
    }

    // MARK: Čísla

    private var readings: some View {
        HStack(alignment: .top, spacing: 0) {
            passTile
            Divider().frame(height: 60).padding(.top, 4)
            kcalTile
        }
        .padding(.vertical, 18)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 28))
    }

    private var passTile: some View {
        let reading = store.pass?.reading(AppClock.now)
        let valid = store.pass?.isValid(AppClock.now) == true
        return Button { ui.tab = .passes } label: {
            ReadingTile(which: .outer,
                        number: reading.map { cz($0.number) } ?? "–",
                        suffix: reading?.of,
                        caption: valid ? (reading?.caption ?? "") : (reading == nil ? "Vybrat permanentku" : "Vybrat novou"))
        }
        .buttonStyle(.plain)
    }

    private var kcalTile: some View {
        let left = store.goals.kcal - eaten
        return Button { ui.tab = .food } label: {
            ReadingTile(which: .inner,
                        number: cz(abs(left)),
                        suffix: nil,
                        caption: left >= 0 ? "kcal dnes zbývá" : "kcal nad cíl")
        }
        .buttonStyle(.plain)
    }

    private var emptyPanel: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("Kruhy jsou zatím prázdné")
                    .font(.display(24))
                    .foregroundStyle(Color.ink)
                Text("Vnější plní permanentka, vnitřní to, co dnes sníš.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            }
            .multilineTextAlignment(.center)
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    Button { ui.tab = .passes } label: { WideLabel("Vybrat permanentku") }
                        .primaryGlass()
                    Button {
                        withAnimation(.snappy) { store.fillSample() }
                        Haptics.success()
                    } label: { WideLabel("Naplnit ukázkou") }
                        .buttonStyle(.glass)
                        .tint(Color.ink)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    // MARK: Vstupy

    private var visits: some View {
        let count = store.visitsThisMonth
        return VStack(alignment: .leading, spacing: 12) {
            Text(count == 0
                 ? "Zatím žádný trénink \(CzDate.inMonth(AppClock.now))"
                 : "\(count) \(plural(count, "trénink", "tréninky", "tréninků")) \(CzDate.inMonth(AppClock.now))")
                .font(.display(24))
                .foregroundStyle(Color.ink)
            if store.visits.isEmpty {
                Text("Vstup se zapíše, když na kartě zkusíš vstup.")
                    .font(.subheadline)
                    .foregroundStyle(Color.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(store.visits.prefix(4).enumerated()), id: \.offset) { index, date in
                        if index > 0 { Divider() }
                        HStack {
                            Text(CzDate.title(date, "EEEE d. M."))
                                .foregroundStyle(Color.ink)
                            Spacer()
                            Text(CzDate.text(date, "H:mm"))
                                .monospacedDigit()
                                .foregroundStyle(Color.muted)
                        }
                        .padding(.vertical, 13)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    // MARK: Lišta

    @ToolbarContentBuilder private var barItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showInfo = true } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Image("Wordmark")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 19)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !landed { markFrame = $0 } }
                        .opacity(landed ? 1 : 0)
                    Text(Gym.status(at: AppClock.now))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .fixedSize()
                        .opacity(live ? 1 : 0)
                }
                .foregroundStyle(Color.ink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("O'GYM. \(Gym.status(at: AppClock.now)). Otevřít kontakt a otevírací dobu.")
        }
        .sharedBackgroundVisibility(.hidden)

        if live {
            ToolbarItem(placement: .topBarTrailing) { ThemeSwitch() }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) { more }
        }
    }

    private var more: some View {
        Menu("Víc", systemImage: "ellipsis") {
            Button("Kontakt a otevírací doba", systemImage: "clock") { showInfo = true }
            Section("Ukázka") {
                Button("10 vstupů, 7 zbývá", systemImage: "circle.dashed") { sample("10", 3) }
                Button("Měsíční permanentka", systemImage: "calendar") { sample("1m", 0) }
                Button("Došlé vstupy", systemImage: "circle") { sample("10", 10) }
            }
            Button("Vymazat všechno", systemImage: "trash", role: .destructive) { confirmClear = true }
        }
        .tint(Color.ink)
    }

    private func sample(_ offerID: String, _ used: Int) {
        withAnimation(.snappy) { store.fillSample(offerID: offerID, used: used) }
        Haptics.success()
    }
}

/// Číslo na skle. Ikona vlevo říká, který kruh ho ukazuje.
struct ReadingTile: View {
    let which: RingKey.Which
    let number: String
    let suffix: String?
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(number)
                    .font(.display(40, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(Color.ink)
                if let suffix {
                    Text(suffix)
                        .font(.headline)
                        .foregroundStyle(Color.ink)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            HStack(spacing: 7) {
                RingKey(which: which)
                Text(caption)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct WideLabel: View {
    let text: String
    let icon: String?
    @Environment(\.onPrimaryGlass) private var primary
    @Environment(\.isEnabled) private var enabled

    init(_ text: String, icon: String? = nil) {
        self.text = text
        self.icon = icon
    }

    var body: some View {
        Group {
            if let icon { Label(text, systemImage: icon) } else { Text(text) }
        }
        .font(.headline)
        .foregroundStyle(primary && enabled ? AnyShapeStyle(Color.onBrand) : AnyShapeStyle(.foreground))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

extension EnvironmentValues {
    /// Popisek leží na hlavním tlačítku. To je ve světlém režimu tmavé a v tmavém světlé.
    @Entry var onPrimaryGlass = false
}

extension View {
    func primaryGlass() -> some View {
        buttonStyle(.glassProminent).environment(\.onPrimaryGlass, true)
    }
}

// MARK: - Kontakt

struct InfoView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Pondělí až pátek", value: "6:00–22:00")
                    LabeledContent("Sobota a neděle", value: "7:00–21:00")
                } header: {
                    Text(Gym.status(at: AppClock.now))
                        .font(.display(22))
                        .foregroundStyle(Color.ink)
                        .textCase(nil)
                } footer: {
                    Text("Poslední vstup je hodinu před zavřením. Svátky ověř na o-gym.cz.")
                }
                Section {
                    link(Gym.address, "map", Gym.mapURL)
                    link(Gym.phone, "phone", Gym.phoneURL)
                    link("o-gym.cz", "safari", Gym.webURL)
                    link("@ogymliberec", "camera", Gym.instagramURL)
                } footer: {
                    Text("Neoficiální ukázka členské appky. S fitkem O'GYM není nijak spojená.")
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Kontakt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                        .tint(Color.ink)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private func link(_ title: String, _ icon: String, _ url: URL?) -> some View {
        if let url {
            Link(destination: url) {
                Label(title, systemImage: icon)
            }
            .foregroundStyle(Color.ink)
        }
    }
}
