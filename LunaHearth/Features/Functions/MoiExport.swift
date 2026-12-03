import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Produced only when the person picks Share; nothing is written or sent on its own.
struct MoiPDFExport: Transferable {
    let sheet: MoiExportSheet
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { export in MoiPDFRenderer.render(export.sheet) }
            .suggestedFileName { $0.sheet.fileName + ".pdf" }
    }
}

struct MoiCSVExport: Transferable {
    let sheet: MoiExportSheet
    static var transferRepresentation: some TransferRepresentation {
        // A byte-order mark lets spreadsheet apps read Tamil and other names correctly.
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in Data(("\u{FEFF}" + MoiRules.csv(export.sheet)).utf8) }
            .suggestedFileName { $0.sheet.fileName + ".csv" }
    }
}

/// A printable A4 moi list drawn on device with UIKit; black on white for paper.
/// UIGraphicsPDFRenderer is thread-safe, so sharing can render off the main actor.
enum MoiPDFRenderer {
    static let pageSize = CGSize(width: 595, height: 842)
    private static let margin: CGFloat = 40
    private static let rowHeight: CGFloat = 22
    /// Column widths: No., Name, Village, Relation, Moi, Note.
    private static let columns: [CGFloat] = [32, 128, 96, 72, 104, 83]

    static func render(_ sheet: MoiExportSheet) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        return renderer.pdfData { context in
            var page = 0
            var y: CGFloat = 0
            func newPage() {
                context.beginPage()
                page += 1
                y = margin
                if page == 1 {
                    draw(sheet.title, font: .boldSystemFont(ofSize: 20), in: CGRect(x: margin, y: y, width: pageSize.width - margin * 2, height: 26))
                    y += 28
                    draw(sheet.subtitle, font: .systemFont(ofSize: 11), color: .darkGray, in: CGRect(x: margin, y: y, width: pageSize.width - margin * 2, height: 16))
                    y += 18
                    draw(sheet.summary, font: .boldSystemFont(ofSize: 12), in: CGRect(x: margin, y: y, width: pageSize.width - margin * 2, height: 16))
                    y += 26
                }
                cells(["No.", "Name", "Village", "Relation", "Gift", "Note"], y: y, font: .boldSystemFont(ofSize: 10))
                y += rowHeight
                rule(context.cgContext, y: y - 4, color: .black, width: 1)
                draw("Page \(page)", font: .systemFont(ofSize: 9), color: .gray,
                     in: CGRect(x: margin, y: pageSize.height - margin + 12, width: pageSize.width - margin * 2, height: 12))
            }
            newPage()
            for row in sheet.rows {
                if y + rowHeight > pageSize.height - margin { newPage() }
                let moi = [row.amount > 0 ? MoiRules.money(row.amount, currency: row.currency) : nil, row.gift.isEmpty ? nil : row.gift]
                    .compactMap { $0 }.joined(separator: " + ")
                cells([String(row.number), row.name, row.village, row.relation, moi, row.notes], y: y, font: .systemFont(ofSize: 10))
                y += rowHeight
                rule(context.cgContext, y: y - 4, color: UIColor(white: 0.85, alpha: 1), width: 0.5)
            }
        }
    }

    private static func rule(_ context: CGContext, y: CGFloat, color: UIColor, width: CGFloat) {
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.move(to: CGPoint(x: margin, y: y))
        context.addLine(to: CGPoint(x: pageSize.width - margin, y: y))
        context.strokePath()
    }

    private static func cells(_ values: [String], y: CGFloat, font: UIFont) {
        var x = margin
        for (value, width) in zip(values, columns) {
            draw(value, font: font, in: CGRect(x: x, y: y, width: width - 6, height: rowHeight - 6))
            x += width
        }
    }

    private static func draw(_ text: String, font: UIFont, color: UIColor = .black, in rect: CGRect) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
            .draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }
}
