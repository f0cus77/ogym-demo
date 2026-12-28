import SwiftUI

struct FoodView: View {
    let cardSpace: Namespace.ID
    let options: DemoOptions

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @State private var day = AppClock.now
    @State private var compose: ComposeStart?
    @State private var detail: Meal?
    @State private var showGoals = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isToday: Bool { CzDate.calendar.isDate(day, inSameDayAs: AppClock.now) }
    private var eaten: Double { store.kcal(on: day) }
    private var protein: Double { store.protein(on: day) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    summary
                    WeekStrip(day: $day)
                        .padding(.top, 22)
                    logButtons
                        .padding(.top, 16)
                        .padding(.bottom, 12)
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))

                mealsSection
                if !store.saved.isEmpty { savedSection }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.ground)
            .navigationTitle(isToday ? "Dnes" : CzDate.title(day, "EEEE d. M."))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Denní cíl", systemImage: "slider.horizontal.3") { showGoals = true }
                        .tint(Color.ink)
                }
            }
            .overlay(alignment: .bottom) { undo }
            .safeAreaBar(edge: .bottom) { PassBar(source: "bar-food", cardSpace: cardSpace) }
            .sheet(item: $compose) { start in
                ComposeView(start: start, day: day)
            }
            .sheet(item: $detail) { meal in
                MealView(meal: meal)
            }
            .sheet(isPresented: $showGoals) { GoalsView(goals: store.goals) }
        }
        .onAppear {
            compose = options.compose
            showGoals = options.showGoals
            if options.showMeal { detail = store.meals(on: day).dropFirst().first }
        }
    }

    // MARK: Souhrn dne

    private var summary: some View {
        let left = store.goals.kcal - eaten
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(cz(abs(left)))
                    .font(.display(60, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: left))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(left >= 0 ? "kcal zbývá" : "kcal nad cíl")
                    .font(.headline)
                VStack(alignment: .leading, spacing: 5) {
                    keyLine(.outer, "\(cz(eaten)) z \(cz(store.goals.kcal)) kcal")
                    keyLine(.inner, "\(cz(protein)) z \(cz(store.goals.protein)) g bílkovin")
                }
                .padding(.top, 14)
            }
            .foregroundStyle(Color.ink)
            Spacer(minLength: 0)
            PlateView(size: typeSize.isAccessibilitySize ? 96 : 150,
                      outer: .progress(eaten / max(1, store.goals.kcal)),
                      inner: protein / max(1, store.goals.protein),
                      dot: store.trained(on: day) ? .on : .off,
                      paused: ui.tab != .food || compose != nil)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private func keyLine(_ which: RingKey.Which, _ text: String) -> some View {
        HStack(spacing: 7) {
            RingKey(which: which)
            Text(text)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Color.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Zápis

    private var logButtons: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { compose = .text } label: { WideLabel("Zapsat jídlo") }
                    .primaryGlass()
                iconButton("Vyfotit jídlo", "camera") { compose = .photo }
                iconButton("Naskenovat čárový kód", "barcode.viewfinder") { compose = .scan }
            }
        }
    }

    private func iconButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title3.weight(.medium))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(Color.ink)
        .accessibilityLabel(title)
    }

    // MARK: Seznamy

    @ViewBuilder private var mealsSection: some View {
        let meals = store.meals(on: day)
        Section {
            if meals.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(isToday ? "Dnes ještě nic" : "Ten den nic")
                        .font(.display(24))
                        .foregroundStyle(Color.ink)
                    Text("Napiš třeba „dvě vejce a rohlík“. Kalorie a bílkoviny se dopočítají.")
                        .font(.subheadline)
                        .foregroundStyle(Color.muted)
                }
                .padding(.vertical, 12)
                .listRowSeparator(.hidden)
            }
            ForEach(meals) { meal in
                Button { detail = meal } label: { MealRow(meal: meal, showsTime: true) }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button("Smazat", systemImage: "trash", role: .destructive) { delete(meal) }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Zapsat znovu", systemImage: "arrow.uturn.forward") { again(meal) }
                            .tint(Color.ink)
                    }
                    .contextMenu {
                        Button("Zapsat znovu", systemImage: "arrow.uturn.forward") { again(meal) }
                        Button(store.isSaved(meal) ? "Odebrat z uložených" : "Uložit jídlo",
                               systemImage: store.isSaved(meal) ? "bookmark.slash" : "bookmark") {
                            withAnimation(.snappy) { store.toggleSaved(meal) }
                        }
                        Button("Smazat", systemImage: "trash", role: .destructive) { delete(meal) }
                    }
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24))
    }

    private var savedSection: some View {
        Section {
            ForEach(store.saved) { meal in
                Button { again(meal) } label: {
                    HStack(spacing: 12) {
                        MealRow(meal: meal, showsTime: false)
                        Image(systemName: "plus.circle")
                            .font(.title3)
                            .foregroundStyle(Color.ink)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Zapíše jídlo na dnešek")
                .swipeActions(edge: .trailing) {
                    Button("Odebrat", systemImage: "bookmark.slash", role: .destructive) {
                        withAnimation(.snappy) { store.toggleSaved(meal) }
                    }
                }
            }
        } header: {
            Text("Uložená jídla")
                .font(.display(20))
                .foregroundStyle(Color.ink)
                .textCase(nil)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24))
    }

    private func delete(_ meal: Meal) {
        withAnimation(.snappy) { store.delete(meal) }
        Haptics.light()
    }

    private func again(_ meal: Meal) {
        withAnimation(.snappy) {
            day = AppClock.now
            store.repeatToday(meal)
        }
        Haptics.success()
    }

    @ViewBuilder private var undo: some View {
        if let meal = store.lastDeleted {
            Button {
                withAnimation(.snappy) { store.undoDelete() }
                Haptics.light()
            } label: {
                Label("Vrátit smazané jídlo", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glass)
            .tint(Color.ink)
            .padding(.bottom, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: meal.id) {
                try? await Task.sleep(for: .seconds(5))
                guard !Task.isCancelled else { return }
                withAnimation(.snappy) { store.forgetDeleted() }
            }
        }
    }
}

struct MealRow: View {
    let meal: Meal
    let showsTime: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(meal.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
            Text("\(cz(meal.kcal)) kcal")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color.ink)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let protein = "\(cz(meal.protein)) g bílkovin"
        return showsTime ? "\(CzDate.text(meal.date, "H:mm")), \(protein)" : protein
    }
}

