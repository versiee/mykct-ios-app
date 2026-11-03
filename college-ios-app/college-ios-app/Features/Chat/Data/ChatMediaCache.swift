//
//  ChatMediaCache.swift
//  college-ios-app
//

import AVFoundation
import Foundation
import ImageIO
import UIKit

private nonisolated let memoryLimit = 64 * 1024 * 1024

nonisolated protocol ChatMediaCacheProtocol: Sendable {
    func file(for media: BubbleMedia) async throws -> URL
    func image(for media: BubbleMedia, side: Int) async throws -> UIImage
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage
    func playback(for media: BubbleMedia) -> URL?
    func store(_ file: URL, id: String, name: String)
}

nonisolated final class ChatMediaCache: ChatMediaCacheProtocol {

    private let session = URLSession(configuration: .ephemeral)
    nonisolated(unsafe) private let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = memoryLimit
        return cache
    }()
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
        let key = "\(media.id)@\(side)" as NSString
        if let image = memory.object(forKey: key) { return image }

        let image = try decoded(try await file(for: media), side: side)
        remember(image, as: key)
        return image
    }

    @concurrent
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage {
        let key = "\(media.id)@poster\(side)" as NSString
        if let image = memory.object(forKey: key) { return image }

        let saved = location(id: media.id, name: "poster-\(side).jpg")
        if let image = try? decoded(saved, side: side) {
            remember(image, as: key)
            return image
        }

        guard let url = playback(for: media) else { throw ChatMediaError.unreadable }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: side, height: side)
        let image = UIImage(cgImage: try await generator.image(at: .zero).image)
        if !url.isFileURL, let data = image.jpegData(compressionQuality: 0.8) {
            try? FileManager.default.createDirectory(
                at: saved.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: saved)
        }
        remember(image, as: key)
        return image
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

    private func decoded(_ url: URL, side: Int) throws -> UIImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = ChatMediaPreparer.downsampled(source, to: side)
        else { throw ChatMediaError.unreadable }
        return UIImage(cgImage: image)
    }

    private func remember(_ image: UIImage, as key: NSString) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        memory.setObject(image, forKey: key, cost: cost)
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
