//
//  MediaPreview.swift
//  college-ios-app
//

import SwiftUI
import UIKit

struct MediaPreview: View {
    @Environment(\.colors) private var colors

    let media: BubbleMedia
    let load: MediaLoad

    var body: some View {
        ZStack {
            if let image = load.image {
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

            if load.isFailed {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 44, height: 44)
                    .glassSurface(Circle())
                    .accessibilityLabel("Загрузить снова")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onScrollVisibilityChange(threshold: 0.01) { isVisible in
            if isVisible { load.start(media) } else { load.stop() }
        }
    }
}
