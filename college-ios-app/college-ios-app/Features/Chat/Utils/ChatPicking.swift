//
//  ChatPicking.swift
//  college-ios-app
//

import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

nonisolated struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appending(path: "\(UUID().uuidString).\(received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

enum ChatPicking {

    static func load(_ item: PhotosPickerItem) async throws -> PickedMedia {
        if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
            guard let movie = try await item.loadTransferable(type: PickedMovie.self) else {
                throw ChatMediaError.unreadable
            }
            return .video(movie.url)
        }
        guard let data = try await item.loadTransferable(type: Data.self) else { throw ChatMediaError.unreadable }
        return .image(data)
    }
}
