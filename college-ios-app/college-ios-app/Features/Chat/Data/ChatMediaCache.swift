//
//  ChatMediaCache.swift
//  college-ios-app
//

import AVFoundation
import Foundation
import ImageIO
import Synchronization
import UIKit
import UniformTypeIdentifiers

private nonisolated let memoryLimit = 64 * 1024 * 1024
private nonisolated let diskLimit = 300 * 1024 * 1024
private nonisolated let decodableTypes: Set<String> = Set(
    [UTType.jpeg, .png, .heic, .heif, .webP, .gif].map(\.identifier)
)

nonisolated protocol ChatMediaCacheProtocol: Sendable {
    func file(for media: BubbleMedia) async throws -> URL
    func image(for media: BubbleMedia, side: Int) async throws -> UIImage
    func poster(for media: BubbleMedia, side: Int) async throws -> UIImage
    func playback(for media: BubbleMedia) -> URL?
    func store(_ file: URL, id: String, name: String)
    func trim() async
    func removeAll() async
}

nonisolated final class ChatMediaCache: ChatMediaCacheProtocol {

    private let session: URLSession
    private let directory: URL
    private let limit: Int
    private let downloads = Mutex<[String: Task<URL, Error>]>([:])
    nonisolated(unsafe) private let memory: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = memoryLimit
        return cache
    }()
    init(
        session: URLSession = URLSession(configuration: .ephemeral),
        directory: URL = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appending(path: "chat-media", directoryHint: .isDirectory),
        limit: Int = diskLimit
    ) {
        self.session = session
        self.directory = directory
        self.limit = limit
    }

    @concurrent
    func file(for media: BubbleMedia) async throws -> URL {
        if let cached = cached(media) { return cached }
        guard let url = media.url else { throw ChatMediaError.unreadable }
        if url.isFileURL { return url }

        let target = location(id: media.id, name: media.name)
        let download = downloads.withLock { running in
            if let task = running[media.id] { return task }
            let task = Task { try await self.download(url, to: target) }
            running[media.id] = task
            return task
        }
        defer { downloads.withLock { $0[media.id] = nil } }
        return try await download.value
    }

    @concurrent
    private func download(_ url: URL, to target: URL) async throws -> URL {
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
        if FileManager.default.fileExists(atPath: target.path()) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: target)
        }
        protect(target)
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
            protect(saved)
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
        protect(target)
    }

    @concurrent
    func trim() async {
        let files = cachedFiles()
        var total = files.reduce(0) { $0 + $1.size }
        for file in files.sorted(by: { $0.date < $1.date }) where total > limit {
            try? FileManager.default.removeItem(at: file.url)
            total -= file.size
        }
    }

    @concurrent
    func removeAll() async {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }

    private func cachedFiles() -> [(url: URL, size: Int, date: Date)] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys)
        ) else { return [] }
        return enumerator.compactMap { item in
            guard let url = item as? URL,
                  let values = try? url.resourceValues(forKeys: keys),
                  values.isRegularFile == true
            else { return nil }
            return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
    }

    private func protect(_ file: URL) {
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUnlessOpen],
            ofItemAtPath: file.path()
        )
    }

    private func decoded(_ url: URL, side: Int) throws -> UIImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let type = CGImageSourceGetType(source) as String?,
              decodableTypes.contains(type),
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
        guard FileManager.default.fileExists(atPath: target.path()) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: target.path())
        return target
    }

    private func location(id: String, name: String) -> URL {
        directory
            .appending(path: id, directoryHint: .isDirectory)
            .appending(path: name.isEmpty ? "file" : name)
    }
}
