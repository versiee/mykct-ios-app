//
//  ChatMediaCache.swift
//  college-ios-app
//

import AVFoundation
import Foundation
import ImageIO
import UIKit

nonisolated final class ChatMediaCache: Sendable {

    static let shared = ChatMediaCache()

    private let session = URLSession(configuration: .ephemeral)
    private let directory = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "chat-media", directoryHint: .isDirectory)

    @concurrent
    func file(for media: BubbleMedia) async throws -> URL {
        let target = location(id: media.id, name: media.name)
        if FileManager.default.fileExists(atPath: target.path()) { return target }
        guard let url = media.url else { throw ChatMediaError.unreadable }
        if url.isFileURL { return url }

        let (temporary, response) = try await session.download(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            try? FileManager.default.removeItem(at: temporary)
            throw APIError.statusCode(status, nil)
        }

        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temporary, to: target)
        return target
    }

    @concurrent
    func image(for media: BubbleMedia, side: Int) async -> UIImage? {
        guard let url = try? await file(for: media),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = ChatMediaPreparer.downsampled(source, to: side)
        else { return nil }
        return UIImage(cgImage: image)
    }

    @concurrent
    func poster(for media: BubbleMedia, side: Int) async -> UIImage? {
        guard let url = media.url else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: side, height: side)
        guard let frame = try? await generator.image(at: .zero).image else { return nil }
        return UIImage(cgImage: frame)
    }

    func store(_ file: URL, id: String, name: String) {
        let target = location(id: id, name: name)
        guard !FileManager.default.fileExists(atPath: target.path()) else {
            try? FileManager.default.removeItem(at: file)
            return
        }
        try? FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if (try? FileManager.default.moveItem(at: file, to: target)) == nil {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func location(id: String, name: String) -> URL {
        directory
            .appending(path: id, directoryHint: .isDirectory)
            .appending(path: name.isEmpty ? "file" : name)
    }
}
