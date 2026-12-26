import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

/// Karta na vstup: červená plocha, logo jako ukazatel, dole kód.
struct CardView: View {
    var startEntered = false

    @Environment(AppStore.self) private var store
    @Environment(UIState.self) private var ui
    @Environment(\.dismiss) private var dismiss
    @State private var entered = false

    private let code = "DEMO-0000-0007"

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let pass = store.pass {
                    card(pass)
                    Spacer(minLength: 0)
                    actions(pass)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxHeight: .infinity)
            .background(Color.ground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zavřít", systemImage: "xmark") { dismiss() }
                        .tint(Color.ink)
                }
            }
            .navigationTitle("Karta na vstup")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { if startEntered { enter() } }
    }

    private func card(_ pass: GymPass) -> some View {
        let reading = pass.reading(AppClock.now)
        let valid = pass.isValid(AppClock.now)
        return VStack(alignment: .leading, spacing: 0) {
            Image("Wordmark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(height: 26)
                .foregroundStyle(.white)
                .accessibilityLabel("O'GYM")
            Spacer(minLength: 24)
            Text(cz(reading.number))
                .font(.display(88, relativeTo: .largeTitle))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(reading.number)))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(pass.isEntries ? reading.caption : "\(reading.of ?? ""), \(reading.caption)")
                .font(.headline)
                .foregroundStyle(.white)
            barcode(valid: valid)
                .padding(.top, 22)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: 520, alignment: .leading)
        .background(alignment: .topTrailing) {
            LogoRings(size: 222, outer: pass.ring(AppClock.now), inner: 1,
                      on: .white, off: .white.opacity(0.26)) { DotMark(on: true, color: .white) }
                .padding(.top, 38)
                .padding(.trailing, 24)
                .accessibilityHidden(true)
        }
        .background(Color.brand)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func barcode(valid: Bool) -> some View {
        VStack(spacing: 8) {
            if entered {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(Color.brand)
                    Text("Vstup zapsaný")
                        .font(.display(24))
                        .foregroundStyle(Color.ink)
                }
                .frame(height: 96)
                .transition(.blurReplace)
            } else {
                if let image = Self.barcodeImage(code) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .frame(height: 72)
                        .opacity(valid ? 1 : 0.18)
                        .accessibilityLabel("Ukázkový čárový kód")
                }
                Text(valid ? code : "Vstupy došly")
                    .font(.footnote.weight(.semibold).monospaced())
                    .foregroundStyle(Color.muted)
                    .frame(height: 16)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder private func actions(_ pass: GymPass) -> some View {
        let valid = pass.isValid(AppClock.now)
        VStack(spacing: 12) {
            GlassEffectContainer(spacing: 10) {
                if entered {
                    Button { dismiss() } label: { WideLabel("Hotovo") }
                        .buttonStyle(.glass)
                        .tint(Color.ink)
                } else if valid {
                    Button { enter() } label: { WideLabel("Zkusit vstup") }
                        .buttonStyle(.glassProminent)
                } else {
                    Button {
                        ui.tab = .passes
                        dismiss()
                    } label: { WideLabel("Vybrat novou permanentku") }
                        .buttonStyle(.glassProminent)
                }
            }
            Text("Ukázkový kód, turniket neotevře.")
                .font(.footnote)
                .foregroundStyle(Color.muted)
        }
    }

    private func enter() {
        withAnimation(.snappy) {
            entered = store.enterGym()
        }
        if entered { Haptics.success() } else { Haptics.error() }
    }

    private static func barcodeImage(_ text: String) -> UIImage? {
        let filter = CIFilter.code128BarcodeGenerator()
        filter.message = Data(text.utf8)
        filter.quietSpace = 0
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 4, y: 4)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
