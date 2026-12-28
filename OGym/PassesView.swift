import SwiftUI

struct PassesView: View {
    let cardSpace: Namespace.ID
    let options: DemoOptions

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @Namespace private var selection
    @State private var confirming: PassOffer?

    private var offer: PassOffer { Gym.offer(ui.offerID) }

    var body: some View {
        @Bindable var ui = ui
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    preview
                    Picker("Cena", selection: $ui.tariff.animation(.snappy)) {
                        ForEach(Tariff.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    offers
                    Text("Ceny z ceníku na o-gym.cz, prosinec 2026. V ukázce se nic neplatí.")
                        .font(.footnote)
                        .foregroundStyle(Color.muted)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
            }
            .defaultScrollAnchor(options.scrolled ? .bottom : .top)
            .background(Color.ground)
            .safeAreaBar(edge: .bottom) { PassBar(source: "bar-passes", cardSpace: cardSpace) }
            .navigationTitle("Permanentky")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $confirming) { offer in
                ConfirmPass(offer: offer, tariff: ui.tariff)
            }
        }
        .sensoryFeedback(.selection, trigger: ui.offerID)
        .onAppear { if options.confirmPass { confirming = offer } }
    }

    // MARK: Vybraná

    private var preview: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(offer.title)
                .font(.display(26))
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(cz(offer.price(ui.tariff)))
                    .font(.display(54, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(offer.price(ui.tariff))))
                Text("Kč").font(.display(24))
            }
            .foregroundStyle(Color.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Text(offer.advice(ui.tariff))
                .font(.subheadline)
                .foregroundStyle(Color.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 190, alignment: .leading)
                .padding(.top, 2)
            Button { confirming = offer } label: {
                Text("Pořídit")
                    .font(.headline)
                    .foregroundStyle(Color.onBrand)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 8)
            }
            .primaryGlass()
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, minHeight: 262, alignment: .leading)
        .background(alignment: .trailing) {
            // Kruh se dělí podle vybrané permanentky.
            PlateView(size: 270, outer: .segments(total: offer.segments, filled: offer.segments), inner: 1,
                      paused: ui.tab != .passes)
                .offset(x: 118)
            .accessibilityHidden(true)
        }
    }

    // MARK: Ceník

    private var offers: some View {
        VStack(spacing: 0) {
            ForEach(Gym.offers) { item in
                row(item)
            }
        }
    }

    private func row(_ item: PassOffer) -> some View {
        let selected = item.id == offer.id
        return Button {
            withAnimation(.smooth(duration: 0.4)) { ui.offerID = item.id }
        } label: {
            HStack(spacing: 14) {
                LogoRings(size: 34, outer: .segments(total: item.segments, filled: selected ? item.segments : 0), inner: 0,
                          off: Color.ink.opacity(0.22)) { DotMark(on: selected) }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(item.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.ink)
                        if item.best {
                            Text("Nejvýhodnější")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.onBrand)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.brand, in: Capsule())
                        }
                    }
                    if let unit = item.unitPrice(ui.tariff) {
                        Text(unit)
                            .font(.footnote)
                            .foregroundStyle(Color.muted)
                    }
                }
                Spacer(minLength: 8)
                Text("\(cz(item.price(ui.tariff))) Kč")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
                    .contentTransition(.numericText(value: Double(item.price(ui.tariff))))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 62)
            .contentShape(RoundedRectangle(cornerRadius: 22))
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.plate)
                        .matchedGeometryEffect(id: "selected", in: selection)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Potvrzení na skleněném panelu.
struct ConfirmPass: View {
    let offer: PassOffer
    let tariff: Tariff

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(offer.title)
                        .font(.display(28))
                        .foregroundStyle(Color.ink)
                    Text("\(cz(offer.price(tariff))) Kč, \(tariff == .base ? "základní cena" : "cena pro studenty a seniory")")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink.opacity(0.72))
                }
                Spacer()
                LogoRings(size: 56, outer: .segments(total: offer.segments, filled: offer.segments), inner: 0,
                          off: Color.ink.opacity(0.14)) { DotMark(on: true) }
                    .accessibilityHidden(true)
            }
            Text(store.effect(of: offer))
                .font(.body)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) { store.activate(offer, tariff: tariff) }
                    Haptics.success()
                    dismiss()
                    ui.tab = .home
                } label: { WideLabel("Aktivovat ukázku") }
                    .primaryGlass()
                Text("Nic se neplatí. V ostré appce by tu byla platba.")
                    .font(.footnote)
                    .foregroundStyle(Color.ink.opacity(0.72))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(24)
        .padding(.top, 6)
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
    }
}
