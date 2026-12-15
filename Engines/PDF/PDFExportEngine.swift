import Foundation
import PDFKit
import Vision

struct PDFExportEngine {
    static func texts(_ document: PDFDocument) throws -> [String] {
        var pages: [String] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { throw AppError.input("A PDF page could not be read.") }
            if let text = page.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { pages.append(text); continue }
            let image = try PDFEngine.render(page)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate; request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: image).perform([request])
            let observations = (request.results ?? []).sorted {
                if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.015 { return $0.boundingBox.midY > $1.boundingBox.midY }
                return $0.boundingBox.minX < $1.boundingBox.minX
            }
            pages.append(observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n"))
        }
        return pages
    }
    static func convert(_ input: URL, to output: URL, format: String, directory: URL) async throws {
        let document = try PDFEngine.open(input)
        let pages = try texts(document)
        let text = pages.joined(separator: "\n\n--- Page break ---\n\n")
        switch format {
        case "txt", "md": try text.write(to: output, atomically: true, encoding: .utf8)
        case "epub": try EPUBEngine.write(text: text, title: input.deletingPathExtension().lastPathComponent, output: output, directory: directory)
        case "docx": try DocumentEngine.docx(text, to: output, directory: directory)
        default: throw AppError.unsupported("Unsupported PDF export.")
        }
    }
}
