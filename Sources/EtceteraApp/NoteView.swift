import SwiftUI

/// Etcetera's bar: one line about what it sees, and the keys that work right now.
struct NoteView: View {
    static let maxWidth: CGFloat = 660

    let note: Note

    private var accent: Color {
        switch note.tone {
        case .quiet: Color(white: 0.62)
        case .offer: Color(red: 0.62, green: 0.68, blue: 1)
        case .doubt: Color(red: 1, green: 0.74, blue: 0.36)
        case .done: Color(red: 0.62, green: 0.86, blue: 0.66)
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            DittoMark().fill(accent).frame(width: 17, height: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let detail = note.detail {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(white: 0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .layoutPriority(1)
            if !note.keys.isEmpty {
                HStack(spacing: 12) { ForEach(note.keys, id: \.label) { KeyView(key: $0) } }
                    .padding(.leading, 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(alignment: .bottomLeading) { progressBar }
        .background(Color.ink)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
        .frame(maxWidth: Self.maxWidth)
    }

    @ViewBuilder
    private var progressBar: some View {
        if let progress = note.progress {
            GeometryReader { proxy in
                accent
                    .frame(height: 3)
                    .scaleEffect(x: progress, anchor: .leading)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .frame(width: proxy.size.width)
            }
        }
    }
}

/// Two slanted strokes: the same again.
struct DittoMark: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path { path in
            for start in [0.0, 0.54] {
                let corners = [(0.24, 0.0), (0.46, 0.0), (0.2, 1.0), (0.05, 1.0)]
                path.addLines(corners.map {
                    CGPoint(x: rect.minX + (start + $0.0) * rect.width, y: rect.minY + $0.1 * rect.height)
                })
                path.closeSubpath()
            }
        }
    }
}

private struct KeyView: View {
    let key: Note.Key

    var body: some View {
        HStack(spacing: 6) {
            Text(key.label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(height: 19)
                .background(Color(white: 0.28), in: RoundedRectangle(cornerRadius: 5))
            Text(key.meaning)
                .font(.system(size: 12))
                .foregroundStyle(Color(white: 0.78))
        }
        .fixedSize()
    }
}
