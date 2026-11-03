//
//  ChatMediaPreparer.swift
//  college-ios-app
//

import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum ChatMediaError: LocalizedError {
    case tooLarge
    case unsupported
    case unreadable

    var errorDescription: String? {
        switch self {
        case .tooLarge: "Файл больше 15 МБ"
        case .unsupported: "Такой файл отправить нельзя"
        case .unreadable: "Не удалось прочитать файл"
        }
    }
}

nonisolated enum ChatMediaPreparer {

    static let maxBytes = 15 * 1024 * 1024
    static let documentExtensions = ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "zip"]
    static let documentTypes = documentExtensions.compactMap { UTType(filenameExtension: $0) }

    private static let maxSide = 1280
    private static let thumbSide = 40
    private static let thumbLimit = 4 * 1024

    @concurrent
    static func prepare(_ media: PickedMedia) async throws -> AttachmentDraft {
        switch media {
        case .image(let data):
            return try image(data)
        case .video(let url):
            defer { try? FileManager.default.removeItem(at: url) }
            return try await video(url)
        case .file(let url):
            return try file(url)
        }
    }

    static func image(_ data: Data) throws -> AttachmentDraft {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = downsampled(source, to: maxSide),
              let jpeg = jpeg(image, quality: 0.8)
        else { throw ChatMediaError.unreadable }
        guard jpeg.count <= maxBytes else { throw ChatMediaError.tooLarge }

        return AttachmentDraft(
            id: UUID(),
            kind: .image,
            fileURL: try write(jpeg, extension: "jpg"),
            name: "IMG_\(Int(Date.now.timeIntervalSince1970)).jpg",
            size: jpeg.count,
            width: image.width,
            height: image.height,
            thumb: thumb(of: image)
        )
    }

    static func video(_ url: URL) async throws -> AttachmentDraft {
        let output = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
        do {
            return try await video(url, exportingTo: output)
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw error
        }
    }

    private static func video(_ url: URL, exportingTo output: URL) async throws -> AttachmentDraft {
        guard let session = AVAssetExportSession(
            asset: AVURLAsset(url: url),
            presetName: AVAssetExportPreset1280x720
        ) else { throw ChatMediaError.unreadable }
        session.shouldOptimizeForNetworkUse = true
        session.metadataItemFilter = .forSharing()
        try await export(session, to: output)

        let size = try fileSize(output)
        guard size <= maxBytes else { throw ChatMediaError.tooLarge }

        let asset = AVURLAsset(url: output)
        let duration = try await asset.load(.duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        let frame = try await generator.image(at: .zero).image

        var draft = AttachmentDraft(
            id: UUID(),
            kind: .video,
            fileURL: output,
            name: "VID_\(Int(Date.now.timeIntervalSince1970)).mp4",
            size: size,
            durationMs: Int(duration.seconds * 1000),
            thumb: thumb(of: frame)
        )
        if let track = try await asset.loadTracks(withMediaType: .video).first {
            let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
            let box = CGRect(origin: .zero, size: natural).applying(transform)
            draft.width = Int(abs(box.width))
            draft.height = Int(abs(box.height))
        }
        return draft
    }

    private static func export(_ session: AVAssetExportSession, to output: URL) async throws {
        let scratch = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        session.directoryForTemporaryFiles = scratch

        nonisolated(unsafe) let exporting = session
        let watcher = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                guard folderSize(scratch) > maxBytes else { continue }
                exporting.cancelExport()
                return true
            }
            return false
        }
        do {
            try await session.export(to: output, as: .mp4)
            watcher.cancel()
        } catch {
            watcher.cancel()
            if await watcher.value { throw ChatMediaError.tooLarge }
            throw error
        }
    }

    static func file(_ url: URL) throws -> AttachmentDraft {
        let ext = url.pathExtension.lowercased()
        guard documentExtensions.contains(ext) else { throw ChatMediaError.unsupported }

        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

        guard try fileSize(url) <= maxBytes else { throw ChatMediaError.tooLarge }

        let copy = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(ext)")
        try FileManager.default.copyItem(at: url, to: copy)
        let size = try fileSize(copy)
        guard size > 0, size <= maxBytes else {
            try? FileManager.default.removeItem(at: copy)
            throw size > 0 ? ChatMediaError.tooLarge : ChatMediaError.unreadable
        }

        return AttachmentDraft(id: UUID(), kind: .file, fileURL: copy, name: name(url.lastPathComponent), size: size)
    }

    static func downsampled(_ source: CGImageSource, to side: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ] as CFDictionary)
    }

    // MARK: - Helpers

    private static func thumb(of image: CGImage) -> Data? {
        let scale = Double(thumbSide) / Double(max(image.width, image.height))
        let width = max(Int(Double(image.width) * scale), 1)
        let height = max(Int(Double(image.height) * scale), 1)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let small = context.makeImage() else { return nil }

        return [0.6, 0.4, 0.2].lazy.compactMap { jpeg(small, quality: $0) }.first { $0.count <= thumbLimit }
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination,
            image,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    private static func write(_ data: Data, extension ext: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).\(ext)")
        try data.write(to: url)
        return url
    }

    private static func fileSize(_ url: URL) throws -> Int {
        try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    }

    private static func folderSize(_ folder: URL) -> Int {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []
        return names.reduce(0) { total, name in
            let attributes = try? FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path())
            return total + ((attributes?[.size] as? NSNumber)?.intValue ?? 0)
        }
    }

    private static func name(_ raw: String) -> String {
        let clean = String(raw.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
            .replacingOccurrences(of: "\\", with: "_")
        guard clean.unicodeScalars.count > 255 else { return clean }
        let ext = (clean as NSString).pathExtension
        return ChatFormat.prefix(clean, scalars: 254 - ext.unicodeScalars.count) + "." + ext
    }
}
