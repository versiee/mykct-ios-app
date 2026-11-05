//
//  IssueFiles.swift
//  college-ios-app
//

import SwiftUI

struct IssueFiles: View {
    @Environment(\.colors) private var colors

    let attachments: [RedmineAttachment]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IssueSection(title: "Файлы") {
                ForEach(Array(attachments.enumerated()), id: \.element.id) { index, file in
                    if index > 0 {
                        IssueDivider()
                    }
                    FileRow(name: file.name, size: file.size, contentType: file.contentType, author: file.author?.name)
                }
            }

            Text("Файлы скачиваются в Redmine")
                .textStyle(AppType.labelMedium)
                .foregroundStyle(colors.onSurfaceVariant)
                .padding(.horizontal, 4)
        }
    }
}

private struct FileRow: View {
    @Environment(\.colors) private var colors

    let name: String
    let size: Int
    let contentType: String
    let author: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(colors.accentText)
                .frame(width: 22)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .textStyle(AppType.bodyLarge)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)

                Text([RedmineFormat.size(size), author].compactMap(\.self).joined(separator: " · "))
                    .textStyle(AppType.labelMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Metrics.cardPadding)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        let type = contentType.lowercased()
        if type.hasPrefix("image/") { return "photo" }
        if type.hasPrefix("video/") { return "film" }
        if type == "application/pdf" { return "doc.richtext" }
        if type.contains("zip") || type.contains("compressed") { return "doc.zipper" }
        return "doc"
    }
}
