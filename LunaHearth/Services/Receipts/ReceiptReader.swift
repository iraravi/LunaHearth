import Foundation
import CoreGraphics

/// The one path from receipt photos to review lines.
///
/// 1. Read every page with the layout-aware reader (iOS 26+), then plain OCR with spelling
///    correction off, then the old spelling-corrected OCR, stopping at the first reading whose
///    items add up to the receipt's own printed totals.
/// 2. If none adds up, keep the closest reading (`ReceiptReadingChoice`) and, where the device's
///    Apple model can read images, ask it for a proposal that is used only when it adds up and
///    every amount is backed by printed numbers (`ReceiptModelReadingCheck`).
/// Everything runs on the device; the review screen still needs the person's confirmation.
actor ReceiptReader {
    private let scanner = VisionReceiptScanner()
    /// Plain OCR per page, kept so the layout fallback and the plain pass read each page once.
    private var plainPages: [Int: String] = [:]

    private func plain(_ index: Int, _ image: CGImage) async throws -> String {
        if let cached = plainPages[index] { return cached }
        let text = try await scanner.text(of: image, source: .plain) ?? ""
        plainPages[index] = text
        return text
    }

    func read(pages: [Data]) async throws -> ReceiptScan {
        try FeatureAccess.require(.receipts)
        guard !pages.isEmpty else { throw ReceiptImportError.unreadable }
        let images = try pages.map { try VisionReceiptScanner.image($0) }
        plainPages = [:]

        var readings: [ReceiptReading] = []
        var notes: [String] = []
        for source in ReceiptReadingSource.allCases {
            try Task.checkCancellation()
            var texts: [String] = []
            var available = true
            for index in images.indices {
                switch source {
                case .plain:
                    texts.append(try await plain(index, images[index]))
                case .corrected:
                    texts.append(try await scanner.text(of: images[index], source: .corrected) ?? "")
                case .layout:
                    do {
                        guard let text = try await scanner.text(of: images[index], source: .layout) else { available = false; break }
                        // A page the layout reader could not read falls back to plain OCR for that page.
                        texts.append(text.isEmpty ? try await plain(index, images[index]) : text)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        texts.append(try await plain(index, images[index]))
                        notes.append("Layout reader failed on page \(index + 1); plain OCR used for it.")
                    }
                }
                if !available { break }
            }
            guard available else { notes.append("Layout reader not available on this iOS version."); continue }
            let reading = ReceiptReading(source: source, text: texts.joined(separator: "\n"))
            readings.append(reading)
            if ReceiptReadingChoice.score(reading.text).verified { break }
        }
        guard let chosen = ReceiptReadingChoice.best(readings) else { throw ReceiptImportError.unreadable }

        var scan = try await OnDeviceReceiptExtractionService().extract(text: chosen.reading.text)
        let verified = ReceiptReconciliation.check(lines: scan.lines, text: scan.text) == .verified
        #if RECEIPT_DEBUG
        scan.debugOutput = "READERS: " + readings.map { "\($0.source.label) \(ReceiptReadingChoice.score($0.text).verified ? "adds up" : "doesn't add up")" }
            .joined(separator: "; ") + ". Used: \(chosen.reading.source.label).\n" + notes.map { $0 + "\n" }.joined() + scan.debugOutput
        #endif
        if verified || ProcessInfo.processInfo.arguments.contains("--ui-testing") { return scan }

        // On-device model reads the photo (one page only); OCR's printed totals decide.
        if images.count == 1, try await acceptPhotoReading(images[0], into: &scan, evidence: readings.map(\.text)) { return scan }
        // Opt-in last resort: Apple's model on Private Cloud Compute reads minimized OCR text.
        try await acceptCloudReading(into: &scan, evidence: readings.map(\.text))
        return scan
    }

    private func acceptPhotoReading(_ image: CGImage, into scan: inout ReceiptScan, evidence: [String]) async throws -> Bool {
        switch try await OnDeviceReceiptImageReader().read(image) {
        case .read(let proposals):
            let lines = ReceiptImageProposalRules.lines(proposals, text: scan.text)
            guard ReceiptModelReadingCheck.accepts(lines, text: scan.text, evidence: evidence) else {
                OnDeviceModel.rejected(.aiReceiptNames)
                debug(&scan, "AI PHOTO READING rejected: \(proposals.count) items didn't add up or used amounts not printed on the receipt.")
                return false
            }
            scan.lines = lines
            scan.extractionMessage = "On-device AI read these items from the photo, and they add up to the totals printed on the receipt. Check them before saving."
            OnDeviceModel.succeeded(.aiReceiptNames)
            debug(&scan, "AI PHOTO READING accepted: \(lines.count) items add up and every amount is backed by printed numbers.")
            return true
        case .unavailable(let reason): debug(&scan, "AI PHOTO READING skipped: \(reason).")
        case .failed(let reason): debug(&scan, "AI PHOTO READING failed: \(reason).")
        }
        return false
    }

    private func acceptCloudReading(into scan: inout ReceiptScan, evidence: [String]) async throws {
        switch try await PrivateCloudReceiptReader().read(text: scan.text) {
        case .read(let proposals):
            let lines = ReceiptImageProposalRules.lines(proposals, text: scan.text)
            guard ReceiptModelReadingCheck.accepts(lines, text: scan.text, evidence: evidence) else {
                debug(&scan, "PCC READING rejected: \(proposals.count) items didn't add up or used amounts not printed on the receipt.")
                return
            }
            scan.lines = lines
            scan.extractionMessage = "Apple Private Cloud Compute read these items from the receipt text, and they add up to the totals printed on the receipt. Check them before saving."
            debug(&scan, "PCC READING accepted: \(lines.count) items add up and every amount is backed by printed numbers.")
        case .off: debug(&scan, "PCC READING off.")
        case .unavailable(let reason): debug(&scan, "PCC READING skipped: \(reason).")
        case .limitReached:
            scan.extractionMessage = (scan.extractionMessage.map { $0 + " " } ?? "") + "Today's Private Cloud Compute limit is used up, so only on-device reading was used."
            debug(&scan, "PCC READING skipped: daily limit reached.")
        case .failed(let reason): debug(&scan, "PCC READING failed: \(reason).")
        }
    }

    private func debug(_ scan: inout ReceiptScan, _ line: String) {
        #if RECEIPT_DEBUG
        scan.debugOutput += "\n" + line
        #endif
    }
}
