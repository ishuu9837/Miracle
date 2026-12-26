import SwiftUI

struct TeXEditor: NSViewRepresentable {
    @Binding var text: String
    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        if let view = scroll.documentView as? NSTextView {
            view.isRichText = false
            view.allowsUndo = true
            view.isAutomaticQuoteSubstitutionEnabled = false
            view.isAutomaticDashSubstitutionEnabled = false
            view.isAutomaticTextReplacementEnabled = false
            view.isAutomaticSpellingCorrectionEnabled = false
            view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            view.textContainerInset = NSSize(width: 10, height: 12)
            view.delegate = context.coordinator
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        if let view = scroll.documentView as? NSTextView, view.string != text {
            view.string = text
            view.undoManager?.removeAllActions(withTarget: view)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        init(text: Binding<String>) { _text = text }

        let commands = ["begin", "end", "documentclass", "usepackage", "title", "author", "date",
                        "maketitle", "section", "subsection", "subsubsection", "textbf", "textit",
                        "emph", "item", "includegraphics", "input", "label", "ref", "cite",
                        "bibliography", "bibliographystyle", "frac", "sqrt", "sum", "alpha", "beta",
                        "gamma", "delta", "theta", "lambda", "infty", "frametitle", "draw", "tikz"]
        private var completing = false
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            text = view.string
            guard !completing else { return }
            let range = view.rangeForUserCompletion
            guard range.location != NSNotFound, range.location > 0, range.length >= 2,
                  (text as NSString).character(at: range.location-1) == 92 else { return }
            let prefix = (text as NSString).substring(with: range)
            if commands.contains(where: { $0.hasPrefix(prefix) && $0 != prefix }) {
                completing = true
                defer { completing = false }
                view.complete(nil)
            }
        }
        func textView(_ textView: NSTextView, completions words: [String], forPartialWordRange range: NSRange,
                      indexOfSelectedItem index: UnsafeMutablePointer<Int>?) -> [String] {
            let prefix = (textView.string as NSString).substring(with: range)
            return commands.filter { $0.hasPrefix(prefix) }
        }
    }
}
