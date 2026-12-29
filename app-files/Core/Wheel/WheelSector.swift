import SwiftUI

extension FileOption {
    /// Keep the action's original ID, label and help. Conversions use the
    /// destination's symbol rather than repeating the source icon around the ring.
    var wheelItem: XSItem {
        let icon: String
        switch title {
        case "Move…": icon = "folder"
        case "PDF": icon = "doc.richtext"
        case "PAGES", "DOCX", "ODT": icon = "doc.text"
        case "TXT", "MD": icon = "text.alignleft"
        case "HTML", "SVG": icon = "chevron.left.forwardslash.chevron.right"
        case "PPTX": icon = "rectangle.on.rectangle"
        case "XLSX", "ODS", "TSV", "CSV": icon = "tablecells"
        case "EPUB": icon = "book"
        case "SRT", "VTT": icon = "captions.bubble"
        case "ZIP", "TAR", "GZIP": icon = "archivebox"
        case "MP3", "M4A", "WAV", "FLAC", "OGG", "OPUS", "AIFF", "WMA": icon = "waveform"
        case "JPG", "WEBP", "PNG", "AVIF", "HEIC", "TIFF", "BMP", "GIF": icon = "photo"
        default: icon = symbol
        }
        return XSItem(title: title, symbol: icon, help: unavailableReason ?? note)
    }
}
