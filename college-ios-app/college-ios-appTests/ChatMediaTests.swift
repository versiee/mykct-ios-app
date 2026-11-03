//
//  ChatMediaTests.swift
//  college-ios-appTests
//

import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import college_ios_app

private final class SlowFileStub: URLProtocol, @unchecked Sendable {
    static let requests = Mutex(0)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.withLock { $0 += 1 }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { [self] in
            guard let url = request.url,
                  let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
            else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("PDF".utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private func photo(width: Int, height: Int) throws -> Data {
    let context = try #require(CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ))
    context.setFillColor(CGColor(red: 0.4, green: 0.3, blue: 0.9, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = try #require(context.makeImage())

    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func noise(seconds: Int) async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 1280,
        AVVideoHeightKey: 720,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 40_000_000],
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 1280,
        kCVPixelBufferHeightKey as String: 720,
    ])
    writer.add(input)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<(seconds * 30) {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
        let pixels = try #require(buffer)
        CVPixelBufferLockBaseAddress(pixels, [])
        if let base = CVPixelBufferGetBaseAddress(pixels) {
            arc4random_buf(base, CVPixelBufferGetDataSize(pixels))
        }
        CVPixelBufferUnlockBaseAddress(pixels, [])
        adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
    }
    input.markAsFinished()
    await writer.finishWriting()
    return url
}

private func movie(location: String) async throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mov")
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    let item = AVMutableMetadataItem()
    item.identifier = .quickTimeMetadataLocationISO6709
    item.value = location as NSString
    item.dataType = kCMMetadataBaseDataType_UTF8 as String
    writer.metadata = [item]

    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 640,
        AVVideoHeightKey: 360,
    ])
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 640,
        kCVPixelBufferHeightKey as String: 360,
    ])
    writer.add(input)
    #expect(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<30 {
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, try #require(adaptor.pixelBufferPool), &buffer)
        adaptor.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 30))
    }
    input.markAsFinished()
    await writer.finishWriting()
    return url
}

@Suite("Вложения")
struct ChatMediaTests {

    @Test("Поля формы как есть, файл последним")
    func multipart() throws {
        let fields = ["key": "upload/a+b/c==", "policy": "eyJ+/=", "Content-Type": "image/jpeg"]
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "photo.jpg")
        let body = folder.appending(path: "body")
        try Data("JPEG".utf8).write(to: file)

        try MultipartForm.write(fields: fields, file: file, boundary: "XX", to: body)
        let text = String(decoding: try Data(contentsOf: body), as: UTF8.self)

