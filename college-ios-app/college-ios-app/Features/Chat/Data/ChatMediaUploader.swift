//
//  ChatMediaUploader.swift
//  college-ios-app
//

import Foundation

nonisolated enum MultipartForm {

    static func body(fields: [String: String], file: Data, boundary: String) -> Data {
        var body = Data()
        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"file\"\r\n")
        body.append("Content-Type: \(fields["Content-Type"] ?? "application/octet-stream")\r\n\r\n")
        body.append(file)
        body.append("\r\n--\(boundary)--\r\n")
        return body
    }
}

nonisolated final class ChatMediaUploader: Sendable {

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        return URLSession(configuration: configuration)
    }()

    func upload(_ form: UploadForm, file: URL) async throws {
        let boundary = "mykct-\(UUID().uuidString)"
        var request = URLRequest(url: form.url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let body = MultipartForm.body(fields: form.fields, file: try Data(contentsOf: file), boundary: boundary)
        let (data, response) = try await Self.session.upload(for: request, from: body)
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
