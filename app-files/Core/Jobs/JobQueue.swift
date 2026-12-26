import Foundation
import PDFKit

struct JobParameters: Sendable {
    var quality: Double = 0.8
    var maxDimension: Int = 1920
    var outputFolder: URL?
    var secret = ""
    var prefix = "File"
    var start = 0.0
    var duration = 10.0
    var channels = 1
    var toolValue = ""
    var imageRecipe: ImageRecipe?
    var photoOverrides:[URL:ImageRecipe]=[:]
    var pagePlan: PagePlan?
    var zipImages=false
    var outputStem:String?
}

/// Serial engine execution bounds memory use; cancellation is checked at every output boundary.
actor JobQueue {
    private let journalRoot: URL
    private let observe: BatchCommit.Observer

    init(journalRoot: URL = CommitJournal.root, observe: @escaping BatchCommit.Observer = { _ in }) {
        self.journalRoot = journalRoot
        self.observe = observe
    }

    func run(option: FileOption, inputs: [URL], parameters: JobParameters,
             progress: @Sendable (Double) async -> Void) async throws -> [URL] {
        guard (0.1...1).contains(parameters.quality), (16...16000).contains(parameters.maxDimension) else {
            throw AppError.input("Choose a valid image quality and a size from 16 to 16,000 pixels.")
        }
        guard !inputs.isEmpty else { throw AppError.input("Choose at least one file.") }
        for url in inputs {
            guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path),
                  ((try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true ||
                   ["pages", "rtfd"].contains(url.pathExtension.lowercased()) || FileCategory.resolve(url) == .archive) else {
                throw AppError.input("A selected file is no longer readable. Choose it again.")
            }
        }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("Miracle-Jobs",isDirectory:true).appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let batch = BatchCommit(root: journalRoot, observe: observe)
        do {
            do {
                // Retire engine intermediates before the first journaled rename.
                defer { try? FileManager.default.removeItem(at: temp) }
                try await prepare(option, inputs, parameters, temp, batch, progress)
            }
            let outputs = try batch.publish()
            await progress(1)
            return outputs
        } catch {
            try batch.discard()
            throw error
        }
    }

    private func prepare(_ option: FileOption, _ inputs: [URL], _ parameters: JobParameters, _ temp: URL,
                         _ batch: BatchCommit, _ progress: @Sendable (Double) async -> Void) async throws {
        func stage(_ file: URL, input: URL, stem: String, ext: String) throws {
            let outputName:String
            if let custom=parameters.outputStem,inputs.count==1 {
                let original=input.deletingPathExtension().lastPathComponent
                let suffix=String(stem.dropFirst(original.count))
                outputName=custom+(suffix.hasPrefix("-page-") ? suffix:"")
            } else {outputName=stem}
            try batch.stage(file, in: parameters.outputFolder ?? input.deletingLastPathComponent(), stem: outputName, ext: ext)
        }
        if let plan=parameters.pagePlan {
            for file in try plan.write(inputs,root:temp) {
                try stage(file,input:inputs[0],stem:file.deletingPathExtension().lastPathComponent,ext:file.pathExtension)
            }
        } else if let recipe = parameters.imageRecipe {
            guard !recipe.suffix.contains("/"),!recipe.suffix.contains(":"),recipe.suffix.utf8.count <= 80 else {
                throw AppError.input("Use a shorter suffix without slashes or colons.")
            }
            let folder=temp.appendingPathComponent("Images")
            if parameters.zipImages {try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)}
            for (index,input) in inputs.enumerated() {
                try Task.checkCancellation()
                let recipe=parameters.photoOverrides[input] ?? recipe
                guard !recipe.suffix.contains("/"),!recipe.suffix.contains(":"),recipe.suffix.utf8.count<=80 else {throw AppError.input("Invalid image suffix.")}
                let target=temp.appendingPathComponent(UUID().uuidString)
                try autoreleasepool {try recipe.render(input,to:target)}
                let stem=input.deletingPathExtension().lastPathComponent+recipe.suffix
                let ext=recipe.format=="jpeg" ? "jpg":recipe.format
                if parameters.zipImages {
                    try FileManager.default.moveItem(at:target,to:folder.appendingPathComponent(String(index+1)+"-"+stem+"."+ext))
                } else {
                    try stage(target,input:input,stem:stem,ext:ext)
                    try FileManager.default.removeItem(at:target)
                }
                await progress(Double(index+1)/Double(inputs.count))
            }
            if parameters.zipImages {
                let archive=temp.appendingPathComponent("Images.zip")
                try ArchiveEngine.zipDirectory(folder,to:archive)
                try stage(archive,input:inputs[0],stem:"Images",ext:"zip")
            }
        } else if case let .context(id) = option.kind {
            let grouped = ["pdf_merge","gen_zip"].contains(id) || FileTools.grouped.contains(id)
            for (i,input) in inputs.enumerated() {
                try Task.checkCancellation()
                let output:URL
                if id.hasPrefix("batch_") {output=try await BatchExports.run(id,input,temp,parameters)}
                else {output=try await NativeTools.run(id, input: input, all: inputs, parameters: parameters, root: temp)}
                let stem = id == "gen_rename" ? parameters.prefix + String(format:"-%03d",i+1) : input.deletingPathExtension().lastPathComponent + "-" + id.split(separator:"_").dropFirst().joined(separator:"-")
                try stage(output,input:input,stem:stem,ext:output.pathExtension)
                try FileManager.default.removeItem(at:output)
                if grouped { break }
                await progress(Double(i+1)/Double(inputs.count))
            }
        } else if option.kind == .imagePDF {
            let target = temp.appendingPathComponent("images.pdf")
            try PDFEngine.create(images: inputs, to: target)
            try stage(target, input: inputs[0], stem: inputs[0].deletingPathExtension().lastPathComponent + "-converted", ext: "pdf")
        } else {
            for (index, input) in inputs.enumerated() {
                try Task.checkCancellation()
                let stem = input.deletingPathExtension().lastPathComponent
                let target = temp.appendingPathComponent(UUID().uuidString)
                switch option.kind {
                case .convert(let category, let format):
                    await progress(.nan)
                    let exported = try await ConversionEngine.run(input: input, category: category, format: format, directory: temp)
                    guard !exported.isEmpty else { throw AppError.engine("No files were produced.") }
                    for (offset, file) in exported.enumerated() {
                        let suffix = exported.count > 1 ? "-page-\(offset + 1)" : "-converted"
                        try stage(file, input: input, stem: stem + suffix, ext: format == "pdfa" ? "pdf" : category == .archive && format == "gz" ? "tar.gz" : format)
                    }
                case .image(let format):
                    let image = try ImageEngine.load(input)
                    try ImageEngine.write(image, to: target, format: format, quality: parameters.quality)
                    try stage(target, input: input, stem: stem + "-converted", ext: format == "jpeg" ? "jpg" : format)
                case .resize, .compress, .rotate:
                    var image = try ImageEngine.load(input, maxDimension: option.kind == .resize ? parameters.maxDimension : 24000)
                    if option.kind == .rotate { image = try ImageEngine.rotate(image) }
                    let format = option.kind == .compress ? "jpeg" : "png"
                    try ImageEngine.write(image, to: target, format: format, quality: parameters.quality)
                    try stage(target, input: input, stem: stem + "-" + option.title.lowercased().replacingOccurrences(of: " ", with: "-"), ext: format == "jpeg" ? "jpg" : format)
                case .pdfText:
                    let document = try PDFEngine.open(input)
                    guard let string = document.string, !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw AppError.unsupported("This PDF has no selectable text. Text recognition is not included yet.")
                    }
                    try string.write(to: target, atomically: true, encoding: .utf8)
                    try stage(target, input: input, stem: stem + "-converted", ext: "txt")
                case .pdfImages, .pdfSplit:
                    let document = try PDFEngine.open(input)
                    guard document.pageCount > 0 else { throw AppError.engine("No pages were produced.") }
                    for pageIndex in 0..<document.pageCount {
                        try Task.checkCancellation()
                        guard let page = document.page(at: pageIndex) else { throw AppError.engine("A PDF page could not be read.") }
                        if option.kind == .pdfImages {
                            try ImageEngine.write(PDFEngine.render(page), to: target, format: "png", quality: 1)
                        } else {
                            let single = PDFDocument(); single.insert(page, at: 0)
                            guard single.write(to: target) else { throw AppError.engine("The PDF page could not be saved.") }
                        }
                        try stage(target, input: input, stem: stem + "-page-\(pageIndex + 1)", ext: option.kind == .pdfImages ? "png" : "pdf")
                        await progress((Double(index) + Double(pageIndex + 1) / Double(document.pageCount)) / Double(inputs.count))
                    }
                default: throw AppError.unsupported("Choose a conversion or editing tool.")
                }
                await progress(Double(index + 1) / Double(inputs.count))
            }
        }
        try Task.checkCancellation()
    }
}
