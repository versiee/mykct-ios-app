//
//  ChatMediaCache.swift
//  college-ios-app
//

import AVFoundation
import Foundation
import ImageIO
import UIKit

nonisolated protocol ChatMediaCacheProtocol: Sendable {
    func file(for media: BubbleMedia) async throws -> URL
    func image(for media: BubbleMedia, side: Int) async throws -> UIImage
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage
    func playback(for media: BubbleMedia) -> URL?
    func store(_ file: URL, id: String, name: String)
}

nonisolated final class ChatMediaCache: ChatMediaCacheProtocol {

    private let session = URLSession(configuration: .ephemeral)
    private let directory = FileManager.default
        .urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appending(path: "chat-media", directoryHint: .isDirectory)

    @concurrent
    func file(for media: BubbleMedia) async throws -> URL {
        if let cached = cached(media) { return cached }
        guard let url = media.url else { throw ChatMediaError.unreadable }
        if url.isFileURL { return url }

        let (temporary, response) = try await session.download(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            try? FileManager.default.removeItem(at: temporary)
            throw APIError.statusCode(status, nil)
        }

        let target = location(id: media.id, name: media.name)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: temporary, to: target)
        return target
    }

    @concurrent
    func image(for media: BubbleMedia, side: Int) async throws -> UIImage {
        let url = try await file(for: media)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = ChatMediaPreparer.downsampled(source, to: side)
        else { throw ChatMediaError.unreadable }
        return UIImage(cgImage: image)
    }

    @concurrent
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage {
        guard let url = playback(for: media) else { throw ChatMediaError.unreadable }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: side, height: side)
        return UIImage(cgImage: try await generator.image(at: .zero).image)
    }

    func playback(for media: BubbleMedia) -> URL? {
        cached(media) ?? media.url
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

    private func cached(_ media: BubbleMedia) -> URL? {
        let target = location(id: media.id, name: media.name)
        return FileManager.default.fileExists(atPath: target.path()) ? target : nil
    }

    private func location(id: String, name: String) -> URL {
        directory
            .appending(path: id, directoryHint: .isDirectory)
            .appending(path: name.isEmpty ? "file" : name)
    }
}
