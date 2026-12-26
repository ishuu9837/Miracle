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
        if format == "epub" {
            let vectors = try await ConversionEngine.run(input:input,category:.pdf,format:"svg",directory:directory)
            try EPUBEngine.fixedLayout(vectors,title:input.deletingPathExtension().lastPathComponent,output:output,directory:directory)
            return
        }
        if ["docx","pages"].contains(format) {
            let result = try await DocumentEngine.office(input,format:"docx",
                directory:directory, inputFilter:"writer_pdf_import")
            if format == "pages" { try await PagesService.convert(result,to:output) }
            else { try FileManager.default.copyItem(at:result,to:output) }
            return
        }
        if format == "pptx" {
            let result = try await DocumentEngine.office(input, format: "pptx", directory: directory,
                filter: "pptx:Impress MS PowerPoint 2007 XML", inputFilter: "impress_pdf_import")
            try FileManager.default.copyItem(at: result, to: output)
            return
        }
        if format == "pdfa" {
            let pdf = try await DocumentEngine.office(input,format:"pdf",directory:directory,filter:#"pdf:draw_pdf_Export:{"SelectPdfVersion":{"type":"long","value":"2"}}"#,inputFilter:"draw_pdf_import")
            try FileManager.default.copyItem(at:pdf,to:output)
            return
        }
        let pages = try texts(document)
        let text = pages.joined(separator: "\n\n--- Page break ---\n\n")
        switch format {
        case "txt", "md": try text.write(to: output, atomically: true, encoding: .utf8)
        case "xlsx":
            let csv = directory.appendingPathComponent("pdf-text-\(UUID().uuidString).csv")
            let rows = pages.enumerated().flatMap { index, page in page.components(separatedBy: "\n").map { "\(index + 1),\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" } }
            try ("Page,Text\n" + rows.joined(separator: "\n")).write(to: csv, atomically: true, encoding: .utf8)
            let result = try await DocumentEngine.office(csv, format: "xlsx", directory: directory)
            try FileManager.default.copyItem(at: result, to: output)
        default: throw AppError.unsupported("Unsupported PDF export.")
        }
    }
}
