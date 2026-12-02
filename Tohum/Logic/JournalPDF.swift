import UIKit

/// Günlüğü PDF olarak dışa aktarma: yazılar tarih sırasıyla, A4 sayfalara bölünür.
/// Fotoğraf ve ses notları PDF'e girmez.
enum JournalPDF {
    struct Entry: Equatable {
        var date: Date
        var mood: String
        var prompt: String
        var text: String
    }

    /// Yazısı ya da ruh hali olan kayıtlar, eskiden yeniye.
    static func printable(_ entries: [Entry]) -> [Entry] {
        entries
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.mood.isEmpty }
            .sorted { $0.date < $1.date }
    }

    static func heading(for entry: Entry, locale: Locale = .current) -> String {
        let date = entry.date.formatted(.dateTime.day().month(.wide).year().weekday(.wide).locale(locale))
        guard let mood = JournalMood(rawValue: entry.mood) else { return date }
        return "\(date)  \(mood.emoji) \(mood.label)"
    }

    static func attributedText(entries: [Entry], title: String = String(localized: "Tohum Günlüğü")) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 6
        paragraph.lineSpacing = 2
        func add(_ text: String, font: UIFont, color: UIColor = .black) {
            result.append(NSAttributedString(
                string: text + "\n",
                attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
            ))
        }
        add(title, font: .systemFont(ofSize: 24, weight: .bold))
        let list = printable(entries)
        if list.isEmpty {
            add(String(localized: "Henüz günlük yazısı yok."), font: .systemFont(ofSize: 12), color: .darkGray)
        }
        for entry in list {
            add("", font: .systemFont(ofSize: 6))
            add(heading(for: entry), font: .systemFont(ofSize: 14, weight: .semibold))
            if !entry.prompt.isEmpty {
                add(entry.prompt, font: .italicSystemFont(ofSize: 11), color: .darkGray)
            }
            let text = entry.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                add(text, font: .systemFont(ofSize: 12))
            }
        }
        return result
    }

    /// A4 sayfalara bölünmüş PDF verisi.
    @MainActor
    static func render(entries: [Entry]) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
        let renderer = UIPrintPageRenderer()
        renderer.addPrintFormatter(UISimpleTextPrintFormatter(attributedText: attributedText(entries: entries)), startingAtPageAt: 0)
        // Sayfa boyutu yalnızca bu yolla verilebiliyor (yazıcı olmadan sayfalama).
        renderer.setValue(page, forKey: "paperRect")
        renderer.setValue(page.insetBy(dx: 48, dy: 56), forKey: "printableRect")
        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, page, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for index in 0..<max(1, renderer.numberOfPages) {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: index, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()
        return data as Data
    }
}
