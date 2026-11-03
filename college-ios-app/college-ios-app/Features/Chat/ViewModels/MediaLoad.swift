//
//  MediaLoad.swift
//  college-ios-app
//

import Foundation
import UIKit

@Observable
final class MediaLoad {

    private(set) var image: UIImage?
    private(set) var isFailed = false

    @ObservationIgnored private let cache: ChatMediaCacheProtocol
    @ObservationIgnored private let side: Int
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var failedURL: URL?

    init(cache: ChatMediaCacheProtocol, side: Int) {
        self.cache = cache
        self.side = side
    }

    func start(_ media: BubbleMedia) {
        if isFailed, media.url != failedURL { isFailed = false }
        guard image == nil, task == nil, !isFailed else { return }

        generation += 1
        let current = generation
        task = Task {
            let loaded = try? await (media.kind == .video
                ? cache.poster(for: media, side: side)
                : cache.image(for: media, side: side))
            guard generation == current else { return }
            image = loaded
            isFailed = loaded == nil
            failedURL = loaded == nil ? media.url : nil
            task = nil
        }
    }

    func retry(_ media: BubbleMedia) {
        isFailed = false
        start(media)
    }

    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        image = nil
    }
}