/// Týden jako sedm malých log: vnější kruh kcal, vnitřní bílkoviny, tečka trénink.
struct WeekStrip: View {
    @Binding var day: Date
    @Environment(AppStore.self) private var store

    var body: some View {
        HStack(spacing: 0) {
            ForEach(CzDate.week(of: AppClock.now), id: \.self) { date in
                item(date)
            }
        }
    }

    private func item(_ date: Date) -> some View {
        let cal = CzDate.calendar
        let selected = cal.isDate(date, inSameDayAs: day)
        let future = cal.startOfDay(for: date) > cal.startOfDay(for: AppClock.now)
        let trained = store.trained(on: date)
        return Button {
            Haptics.select()
            withAnimation(.snappy) { day = cal.isDate(date, inSameDayAs: AppClock.now) ? AppClock.now : date }
        } label: {
            VStack(spacing: 7) {
                LogoRings(size: 34,
                          outer: .progress(store.kcal(on: date) / max(1, store.goals.kcal)),
                          inner: store.protein(on: date) / max(1, store.goals.protein)) { DotMark(on: trained) }
                Text(CzDate.text(date, "EEEEEE").lowercased())
                    .font(.footnote.weight(selected ? .bold : .regular))
                    .foregroundStyle(selected ? Color.ink : Color.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                if selected { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.plate) }
            }
            .contentShape(Rectangle())
            .opacity(future ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel("\(CzDate.text(date, "EEEE d. M.")), \(cz(store.kcal(on: date))) kcal\(trained ? ", trénink" : "")")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Úprava jídla

/// Posuvník množství. Krok se počítá tady, iOS by jinak pod posuvník kreslil tečky.
struct AmountRow: View {
    @Binding var item: FoodItem
    @State private var top: Double

    init(item: Binding<FoodItem>) {
        _item = item
        let value = item.wrappedValue
        _top = State(initialValue: value.isPieces ? 5 : max(200, (value.amount * 2.5 / 50).rounded() * 50))
    }

    private var step: Double { item.isPieces ? 0.5 : (top > 600 ? 10 : 5) }

    private var snapped: Binding<Double> {
        Binding(get: { min(item.amount, top) }, set: { item.amount = ($0 / step).rounded() * step })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(item.name)
                    .font(.body.weight(.semibold))
                Spacer(minLength: 0)
                Text("\(cz(item.kcal)) kcal")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }
            HStack(spacing: 14) {
                Slider(value: snapped, in: 0...top)
                    .accessibilityLabel("Množství, \(item.name)")
                    .accessibilityValue(item.amountText)
                Text(item.amountText)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Color.ink.opacity(0.72))
                    .frame(minWidth: 62, alignment: .trailing)
            }
        }
        .foregroundStyle(Color.ink)
        .padding(.vertical, 10)
    }
}

struct TotalLine: View {
    let items: [FoodItem]

