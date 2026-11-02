//
//  MediaViewer.swift
//  college-ios-app
//

import AVKit
import SwiftUI
import UIKit

struct MediaViewer: View {
    @Environment(\.colors) private var colors
    @Environment(\.dismiss) private var dismiss

    let media: BubbleMedia

    @State private var image: UIImage?
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            colors.background
                .ignoresSafeArea()

            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea(edges: .bottom)
            } else if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Swirl()
                    .frame(width: 44, height: 44)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassSurface(Circle(), interactive: true)
            .padding(16)
            .accessibilityLabel("Закрыть")
        }
        .task {
            if media.kind == .video, let url = media.url {
                let player = AVPlayer(url: url)
                self.player = player
                player.play()
            } else {
                image = await ChatMediaCache.shared.image(for: media, side: 2560)
            }
        }
        .onDisappear { player?.pause() }
    }
}
