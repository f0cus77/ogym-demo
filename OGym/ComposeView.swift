import SwiftUI
import UIKit
import PhotosUI
import AVFoundation

enum ComposeStart: String, Identifiable {
    case text, photo, scan
    case demoLoading, demoResult, demoError, demoMissing, demoLiveText, demoLiveCode
    var id: String { rawValue }
}

/// Zápis jídla: text, fotka, čárový kód, nebo ručně. Položky naskakují, jak je server posílá.
struct ComposeView: View {
    let start: ComposeStart
    let day: Date

    private enum Stage { case input, loading, result, error, manual }
    private enum Mode: String, CaseIterable, Identifiable {
        case text = "Text", photo = "Fotka"
        var id: String { rawValue }
    }
    private enum Capture: String, Identifiable { case food, label, scanner; var id: String { rawValue } }

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var stage: Stage = .input
    @State private var mode: Mode = .text
    @State private var text = ""
    @State private var lines: [FoodItem] = []
    @State private var comment = ""
    @State private var failure = FoodError(message: "")
    @State private var lastRequest: FoodRequest?
    @State private var running: Task<Void, Never>?
    @State private var capture: Capture?
    @State private var picked: PhotosPickerItem?
    @State private var cameraDenied = false
    @State private var manualName = ""
    @State private var manualKcal = ""
    @State private var manualProtein = ""
    @State private var detent: PresentationDetent = .medium
    @FocusState private var focused: Bool

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .input: input
                case .loading: loading
                case .result: result
                case .error: problem
                case .manual: manual
                }
            }
            .navigationTitle(stage == .manual ? "Zapsat ručně" : "Zapsat jídlo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if stage == .input {
                        Button("Zavřít", systemImage: "xmark") { dismiss() }
                            .tint(Color.ink)
                    } else {
                        Button("Zpět", systemImage: "chevron.backward") { back() }
                            .tint(Color.ink)
                    }
                }
            }
            .fullScreenCover(item: $capture) { target in captureScreen(target) }
            .alert("Appka nemá přístup k foťáku", isPresented: $cameraDenied) {
                Button("Otevřít Nastavení") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                Button("Teď ne", role: .cancel) {}
            } message: {
                Text("Povol ho v Nastavení, nebo jídlo napiš.")
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .task { await begin() }
        .onChange(of: picked) { _, item in load(item) }
        .onDisappear { running?.cancel() }
    }

    // MARK: Obrazovky

    private var input: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Způsob zápisu", selection: $mode.animation(.snappy)) {
                    ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                switch mode {
                case .text: textInput
                case .photo: photoInput
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var textInput: some View {
        VStack(spacing: 14) {
            TextField("Dvě vejce, rohlík a kafe s mlékem", text: $text, axis: .vertical)
                .lineLimit(3...7)
                .focused($focused)
                .padding(16)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                .accessibilityLabel("Co jsi jedl")
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    Button { send(.text(trimmed)) } label: { WideLabel("Spočítat") }
                        .buttonStyle(.glassProminent)
                        .disabled(trimmed.isEmpty)
                    Button { withAnimation(.snappy) { stage = .manual } } label: { WideLabel("Zapsat ručně") }
                        .buttonStyle(.glass)
                        .tint(Color.ink)
                }
            }
        }
    }

    private var photoInput: some View {
        VStack(spacing: 14) {
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    if hasCamera {
                        Button { open(.food) } label: { iconLabel("Vyfotit jídlo", "camera") }
                            .buttonStyle(.glassProminent)
                        Button { open(.scanner) } label: { iconLabel("Naskenovat čárový kód", "barcode.viewfinder") }
                            .buttonStyle(.glass)
                            .tint(Color.ink)
                        Button { open(.label) } label: { iconLabel("Vyfotit etiketu", "text.viewfinder") }
                            .buttonStyle(.glass)
                            .tint(Color.ink)
                    }
                    PhotosPicker(selection: $picked, matching: .images) { iconLabel("Vybrat z fotek", "photo.on.rectangle") }
                        .buttonStyle(.glass)
                        .tint(Color.ink)
                }
            }
            Text("Talíř se rozloží na položky a odhadne se jejich váha. Gramy pak upravíš.")
                .font(.footnote)
                .foregroundStyle(Color.ink.opacity(0.72))
                .multilineTextAlignment(.center)
        }
    }

    private func iconLabel(_ title: String, _ icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }

    private var loading: some View {
        VStack(spacing: 18) {
            SpinningRings(size: 96)
            Text(lastRequest?.isBarcode == true ? "Hledám produkt…" : "Počítám…")
                .font(.headline)
                .foregroundStyle(Color.ink)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var result: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                TotalLine(items: lines)
                ForEach($lines) { $item in
                    AmountRow(item: $item)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if !comment.isEmpty {
                    Text(comment)
                        .font(.footnote)
                        .foregroundStyle(Color.ink.opacity(0.72))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .safeAreaBar(edge: .bottom) {
            Button { save(lines, comment) } label: { WideLabel(running == nil ? "Uložit jídlo" : "Ještě počítám…") }
                .buttonStyle(.glassProminent)
                .disabled(running != nil)
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
        }
    }

    private var problem: some View {
        VStack(spacing: 16) {
            Image(systemName: failure.offline ? "wifi.slash" : (failure.notFound ? "barcode" : "exclamationmark.triangle"))
                .font(.system(size: 34))
                .foregroundStyle(Color.ink.opacity(0.6))
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(failure.message)
                    .font(.headline)
                    .foregroundStyle(Color.ink)
                if failure.notFound {
                    Text("Vyfoť etiketu s výživovými údaji, hodnoty se z ní přečtou.")
                        .font(.subheadline)
                        .foregroundStyle(Color.ink.opacity(0.72))
                }
            }
            .multilineTextAlignment(.center)
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    if failure.notFound {
                        if hasCamera {
                            Button { open(.label) } label: { WideLabel("Vyfotit etiketu") }
                                .buttonStyle(.glassProminent)
                        }
                    } else if let lastRequest {
                        Button { send(lastRequest) } label: { WideLabel("Zkusit znovu") }
                            .buttonStyle(.glassProminent)
                    }
                    Button { withAnimation(.snappy) { stage = .manual } } label: { WideLabel("Zapsat ručně") }
                        .buttonStyle(.glass)
                        .tint(Color.ink)
                }
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var manual: some View {
        Form {
            Section {
                TextField("Název, třeba proteinová tyčinka", text: $manualName)
                numberField("Energie", $manualKcal, "kcal")
                numberField("Bílkoviny", $manualProtein, "g")
            }
            Section {
                Button {
                    let name = manualName.trimmingCharacters(in: .whitespacesAndNewlines)
                    save([FoodItem(name: name.isEmpty ? "Jídlo" : name, unit: "ks", amount: 1,
                                   kcal100: number(manualKcal) * 100, protein100: number(manualProtein) * 100)], "")
                } label: { WideLabel("Uložit jídlo") }
                    .buttonStyle(.glassProminent)
                    .disabled(number(manualKcal) <= 0)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        .scrollContentBackground(.hidden)
    }

    private func numberField(_ title: String, _ value: Binding<String>, _ unit: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField("0", text: value)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                Text(unit).foregroundStyle(Color.muted)
            }
        }
    }

    private func number(_ text: String) -> Double {
        max(0, Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0)
    }

    // MARK: Akce

    private func begin() async {
        FoodAPI.warmUp()
        switch start {
        case .text:
            focused = true
        case .photo, .scan:
            mode = .photo
            // počkat, až panel dojede, jinak iOS foťák neotevře
            try? await Task.sleep(for: .milliseconds(650))
            if hasCamera { open(start == .photo ? .food : .scanner) }
        case .demoLoading:
            lastRequest = .text("ukázka")
            stage = .loading
        case .demoResult:
            lines = [FoodItem(name: "Vejce vařené (2 ks)", amount: 110, kcal100: 151, protein100: 12.5, carbs100: 1),
                     FoodItem(name: "Rohlík", amount: 43, kcal100: 285, protein100: 9, carbs100: 57),
                     FoodItem(name: "Káva s mlékem", unit: "ml", amount: 200, kcal100: 20, protein100: 1.2, carbs100: 1.8)]
            comment = "Ukázkový výsledek. Vejce počítaná jako velikost M."
            stage = .result
        case .demoLiveText:
            send(.text("dvě vejce, rohlík a 250 g tvarohu"))
        case .demoLiveCode:
            send(.barcode("5449000000996"))
        case .demoError:
            lastRequest = .text("ukázka")
            failure = FoodError(message: "Jsi offline. Počítání potřebuje internet.", offline: true)
            stage = .error
        case .demoMissing:
            lastRequest = .barcode("8590000000000")
            failure = FoodError(message: "Tenhle kód databáze nezná.", notFound: true)
            stage = .error
        }
    }

    private func back() {
        running?.cancel()
        running = nil
        withAnimation(.snappy) { stage = .input }
    }

    private func send(_ request: FoodRequest) {
        focused = false
        lastRequest = request
        lines = []
        comment = ""
        withAnimation(.snappy) { stage = .loading }
        running?.cancel()
        running = Task {
            do {
                let note = try await FoodAPI.run(request) { item in
                    withAnimation(.snappy) {
                        lines.append(item)
                        stage = .result
                        if lines.count > 2 { detent = .large }
                    }
                    Haptics.light()
                }
                guard !Task.isCancelled else { return }
                withAnimation(.snappy) { comment = note }
                Haptics.success()
            } catch {
                guard !Task.isCancelled else { return }
                failure = (error as? FoodError) ?? FoodError(message: "Něco se pokazilo. Zkus to znovu.")
                Haptics.error()
                withAnimation(.snappy) { stage = .error }
            }
            running = nil
        }
    }

    private func save(_ items: [FoodItem], _ note: String) {
        withAnimation(.snappy) { store.add(items, comment: note, to: day) }
        Haptics.success()
        dismiss()
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
               let base64 = photoBase64(image) {
                send(.photo(base64, label: false))
            }
            picked = nil
        }
    }

    private func open(_ target: Capture) {
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                cameraDenied = true
                return
            }
            // starší telefon bez živého skeneru vyfotí etiketu
            capture = target == .scanner && !BarcodeScanner.available ? .label : target
        }
    }

    @ViewBuilder private func captureScreen(_ target: Capture) -> some View {
        switch target {
        case .scanner:
            ScannerScreen(
                onCode: { code in
                    capture = nil
                    send(.barcode(code))
                },
                onClose: { capture = nil })
        case .food, .label:
            CameraPicker { image in
                capture = nil
                if let image, let base64 = photoBase64(image) { send(.photo(base64, label: target == .label)) }
            }
            .ignoresSafeArea()
        }
    }
}

/// Čekání: logo, které se točí jako kotouč na ose.
struct SpinningRings: View {
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            LogoRings(size: size, outer: .progress(0.3), inner: 1, off: Color.ink.opacity(0.1)) { DotMark(on: true) }
                .rotationEffect(.degrees(reduceMotion ? 0 : (t * 300).truncatingRemainder(dividingBy: 360)))
        }
        .accessibilityHidden(true)
    }
}