    var body: some View {
        let kcal = items.reduce(0) { $0 + $1.kcal }
        let protein = items.reduce(0) { $0 + $1.protein }
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(cz(kcal))
                .font(.display(44, relativeTo: .largeTitle))
                .monospacedDigit()
                .contentTransition(.numericText(value: kcal))
                .animation(.snappy(duration: 0.2), value: kcal)
            Text("kcal").font(.headline)
            Spacer()
            Text("\(cz(protein)) g bílkovin")
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(Color.ink.opacity(0.72))
        }
        .foregroundStyle(Color.ink)
    }
}

struct MealView: View {
    @State var meal: Meal
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var original: Meal?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    TotalLine(items: meal.items)
                    ForEach($meal.items) { $item in AmountRow(item: $item) }
                    if !meal.comment.isEmpty {
                        Text(meal.comment)
                            .font(.footnote)
                            .foregroundStyle(Color.ink.opacity(0.72))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .safeAreaBar(edge: .bottom) {
                if let original, original != meal {
                    Button {
                        withAnimation(.snappy) { store.update(meal) }
                        Haptics.success()
                        dismiss()
                    } label: { WideLabel("Uložit změny") }
                        .primaryGlass()
                        .padding(.horizontal, 24)
                        .padding(.vertical, 8)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: original == meal)
            .navigationTitle(CzDate.title(meal.date, "EEEE H:mm"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                        .tint(Color.ink)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(store.isSaved(meal) ? "Odebrat z uložených" : "Uložit mezi jídla",
                           systemImage: store.isSaved(meal) ? "bookmark.fill" : "bookmark") {
                        withAnimation(.snappy) { store.toggleSaved(meal) }
                        Haptics.light()
                    }
                    .tint(Color.ink)
                    Button("Smazat jídlo", systemImage: "trash") {
                        withAnimation(.snappy) { store.delete(meal) }
                        dismiss()
                    }
                    .tint(Color.ink)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear { if original == nil { original = meal } }
    }
}

// MARK: - Denní cíl

struct GoalsView: View {
    @State var goals: Goals
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                goal("kcal denně", $goals.kcal, 1200...4500, 50)
                goal("g bílkovin denně", $goals.protein, 40...260, 5)
                Spacer(minLength: 0)
                Button {
                    withAnimation(.snappy) { store.set(goals) }
                    Haptics.success()
                    dismiss()
                } label: { WideLabel("Uložit cíl") }
                    .primaryGlass()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            .navigationTitle("Denní cíl")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                        .tint(Color.ink)
                }
            }
        }
        .presentationDetents([.height(400)])
    }

    private func goal(_ caption: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double) -> some View {
        let snapped = Binding<Double>(get: { value.wrappedValue }, set: { value.wrappedValue = ($0 / step).rounded() * step })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(cz(value.wrappedValue))
                    .font(.display(44, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: value.wrappedValue))
                    .animation(.snappy(duration: 0.2), value: value.wrappedValue)
                Text(caption).font(.headline)
            }
            .foregroundStyle(Color.ink)
            Slider(value: snapped, in: range)
                .accessibilityLabel(caption)
                .sensoryFeedback(.selection, trigger: value.wrappedValue)
        }
    }
}
