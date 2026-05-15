import SwiftUI

struct ProjectRow: View {
    let project: Project

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(project.name)
                .font(.headline)
            HStack(spacing: 8) {
                Text(project.mp3FileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if project.totalFrames > 0 {
                    Text(TimeFormatter.formatShort(project.duration))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text("\(project.selections.count) selection\(project.selections.count == 1 ? "" : "s")")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
