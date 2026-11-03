//
//  ZoomableImage.swift
//  college-ios-app
//

import SwiftUI
import UIKit

private let maxZoom: CGFloat = 4
private let tapZoom: CGFloat = 2.5

struct ZoomableImage: View {
    let image: UIImage

    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var pan: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let fitted = fittedSize(in: proxy.size)

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(scale)
                .offset(clamped(
                    CGSize(width: offset.width + pan.width, height: offset.height + pan.height),
                    scale: scale,
                    fitted: fitted,
                    container: proxy.size
                ))
                .contentShape(Rectangle())
                .gesture(
                    MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { value in
                            zoom = min(max(zoom * value.magnification, 1), maxZoom)
                            offset = clamped(offset, scale: zoom, fitted: fitted, container: proxy.size)
                        }
                        .simultaneously(with: DragGesture()
                            .updating($pan) { value, state, _ in
                                if zoom > 1 { state = value.translation }
                            }
                            .onEnded { value in
                                guard zoom > 1 else { return }
                                offset = clamped(
                                    CGSize(
                                        width: offset.width + value.translation.width,
                                        height: offset.height + value.translation.height
                                    ),
                                    scale: zoom,
                                    fitted: fitted,
                                    container: proxy.size
                                )
                            }
                        )
                )
                .onTapGesture(count: 2) {
                    withAnimation(.snappy) {
                        zoom = zoom > 1 ? 1 : tapZoom
                        offset = .zero
                    }
                }
        }
        .accessibilityElement()
        .accessibilityLabel("Фото")
        .accessibilityAddTraits(.isImage)
    }

    private var scale: CGFloat {
        min(max(zoom * pinch, 1), maxZoom)
    }

    private func fittedSize(in container: CGSize) -> CGSize {
        guard image.size.width > 0, image.size.height > 0 else { return container }
        let ratio = min(container.width / image.size.width, container.height / image.size.height)
        return CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
    }

    private func clamped(_ offset: CGSize, scale: CGFloat, fitted: CGSize, container: CGSize) -> CGSize {
        let limitX = max((fitted.width * scale - container.width) / 2, 0)
        let limitY = max((fitted.height * scale - container.height) / 2, 0)
        return CGSize(
            width: min(max(offset.width, -limitX), limitX),
            height: min(max(offset.height, -limitY), limitY)
        )
    }
}
