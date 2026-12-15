import Foundation
@preconcurrency import JavaScriptCore

/// Each invocation owns an isolated in-memory filesystem. Only bundled assets are visible to kpse.
actor OfflineTeX {
    static let shared = OfflineTeX()

    func compile(source: String, files: [String: Data] = [:], xe: Bool = false) throws -> Data {
        guard !source.isEmpty, source.utf8.count <= 200_000,
              files.values.reduce(0, { $0 + $1.count }) <= 32_000_000 else {
            throw AppError.input("Use a nonempty main file up to 200 KB and project assets up to 32 MB.")
        }
        var folder = Bundle.main.url(forResource: "TeX", withExtension: nil)
        #if SWIFT_PACKAGE
        if folder == nil { folder = Bundle.module.url(forResource: "TeX", withExtension: nil) }
        #endif
        guard let root = folder else { throw AppError.engine("The offline TeX folder is missing.") }
        let assets = try (1...3).reduce(into: [String: Data]()) { files, part in
            let archive = root.appendingPathComponent("packages-\(part).zip")
            try files.merge(ArchiveEngine.readEntries(archive)) { _, _ in
                throw AppError.engine("Duplicate file in bundled TeX packages.")
            }
        }
        let passes = source.contains("\\bibliography") || files.keys.contains(where: { $0.hasSuffix(".bib") }) ? 3 : 2
        var result = try run(xe ? "xetex" : "pdftex", root, assets, Data(source.utf8), files, passes)
        if xe { result = try run("dvipdfm", root, assets, result, files, 1) }
        guard result.starts(with: "%PDF-".utf8) else { throw AppError.engine("TeX produced no PDF.") }
        return result
    }

    private static func array(_ data: Data, in context: JSContext) -> JSValue? {
        let ref = context.jsGlobalContextRef
        guard let typed = JSObjectMakeTypedArray(ref, kJSTypedArrayTypeUint8Array, data.count, nil) else { return nil }
        if !data.isEmpty {
            guard let bytes = JSObjectGetTypedArrayBytesPtr(ref, typed, nil) else { return nil }
            data.copyBytes(to: bytes.assumingMemoryBound(to: UInt8.self), count: data.count)
        }
        return JSValue(jsValueRef: typed, in: context)
    }

    private func run(_ engine: String, _ root: URL, _ assets: [String: Data], _ input: Data,
                     _ files: [String: Data], _ passes: Int) throws -> Data {
        try autoreleasepool {
            guard let context = JSContext() else { throw AppError.engine("JavaScriptCore is unavailable.") }
            let read: @convention(block) (String) -> JSValue? = { name in
                guard let ctx = JSContext.current() else { return nil }
                for suffix in ["", ".otf", ".tfm", ".pfb", ".tec", ".tex", ".sty", ".map", ".bst"] {
                    if let data = assets[name + suffix] { return OfflineTeX.array(data, in: ctx) }
                }
                return JSValue(nullIn: ctx)
            }
            context.setObject(read, forKeyedSubscript: "fetchAsset" as NSString)
            func put(_ data: Data, _ key: String) throws {
                guard let value = Self.array(data, in: context) else { throw AppError.engine("TeX ran out of memory.") }
                context.setObject(value, forKeyedSubscript: key as NSString)
            }
            func evaluate(_ code: String) throws -> JSValue {
                let value = context.evaluateScript(code)
                guard context.exception == nil, let value else {
                    throw AppError.engine(context.exception?.toString() ?? "TeX could not execute.")
                }
                return value
            }
            let url = root.appendingPathComponent("swiftlatex" + engine)
            try put(Data(contentsOf: url.appendingPathExtension("wasm")), "binary")
            let js = try String(contentsOf: url.appendingPathExtension("js"), encoding: .utf8)
            let header = try String(contentsOf: root.appendingPathComponent("env.js"), encoding: .utf8)
            _ = try evaluate(header + js.replacingOccurrences(of: "var Module={};", with: "var Module={instantiateWasm:initWasm};"))
            for (name, data) in files where !name.hasSuffix("/") && !data.isEmpty {
                try Task.checkCancellation()
                guard ArchiveEngine.safePath(name), !name.split(separator: "/").contains(".") else {
                    throw AppError.input("Invalid TeX project path.")
                }
                context.setObject("/work/" + name, forKeyedSubscript: "projectPath" as NSString)
                try put(data, "projectBytes")
                _ = try evaluate("FS.mkdirTree(projectPath.slice(0,projectPath.lastIndexOf('/'))); FS.writeFile(projectPath, projectBytes)")
            }
            try put(input, "input")
            let dvi = engine == "dvipdfm"
            _ = try evaluate(dvi ? "self.mainfile='main.xdv';FS.writeFile('/work/main.xdv',input)" : "FS.writeFile('/work/main.tex',input)")
            for _ in 0..<passes {
                try Task.checkCancellation()
                _ = try evaluate(dvi ? "self.out=null;compilePDFRoutine()" : "self.out=null;compileLaTeXRoutine()")
                guard try evaluate("!!(self.out && self.out.pdf)").toBool() else {
                    let log = try evaluate("try {FS.readFile('/work/main.log',{encoding:'utf8'}).slice(-1600)} catch(e) {self.memlog || 'Compilation failed'}")
                    throw AppError.input(log.toString() ?? "Compilation failed.")
                }
            }
            let value = try evaluate("new Uint8Array(self.out.pdf)")
            let ref = context.jsGlobalContextRef
            guard let array = JSValueToObject(ref, value.jsValueRef, nil) else { throw AppError.engine("Missing TeX output.") }
            let count = JSObjectGetTypedArrayByteLength(ref, array, nil)
            guard count > 0, let bytes = JSObjectGetTypedArrayBytesPtr(ref, array, nil) else {
                throw AppError.engine("Empty TeX output.")
            }
            return Data(bytes: bytes, count: count)
        }
    }
}
