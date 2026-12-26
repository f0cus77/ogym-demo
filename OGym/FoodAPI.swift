import Foundation
import UIKit

/// Co se posílá k rozpoznání.
enum FoodRequest: Equatable {
    case text(String)
    case photo(String, label: Bool)   // JPEG v base64; label = fotka etikety
    case barcode(String)

    var isBarcode: Bool { if case .barcode = self { return true } else { return false } }
}

struct FoodError: Error, Equatable {
    var message: String
    var notFound = false
    var offline = false
}

/// Stejné rozhraní jako kalorická appka Eternity: text a fotku rozloží AI, čárový kód hledá Open Food Facts.
enum FoodAPI {
    private static let base = "https://kcal-topaz.vercel.app/api"

    private struct RemoteItem: Decodable {
        struct Per100: Decodable { let kcal: Double; let protein: Double; let carbs: Double? }
        let name: String
        let unit: String?
        let grams: Double
        let per100g: Per100

        var food: FoodItem {
            FoodItem(name: name, unit: unit ?? "g", amount: grams,
                     kcal100: per100g.kcal, protein100: per100g.protein, carbs100: per100g.carbs ?? 0)
        }
    }

    private struct Line: Decodable {
        let type: String?
        let item: RemoteItem?
        let comment: String?
        let error: String?
        let notFound: Bool?
    }

    /// Probudí funkci na serveru, ať první odhad nečeká na studený start.
    static func warmUp() {
        guard !AppClock.isDemo, let url = URL(string: "\(base)/analyze") else { return }
        Task { _ = try? await URLSession.shared.data(from: url) }
    }

    /// Položky chodí průběžně, vrací se komentář.
    static func run(_ request: FoodRequest, onItem: @MainActor @escaping (FoodItem) -> Void) async throws -> String {
        do {
            switch request {
            case .barcode(let code): return try await barcode(code, onItem: onItem)
            case .text(let text): return try await analyze(["text": text, "mode": "text"], onItem: onItem)
            case .photo(let base64, let label):
                let image: [String: String] = ["data": base64, "mimeType": "image/jpeg"]
                return try await analyze(["image": image, "mode": label ? "label" : "photo"], onItem: onItem)
            }
        } catch let error as FoodError {
            throw error
        } catch let error as URLError {
            let offline = [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(error.code)
            throw FoodError(message: offline ? "Jsi offline. Počítání potřebuje internet." : "Server neodpověděl. Zkus to znovu.", offline: offline)
        } catch {
            throw FoodError(message: "Odpověď se nepodařilo přečíst. Zkus to znovu.")
        }
    }

    private static func analyze(_ body: [String: Any], onItem: @MainActor @escaping (FoodItem) -> Void) async throws -> String {
        guard let url = URL(string: "\(base)/analyze") else { throw URLError(.badURL) }
        var request = URLRequest(url: url, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let ok = (response as? HTTPURLResponse)?.statusCode == 200
        var comment = ""
        var count = 0
        for try await raw in bytes.lines {
            guard let data = raw.data(using: .utf8), let line = try? JSONDecoder().decode(Line.self, from: data) else { continue }
            if let message = line.error { throw FoodError(message: message) }
            if let item = line.item {
                count += 1
                await onItem(item.food)
            }
            if line.type == "done" { comment = line.comment ?? "" }
        }
        guard ok, count > 0 else { throw FoodError(message: "Nic jsem nerozpoznal. Zkus to popsat jinak.") }
        return comment
    }

    private static func barcode(_ code: String, onItem: @MainActor @escaping (FoodItem) -> Void) async throws -> String {
        let digits = code.filter(\.isNumber)
        guard let url = URL(string: "\(base)/barcode?code=\(digits)") else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        let line = try JSONDecoder().decode(Line.self, from: data)
        if let item = line.item, (response as? HTTPURLResponse)?.statusCode == 200 {
            await onItem(item.food)
            return line.comment ?? ""
        }
        throw FoodError(message: line.error ?? "Tenhle kód databáze nezná.", notFound: line.notFound ?? false)
    }
}

/// Fotka pro AI: nejdelší strana 1600 px, JPEG 0,8.
func photoBase64(_ image: UIImage) -> String? {
    let longest = max(image.size.width, image.size.height)
    guard longest > 0 else { return nil }
    let scale = min(1, 1600 / longest)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    return resized.jpegData(compressionQuality: 0.8)?.base64EncodedString()
}