        #expect(text.contains("name=\"key\"\r\n\r\nupload/a+b/c==\r\n"))
        #expect(text.contains("name=\"policy\"\r\n\r\neyJ+/=\r\n"))
        #expect(text.hasSuffix("name=\"file\"; filename=\"file\"\r\nContent-Type: image/jpeg\r\n\r\nJPEG\r\n--XX--\r\n"))
    }

    @Test("Ответ на создание вложения - форма загрузки")
    func uploadForm() throws {
        let dto = try JSONDecoder().decode(AttachmentUploadDTO.self, from: Data(#"""
            {"id": "c2a1", "kind": "image", "mime": "image/jpeg",
             "upload": {"url": "http://localhost:9000/mykct-chat",
                        "fields": {"key": "upload/c2a1", "policy": "abc="},
                        "expires_at": "2026-11-02T12:49:56Z"}}
            """#.utf8))
        let form = try #require(ChatParsing.uploadForm(from: dto))

        #expect(form.attachmentID == "c2a1")
        #expect(form.url.absoluteString == "http://localhost:9000/mykct-chat")
        #expect(form.fields == ["key": "upload/c2a1", "policy": "abc="])
        #expect(form.expiresAt == Date(timeIntervalSince1970: 1_793_623_796))
    }

    @Test("Фото ужимается до 1280 px, превью не больше 4 КБ")
    func preparesPhoto() throws {
        let draft = try ChatMediaPreparer.image(try photo(width: 4000, height: 3000))

        #expect(draft.kind == .image)
        #expect(draft.width == 1280)
        #expect(draft.height == 960)
        #expect(draft.name.hasSuffix(".jpg"))
        #expect(draft.size == (try Data(contentsOf: draft.fileURL)).count)
        #expect((draft.thumb?.count ?? .max) <= 4096)
    }

    @Test("Документ больше 15 МБ отклоняется без копии во временной папке")
    func oversizedDocumentLeavesNoCopy() throws {
        let temporary = FileManager.default.temporaryDirectory
        let folder = temporary.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appending(path: "big.zip")
        try Data(count: ChatMediaPreparer.maxBytes + 1).write(to: source)
        let before = Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path()))

        #expect(throws: ChatMediaError.tooLarge) { try ChatMediaPreparer.file(source) }

        let after = Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path()))
        #expect(after.subtracting(before).filter { $0.hasSuffix(".zip") }.isEmpty)
    }

    @Test("Два открытия одного файла - одна загрузка")
    func singleDownload() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SlowFileStub.self]
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = ChatMediaCache(session: URLSession(configuration: configuration), directory: folder)
        let media = BubbleMedia(attachment: ChatAttachment(
            id: "doc-1", kind: .file, mime: "application/pdf", name: "Методичка.pdf", size: 3, width: nil,
            height: nil, durationMs: nil, thumb: nil, url: URL(string: "https://media.test/doc-1"), urlExpiresAt: nil
        ))

        async let first = cache.file(for: media)
        async let second = cache.file(for: media)
        let files = try await [first, second]

        #expect(files[0] == files[1])
        #expect(SlowFileStub.requests.withLock { $0 } == 1)
        #expect(try Data(contentsOf: files[0]) == Data("PDF".utf8))
    }

    @Test("Кэш медиа сверх предела теряет самые давние файлы, выход стирает всё")
    func cacheLimit() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = ChatMediaCache(directory: folder, limit: 10)
        let files = ["old", "middle", "new"].map { folder.appending(path: $0).appending(path: "\($0).bin") }
        for (index, file) in files.enumerated() {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 1, count: 6).write(to: file)
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: TimeInterval(index * 1000))],
                ofItemAtPath: file.path()
            )
        }

        await cache.trim()
        #expect(files.map { FileManager.default.fileExists(atPath: $0.path()) } == [false, false, true])

        await cache.removeAll()
        #expect(!FileManager.default.fileExists(atPath: folder.path()))
    }

    @Test("Чужой файл декодируется, только если по содержимому это разрешённая картинка")
    func decodesOnlyAllowedTypes() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tiff = folder.appending(path: "photo.jpg")
        let destination = try #require(CGImageDestinationCreateWithURL(tiff as CFURL, UTType.tiff.identifier as CFString, 1, nil))
        let source = try #require(CGImageSourceCreateWithData(try photo(width: 8, height: 8) as CFData, nil))
        CGImageDestinationAddImageFromSource(destination, source, 0, nil)
        #expect(CGImageDestinationFinalize(destination))
        let media = BubbleMedia(attachment: ChatAttachment(
            id: "t1", kind: .image, mime: "image/jpeg", name: "photo.jpg", size: 1, width: nil, height: nil,
            durationMs: nil, thumb: nil, url: tiff, urlExpiresAt: nil
        ))

        await #expect(throws: ChatMediaError.unreadable) {
            try await ChatMediaCache(directory: folder).image(for: media, side: 8)
        }
    }

    @Test("Декодированное фото второй раз берётся из памяти")
    func decodedImageIsCached() async throws {
        let draft = try ChatMediaPreparer.image(try photo(width: 800, height: 600))
        defer { try? FileManager.default.removeItem(at: draft.fileURL) }
        let media = BubbleMedia(draft: draft)
        let cache = ChatMediaCache()

        let first = try await cache.image(for: media, side: 200)
        let second = try await cache.image(for: media, side: 200)

        #expect(first === second)
        #expect(max(first.size.width, first.size.height) == 200)
    }

    @Test("Видео больше 15 МБ отклоняется, экспорт не остаётся во временной папке")
    func oversizedVideo() async throws {
        let source = try await noise(seconds: 5)
        defer { try? FileManager.default.removeItem(at: source) }
        let temporary = FileManager.default.temporaryDirectory
        let before = Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path()))

        await #expect(throws: ChatMediaError.tooLarge) { try await ChatMediaPreparer.video(source) }

        let after = Set(try FileManager.default.contentsOfDirectory(atPath: temporary.path()))
        #expect(after.subtracting(before).filter { $0.hasSuffix(".mp4") }.isEmpty)
    }

    @Test("Видео уходит без геометки съёмки")
    func videoDropsLocation() async throws {
        let source = try await movie(location: "+55.7558+037.6173+150.000/")
        defer { try? FileManager.default.removeItem(at: source) }
        #expect(try await !AVURLAsset(url: source).load(.metadata).isEmpty)

        let draft = try await ChatMediaPreparer.video(source)
        defer { try? FileManager.default.removeItem(at: draft.fileURL) }

        #expect(try await AVURLAsset(url: draft.fileURL).load(.metadata).isEmpty)
    }

    @Test("Ссылки в тексте находятся, в том числе без схемы")
    func links() {
        let text = "Пара в Zoom: https://zoom.us/j/123, методичка на it-college.ru/docs"
        let links = ChatFormat.links(in: text)

        #expect(links.map(\.url.absoluteString) == ["https://zoom.us/j/123", "http://it-college.ru/docs"])
        #expect(links.map { String(text[$0.range]) } == ["https://zoom.us/j/123", "it-college.ru/docs"])
        #expect(ChatFormat.links(in: "Без ссылок, просто текст.").isEmpty)
    }

    @Test("Длина в кодовых точках, обрезка целыми символами")
    func scalarLength() {
        #expect(ChatFormat.length("  👍🏽  ") == 2)
        #expect(ChatFormat.prefix("ab👨‍👩‍👧‍👦c", scalars: 5) == "ab")
        #expect(ChatFormat.prefix("ab👨‍👩‍👧‍👦c", scalars: 9) == "ab👨‍👩‍👧‍👦")
    }

    @Test("Подпись вложения без текста")
    func snippet() {
        let file = ChatAttachment(
            id: "1", kind: .file, mime: "application/pdf", name: "Методичка.pdf", size: 10,
            width: nil, height: nil, durationMs: nil, thumb: nil, url: nil, urlExpiresAt: nil
        )
        let message = ChatMessage(chatID: "c1", seq: 1, attachments: [file])

        #expect(ChatFormat.snippet(message) == "Файл")
        #expect(ChatFormat.size(1_572_864) == "1,5 МБ")
        #expect(ChatFormat.size(10_485_760) == "10,0 МБ")
        #expect(ChatFormat.duration(milliseconds: 75_000) == "1:15")
    }
}
