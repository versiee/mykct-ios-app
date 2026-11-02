//
//  MediaPreview.swift
//  college-ios-app
//

import SwiftUI
import UIKit

struct MediaPreview: View {
    @Environment(\.colors) private var colors

    let media: BubbleMedia
    let side: Int

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let thumb = media.thumb.flatMap(UIImage.init(data:)) {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 6)
            } else {
                colors.surfaceVariant
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: media.id) {
            image = media.kind == .video
                ? await ChatMediaCache.shared.poster(for: media, side: side)
                : await ChatMediaCache.shared.image(for: media, side: side)
        }
    }
}
