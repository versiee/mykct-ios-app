//
//  BubbleShape.swift
//  college-ios-app
//

import SwiftUI

nonisolated private let largeRadius: CGFloat = 18
nonisolated private let smallRadius: CGFloat = 6
nonisolated private let tailHeight: CGFloat = 14

nonisolated struct BubbleShape: Shape {
    static let tailWidth: CGFloat = 6

    let isOwn: Bool
    let isFirst: Bool
    let hasTail: Bool

    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let large = min(largeRadius, height / 2, width / 2)
        let top = isFirst ? large : min(smallRadius, large)
        let bottom = min(smallRadius, large)

        var path = Path()
        path.move(to: CGPoint(x: large, y: 0))
        path.addArc(
            tangent1End: CGPoint(x: width, y: 0),
            tangent2End: CGPoint(x: width, y: top),
            radius: top
        )
        if hasTail {
            path.addLine(to: CGPoint(x: width, y: max(height - tailHeight, top)))
            path.addQuadCurve(
                to: CGPoint(x: width + Self.tailWidth, y: height),
                control: CGPoint(x: width, y: height)
            )
        } else {
            path.addArc(
                tangent1End: CGPoint(x: width, y: height),
                tangent2End: CGPoint(x: width - bottom, y: height),
                radius: bottom
            )
        }
        path.addArc(
            tangent1End: CGPoint(x: 0, y: height),
            tangent2End: CGPoint(x: 0, y: height - large),
            radius: large
        )
        path.addArc(
            tangent1End: CGPoint(x: 0, y: 0),
            tangent2End: CGPoint(x: large, y: 0),
            radius: large
        )
        path.closeSubpath()

        let mirror = isOwn
            ? CGAffineTransform.identity
            : CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
        return path.applying(mirror.concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}
