import Foundation
import PDFKit

struct ConversionEngine {
    static func run(input: URL, category: FileCategory, format: String, directory: URL) async throws -> [URL] {
        let output = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(format)
        switch category {
        case .audio, .video:
            try await MediaEngine.convert(input, to: output, format: format, category: category, directory: directory)
        case .image:
            if format == "pdf" { try PDFEngine.create(images:[input],to:output); return [output] }
            if ["avif","webp"].contains(format) {
                let source = directory.appendingPathComponent(UUID().uuidString+".png")
                try ImageEngine.write(ImageEngine.load(input),to:source,format:"png",quality:1)
                try await MediaEngine.convert(source,to:output,format:format,category:category,directory:directory)
                return [output]
            }
            try ImageEngine.write(ImageEngine.load(input, maxDimension: format == "ico" ? 256 : 24000), to: output, format: format == "jpg" ? "jpeg" : format, quality: 0.9)
        case .slides:
            let pdf = try await DocumentEngine.office(input,format:"pdf",directory:directory)
            if format == "pdf" { return [pdf] }
            return try await run(input:pdf,category:.pdf,format:format,directory:directory)
        case .pdf:
            if ["jpg", "png", "webp","svg"].contains(format) {
                let pdf = input
                let document = try PDFEngine.open(pdf)
                var results: [URL] = []
                for pageIndex in 0..<document.pageCount {
                    try Task.checkCancellation()
                    guard let page = document.page(at: pageIndex) else { throw AppError.engine("A page could not be read.") }
                    let file = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(format)
                    if format == "svg" {
                        let single = directory.appendingPathComponent(UUID().uuidString+".pdf")
                        guard let data = page.dataRepresentation else { throw AppError.engine("Unable to isolate PDF page.") }
                        try data.write(to:single)
                        let vector = try await DocumentEngine.office(single,format:"svg",directory:directory,
                            filter:"svg:draw_svg_Export",inputFilter:"draw_pdf_import")
                        let svg = try String(contentsOf:vector,encoding:.utf8)
                        guard svg.contains("<svg"), svg.contains("</svg>") else { throw AppError.engine("Invalid SVG export.") }
                        try FileManager.default.moveItem(at:vector,to:file)
                        results.append(file)
                        continue
                    }
                    try ImageEngine.write(PDFEngine.render(page), to: file, format: format == "jpg" ? "jpeg" : format, quality: 0.95, dpi: 300)
                    results.append(file)
                }
                return results
            }
            try await PDFExportEngine.convert(input, to: output, format: format, directory: directory)
        case .document, .spreadsheet:
            if input.pathExtension.lowercased() == "pages", await PagesService.available,
               PagesService.isModern(input) {
                let intermediate = ["pdf","png","jpg"].contains(format) ? "pdf" : "docx"
                let exported = directory.appendingPathComponent(UUID().uuidString+"."+intermediate)
                try await PagesService.export(input,to:exported,format:intermediate)
                if format == intermediate { return [exported] }
                return try await run(input:exported,category:intermediate == "pdf" ? .pdf : .document,format:format,directory:directory)
            }
            if category == .document && ["pdf","png","jpg"].contains(format) {
                let pdf: URL
                if ["docx","pages","rtf"].contains(input.pathExtension.lowercased()) {
                    pdf = try await DocumentEngine.office(input,format:"pdf",directory:directory)
                } else {
                    pdf = directory.appendingPathComponent(UUID().uuidString+".pdf")
                    try await DocumentEngine.convert(input,to:pdf,format:"pdf",category:category,directory:directory)
                }
                if format == "pdf" { return [pdf] }
                return try await run(input:pdf,category:.pdf,format:format,directory:directory)
            }
            try await DocumentEngine.convert(input, to: output, format: format, category: category, directory: directory)
        case .subtitle: try SubtitleEngine.convert(input, to: output, format: format)
        case .archive:
            if (try? input.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { try ArchiveEngine.packDirectory(input, to: output, format: format) }
            else { try ArchiveEngine.repack(input, to: output, format: format) }
        case .other: throw AppError.unsupported("This file type has no conversion options.")
        }
        return [output]
    }
}
