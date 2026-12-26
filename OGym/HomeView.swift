import SwiftUI

struct HomeView: View {
    let cardSpace: Namespace.ID
    let options: DemoOptions

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var width: CGFloat = 390
    @State private var drawn = false
    @State private var showInfo = false
    @State private var confirmClear = false

    private var ringSize: CGFloat { min(width - 36, 360) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    hero
                    if !store.isEmpty { visits }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
            .background(Color.ground)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .toolbar { barItems }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showInfo) { InfoView() }
            .confirmationDialog("Vymazat permanentku, vstupy i jídla?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Vymazat všechno", role: .destructive) {
                    withAnimation(.snappy) { store.clear() }
                }
            }
        }
        .onAppear {
            guard !drawn else { return }
            showInfo = options.showInfo
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.9)) { drawn = true }
        }
    }

    // MARK: Kruhy

    private var outer: RingFill {
        guard let pass = store.pass else { return .progress(0) }
        let ring = pass.ring(AppClock.now)
        guard !drawn else { return ring }
        switch ring {
        case .segments(let total, _): return .segments(total: total, filled: 0)
        case .progress: return .progress(0)
        }
    }

    private var eaten: Double { store.kcal(on: AppClock.now) }
    private var inner: Double { drawn ? eaten / max(1, store.goals.kcal) : 0 }

    private var hero: some View {
        // Panely leží přes spodek kruhů, aby sklo mělo co lámat.
        VStack(spacing: -48) {
            LogoRings(size: ringSize, outer: outer, inner: inner) { dotButton }
                .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: store.pass)
            if store.isEmpty { emptyPanel } else { readings }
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
                .foregroundStyle(.white)
                .frame(width: side, height: side)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(Color.brand).interactive(), in: .circle)
        .matchedTransitionSource(id: "dot", in: cardSpace)
        .accessibilityLabel(active ? "Ukázat kartu na vstup" : "Vybrat permanentku")
    }

    // MARK: Čísla

    private var readings: some View {
        // Horních 48 bodů panelu patří kruhu pod ním, čísla začínají až pod ním.
        HStack(alignment: .top, spacing: 0) {
            passTile
            Divider().frame(height: 62).padding(.top, 6)
            kcalTile
        }
        .padding(.top, 56)
        .padding(.bottom, 18)
        .glassEffect(options.regularGlass ? .regular.interactive() : .clear.interactive(), in: .rect(cornerRadius: 32))
    }

    private var passTile: some View {
        let reading = store.pass?.reading(AppClock.now)
        let valid = store.pass?.isValid(AppClock.now) == true
        return Button { ui.tab = .passes } label: {
            ReadingTile(which: .outer,
                        number: reading.map { cz($0.number) } ?? "–",
                        suffix: reading?.of,
                        caption: valid ? (reading?.caption ?? "") : "Vybrat permanentku")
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
                        .buttonStyle(.glassProminent)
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
        .padding(.top, 22)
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
                            Text(CzDate.text(date, "EEEE d. M."))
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
                    Text(Gym.status(at: AppClock.now))
                        .font(.caption)
                        .foregroundStyle(Color.muted)
                        .fixedSize()
                }
                .foregroundStyle(Color.ink)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("O'GYM. \(Gym.status(at: AppClock.now)). Otevřít kontakt a otevírací dobu.")
        }
        .sharedBackgroundVisibility(.hidden)

        ToolbarItem(placement: .topBarTrailing) {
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
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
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
