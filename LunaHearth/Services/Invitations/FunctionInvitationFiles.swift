import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Invitation pictures and received invitations, kept on this iPhone only. Like receipt photos they
/// never go into SwiftData, family sync or backups, so a flyer is only ever seen by the people the
/// family sends it to.
actor FunctionInvitationFiles {
    private let root: URL
    init(root: URL = URL.applicationSupportDirectory.appending(path: "FunctionInvitations")) { self.root = root }

    /// Shrinks a chosen picture to at most 1600 px and re-encodes it, which drops GPS and other metadata.
    func compress(_ data: Data) throws -> Data {
        guard data.count <= 20_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw InvitationError.unreadable }
        for quality in [0.75, 0.6, 0.45] {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw InvitationError.unreadable
            }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw InvitationError.unreadable }
            if output.length <= 1_000_000 { return output as Data }
        }
        throw InvitationError.tooLarge
    }

    private func folder(_ home: UUID) -> URL { root.appending(path: home.uuidString, directoryHint: .isDirectory) }
    private func flyerURL(_ home: UUID, _ function: UUID) -> URL { folder(home).appending(path: function.uuidString + ".jpg") }
    private func receivedURL(_ home: UUID, _ function: UUID) -> URL { folder(home).appending(path: function.uuidString + ".namillam") }

    private func write(_ data: Data, to target: URL) throws {
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        try data.write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private func read(_ target: URL, limit: Int) throws -> Data? {
        guard FileManager.default.fileExists(atPath: target.path) else { return nil }
        let values = try target.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let size = values.fileSize, size <= limit else { throw InvitationError.tooLarge }
        return try Data(contentsOf: target)
    }

    func saveFlyer(_ jpeg: Data, home: UUID, function: UUID) throws {
        guard Self.isJPEG(jpeg), jpeg.count <= InvitationRules.maxFlyerBytes else { throw InvitationError.unreadable }
        try write(jpeg, to: flyerURL(home, function))
    }

    func flyer(home: UUID, function: UUID) throws -> Data? {
        guard let data = try read(flyerURL(home, function), limit: InvitationRules.maxFlyerBytes) else { return nil }
        guard Self.isJPEG(data) else { throw InvitationError.unreadable }
        return data
    }

    func removeFlyer(home: UUID, function: UUID) throws {
        let target = flyerURL(home, function)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
    }

    /// Keeps the invitation a guest received, so its card, menu and reply number stay with the function.
    func saveReceived(_ payload: InvitationPayload, home: UUID, function: UUID) throws {
        try write(InvitationRules.encode(payload), to: receivedURL(home, function))
    }

    func received(home: UUID, function: UUID) throws -> InvitationPayload? {
        guard let data = try read(receivedURL(home, function), limit: InvitationRules.maxFileBytes) else { return nil }
        return try InvitationRules.decode(data)
    }

    func remove(home: UUID, function: UUID) throws {
        for target in [flyerURL(home, function), receivedURL(home, function)] where FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.removeItem(at: target)
        }
    }

    /// Deletes pictures and invitations whose function is gone.
    func prune(home: UUID, keeping functions: Set<UUID>) throws {
        let directory = folder(home)
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            let name = file.deletingPathExtension().lastPathComponent
            if let id = UUID(uuidString: name), functions.contains(id) { continue }
            try FileManager.default.removeItem(at: file)
        }
    }

    func removeAll() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    static func isJPEG(_ data: Data) -> Bool {
        guard !data.isEmpty, let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetType(source) as String? == UTType.jpeg.identifier,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        return width > 0 && height > 0 && width <= 1600 && height <= 1600
    }
}
