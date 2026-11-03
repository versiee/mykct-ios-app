//
//  ChatMediaUploader.swift
//  college-ios-app
//

import Foundation

nonisolated enum MultipartForm {

    static func write(fields: [String: String], file: URL, boundary: String, to output: URL) throws {
        var head = Data()
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            head.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        head.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"file\"\r\n")
        head.append("Content-Type: \(fields["Content-Type"] ?? "application/octet-stream")\r\n\r\n")

        guard FileManager.default.createFile(atPath: output.path(), contents: head) else {
            throw ChatMediaError.unreadable
        }
        let writer = try FileHandle(forWritingTo: output)
        defer { try? writer.close() }
        try writer.seekToEnd()

        let reader = try FileHandle(forReadingFrom: file)
        defer { try? reader.close() }
        while let chunk = try reader.read(upToCount: 1 << 20), !chunk.isEmpty {
            try writer.write(contentsOf: chunk)
        }
        try writer.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
    }
}

nonisolated protocol ChatMediaUploaderProtocol: Sendable {
    func upload(_ form: UploadForm, file: URL) async throws
}

nonisolated final class ChatMediaUploader: ChatMediaUploaderProtocol {

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        return URLSession(configuration: configuration)
    }()

    @concurrent
    func upload(_ form: UploadForm, file: URL) async throws {
        let boundary = "mykct-\(UUID().uuidString)"
        var request = URLRequest(url: form.url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let body = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).multipart")
        defer { try? FileManager.default.removeItem(at: body) }
        try MultipartForm.write(fields: form.fields, file: file, boundary: boundary, to: body)
        let (data, response) = try await Self.session.upload(for: request, fromFile: body)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw APIError.statusCode(status, data)
        }
    }
}

private extension Data {
    nonisolated mutating func append(_ text: String) {
        append(Data(text.utf8))
    }
}
