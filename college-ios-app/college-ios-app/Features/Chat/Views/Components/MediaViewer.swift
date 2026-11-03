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
    let load: MediaLoad
    let playback: URL?

    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            colors.background
                .ignoresSafeArea()

            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea(edges: .bottom)
            } else if let image = load.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if load.isFailed {
                ScreenFailure(message: "Не удалось загрузить фото") { load.retry(media) }
                    .padding(.horizontal, Metrics.screenPadding)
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
            if media.kind == .video, let playback {
                let player = AVPlayer(url: playback)
                self.player = player
                player.play()
            } else {
                load.start(media)
            }
        }
        .onDisappear {
            player?.pause()
            load.stop()
        }
    }
}
