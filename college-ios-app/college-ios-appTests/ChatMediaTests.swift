//
//  ChatMediaTests.swift
//  college-ios-appTests
//

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import college_ios_app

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

@Suite("Вложения")
struct ChatMediaTests {

    @Test("Поля формы как есть, файл последним")
    func multipart() {
        let fields = ["key": "upload/a+b/c==", "policy": "eyJ+/=", "Content-Type": "image/jpeg"]
        let body = MultipartForm.body(fields: fields, file: Data("JPEG".utf8), boundary: "XX")
        let text = String(decoding: body, as: UTF8.self)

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

    @Test("Подпись вложения без текста")
    func snippet() {
        let file = ChatAttachment(
            id: "1", kind: .file, mime: "application/pdf", name: "Методичка.pdf", size: 10,
            width: nil, height: nil, durationMs: nil, thumb: nil, url: nil, urlExpiresAt: nil
        )
        let message = ChatMessage(chatID: "c1", seq: 1, attachments: [file])

        #expect(ChatFormat.snippet(message) == "Файл")
        #expect(ChatFormat.size(1_572_864) == "1.5 МБ")
        #expect(ChatFormat.duration(milliseconds: 75_000) == "1:15")
    }
}
