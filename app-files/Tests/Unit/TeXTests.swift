import XCTest
import PDFKit
@testable import Miracle

@MainActor final class TeXTests: XCTestCase {
    func testEngines() async throws {
        for xe in [false,true] {
            let bytes = try await OfflineTeX.shared.compile(source: #"\documentclass{article}\begin{document}\input{part/intro} $E=mc^2$\end{document}"#, files:["part/intro.tex":Data("Miracle".utf8)],xe:xe)
            let pdf = try XCTUnwrap(PDFDocument(data:bytes))
            XCTAssertEqual(pdf.pageCount,1)
            XCTAssertTrue(pdf.string?.contains("Miracle") == true, pdf.string ?? "missing text")
        }
    }
    func testSlides() async throws {
        let data = try await OfflineTeX.shared.compile(source: #"\documentclass{beamer}\usepackage{tikz}\begin{document}\begin{frame}{Test}\tikz \draw (0,0) circle (1cm);\end{frame}\end{document}"#)
        XCTAssertEqual(PDFDocument(data:data)?.pageCount,1)
    }
    func testBibliography() async throws {
        let data = try await OfflineTeX.shared.compile(source: #"\documentclass{article}\begin{document}See \cite{a}.\bibliographystyle{plain}\bibliography{refs}\end{document}"#,files:["refs.bib":Data("@book{a,title={Miracle},author={Eswar},publisher={Local},year={2026}}".utf8)])
        let text = PDFDocument(data:data)?.string ?? ""
        XCTAssertTrue(text.contains("Miracle"),text)
    }
    func testMissingPackage() async {
        do {
            _ = try await OfflineTeX.shared.compile(source: #"\documentclass{article}\usepackage{missingexample}\begin{document}Test\end{document}"#)
            XCTFail("Missing packages must fail offline")
        } catch { XCTAssertTrue(error.localizedDescription.contains("missingexample"),error.localizedDescription) }
    }
}
