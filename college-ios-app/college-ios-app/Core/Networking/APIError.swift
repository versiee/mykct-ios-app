//
//  APIError.swift
//  college-ios-app
//
//  Created by pc on 18.10.2025.
//

import Foundation

nonisolated struct APIErrorBody: Decodable, Sendable {
    let code: String
    let message: String
    let details: [String: String]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = try container.decode(String.self, forKey: .code)
        message = try container.decode(String.self, forKey: .message)
        details = (try? container.decodeIfPresent([String: String].self, forKey: .details)) ?? [:]
    }

    enum CodingKeys: String, CodingKey {
        case code, message, details
    }
}

public enum APIError: LocalizedError, Sendable {
    // Network & Request errors
    case invalidBaseURL
    case requestBuildFailed
    case cancelled
    
    // Response errors
    case decodingFailed
    case unauthorized(message: String?)
    case forbidden(code: String? = nil, message: String? = nil)
    case notFound
    case rateLimited(message: String?, retryAfter: TimeInterval?)
    case server(code: Int)
    case statusCode(Int, Data?)
    case api(code: String, message: String, status: Int, details: [String: String] = [:])
    
    // Transport errors
    case transport(Error)
    case url(URLError)
    
    // Auth specific errors
    case missingRefreshToken
    case refreshFailed
    case keychainError(status: OSStatus)
    
    public static let maxRetryAfter: TimeInterval = 300

    public static func retryAfter(of response: HTTPURLResponse) -> TimeInterval? {
        guard let seconds = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init),
              seconds >= 0
        else { return nil }
        return min(TimeInterval(seconds), maxRetryAfter)
    }

    public static func from(
        statusCode: Int,
        data: Data?,
        retryAfter: TimeInterval? = nil
    ) -> APIError {
        let body = data.flatMap { try? JSONDecoder().decode(APIErrorBody.self, from: $0) }

        switch statusCode {
        case 401: return .unauthorized(message: body?.message)
        case 403: return .forbidden(code: body?.code, message: body?.message)
        case 429: return .rateLimited(message: body?.message, retryAfter: retryAfter)
        default: break
        }

        if let body {
            return .api(code: body.code, message: body.message, status: statusCode, details: body.details)
        }

        switch statusCode {
        case 404: return .notFound
        case 500...599: return .server(code: statusCode)
        default: return .statusCode(statusCode, data)
        }
    }

    public var code: String? {
        switch self {
        case .forbidden(let code, _): code
        case .api(let code, _, _, _): code
        default: nil
        }
    }

    public var details: [String: String] {
        if case .api(_, _, _, let details) = self { return details }
        return [:]
    }

    public var errorDescription: String? {
        switch self {
        case .invalidBaseURL: return "Неверный адрес сервера"
        case .requestBuildFailed: return "Не удалось собрать запрос"
        case .cancelled: return "Запрос отменён"
        case .decodingFailed: return "Не удалось разобрать ответ сервера"
        case .unauthorized(let message): return message ?? "Требуется авторизация"
        case .forbidden(_, let message): return message ?? "Доступ запрещён"
        case .notFound: return "Ресурс не найден"
        case .rateLimited(let message, _): return message ?? "Слишком много запросов, попробуйте позже"
        case .server(let code): return "Ошибка сервера (\(code))"
        case .statusCode(let code, _): return "Сервер вернул код \(code)"
        case .api(let code, let message, _, let details):
            guard code == "VALIDATION_ERROR", !details.isEmpty else { return message }
            return details.sorted { $0.key < $1.key }.map(\.value).joined(separator: "\n")
        case .transport(let err): return "Сетевая ошибка: \(err.localizedDescription)"
        case .url(let err): return err.localizedDescription
        case .missingRefreshToken: return "Refresh-токен отсутствует"
        case .refreshFailed: return "Не удалось обновить токены"
        case .keychainError(let status): return "Ошибка Keychain (status: \(status))"
        }
    }
}
