import AppKit
import CoreSpotlight
import Foundation
import LinkPresentation
import UniformTypeIdentifiers
import Vision

public enum EnrichmentService {
    public static func recognizeText(from imageURL: URL, completion: @escaping (String?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            guard let imgData = CryptoVault.shared.readDecrypted(from: imageURL),
                  let nsImage = NSImage(data: imgData),
                  let tiff = nsImage.tiffRepresentation,
                  let ciImage = CIImage(data: tiff) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            let request = VNRecognizeTextRequest { req, _ in
                let observations = req.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                DispatchQueue.main.async {
                    completion(text.isEmpty ? nil : text)
                }
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(ciImage: ciImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { completion(nil) }
            }
        }
    }

    public static func fetchLinkMetadata(
        url: URL,
        storage: StorageService,
        itemID: UUID
    ) {
        DispatchQueue.main.async {
            let provider = LPMetadataProvider()
            provider.timeout = 8.0
            provider.startFetchingMetadata(for: url) { metadata, _ in
                guard let metadata else { return }
                let title = metadata.title

                let group = DispatchGroup()
                var iconFileName: String?
                var previewFileName: String?

                if let iconProvider = metadata.iconProvider {
                    group.enter()
                    loadImageData(from: iconProvider) { pngData in
                        let saved = pngData.flatMap { storage.saveImageData($0) }
                        DispatchQueue.main.async {
                            iconFileName = saved
                            group.leave()
                        }
                    }
                }

                if let imageProvider = metadata.imageProvider {
                    group.enter()
                    loadImageData(from: imageProvider) { pngData in
                        let saved = pngData.flatMap { storage.saveImageData($0) }
                        DispatchQueue.main.async {
                            previewFileName = saved
                            group.leave()
                        }
                    }
                }

                group.notify(queue: .main) {
                    storage.updateLinkMetadata(
                        itemID,
                        title: title,
                        iconFileName: iconFileName,
                        previewImageFileName: previewFileName
                    )
                }
            }
        }
    }

    private static func loadImageData(from provider: NSItemProvider, completion: @escaping (Data?) -> Void) {
        guard provider.canLoadObject(ofClass: NSImage.self) else {
            completion(nil)
            return
        }
        provider.loadObject(ofClass: NSImage.self) { object, _ in
            guard let img = object as? NSImage,
                  let tiff = img.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                completion(nil)
                return
            }
            completion(png)
        }
    }
}

public enum SpotlightIndexer {
    private static let domainID = "com.nick.pasteflow.items"

    public static func index(item: ClipItem) {
        let attributes = CSSearchableItemAttributeSet(contentType: UTType.text)
        attributes.title = item.linkTitle ?? item.title
        attributes.contentDescription = [
            item.textContent,
            item.ocrText,
            item.urlString,
            item.sourceAppName
        ]
        .compactMap { $0 }
        .joined(separator: " — ")

        let searchable = CSSearchableItem(
            uniqueIdentifier: item.id.uuidString,
            domainIdentifier: domainID,
            attributeSet: attributes
        )
        CSSearchableIndex.default().indexSearchableItems([searchable], completionHandler: nil)
    }

    public static func remove(itemID: UUID) {
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [itemID.uuidString], completionHandler: nil)
    }

    public static func remove(itemIDs: [UUID]) {
        guard !itemIDs.isEmpty else { return }
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: itemIDs.map(\.uuidString), completionHandler: nil)
    }

    public static func removeAll() {
        CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: [domainID], completionHandler: nil)
    }
}
