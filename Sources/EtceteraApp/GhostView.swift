import EtceteraCore
import SwiftUI

struct GhostView: View {
    let stage: GhostStage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            if let scene = stage.scene {
                if let peek = scene.peek { PeekView(peek: peek, cells: scene.cells) }
                cells(in: scene)
                NoteView(note: scene.note).position(scene.noteCenter)
            }
            if let pointer = stage.pointer {
                PointerView(color: .ink)
                    .offset(x: pointer.x, y: pointer.y)
                    .animation(reduceMotion ? nil : Theme.travel(RehearsalPace.move), value: pointer)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cells(in scene: GhostScene) -> some View {
        if stage.isFlying, !reduceMotion {
            ForEach(Array(scene.cells.enumerated()), id: \.element.id) { index, cell in
                FlyingCellView(cell: cell, order: index)
            }
            .id(stage.flight)
        } else {
            ForEach(scene.cells) { cell in
                GhostCellView(cell: cell)
                // With reduced motion the rules are simply there while the offer is new.
                if stage.isFlying, let rule = cell.rule { RuleView(text: rule, frame: cell.frame) }
            }
        }
    }
}

/// The next page, laid over the open one. Nothing has been opened yet.
private struct PeekView: View {
    let peek: GhostScene.Peek
    let cells: [GhostScene.Cell]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Image(nsImage: peek.image)
                .resizable()
                .frame(width: peek.frame.width, height: peek.frame.height)
                .background(.white)
                .overlay { Rectangle().strokeBorder(Color.carbon, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])) }
                .offset(x: peek.frame.minX, y: peek.frame.minY)
            ForEach(cells) { cell in
                if let source = cell.source {
                    let color = cell.hasConcern ? Color.amber : .carbon
                    RoundedRectangle(cornerRadius: 3)
                        .fill(color.opacity(0.13))
                        .overlay(alignment: .bottom) { Rectangle().fill(color).frame(height: 1.5) }
                        .frame(width: source.width + 8, height: source.height + 4)
                        .offset(x: source.minX - 4, y: source.minY - 2)
                }
            }
            Text("Next: \(peek.title)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(Color.carbon)
                .offset(x: peek.frame.minX, y: peek.frame.minY - 20)
        }
    }
}

/// A value that is offered but not written, in carbon-copy blue.
private struct GhostCellView: View {
    let cell: GhostScene.Cell

    private var color: Color { cell.hasConcern ? .amber : .carbon }

    var body: some View {
        Text(cell.text ?? "not found")
            .font(.system(size: 13).monospacedDigit())
            .italic(cell.text == nil)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, LedgerLayout.padding)
            .frame(
                width: cell.frame.width - 1, height: cell.frame.height - 1,
                alignment: cell.isRightAligned ? .trailing : .leading)
            .background(cell.hasConcern ? Color.amberPaper : Color(red: 0.93, green: 0.94, blue: 1))
            .offset(x: cell.frame.minX, y: cell.frame.minY)
    }
}

/// Shows once where each value comes from: a ghost pointer carries it from the page to its cell.
private struct FlyingCellView: View {
    private static let firstDelay = 0.3
    private static let stagger = 0.17
    private static let duration = 0.62

    let cell: GhostScene.Cell
    let order: Int
    @State private var hasLeft = false
    @State private var hasLanded = false

    private var delay: Double { Self.firstDelay + Self.stagger * Double(order) }
    private var start: CGRect { cell.source ?? cell.frame }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GhostCellView(cell: cell).opacity(hasLanded ? 1 : 0)
            if let rule = cell.rule { RuleView(text: rule, frame: cell.frame).opacity(hasLanded ? 1 : 0) }
            traveller
        }
        .onAppear {
            withAnimation(Theme.travel(Self.duration).delay(delay)) { hasLeft = true }
            withAnimation(Theme.enter(0.2).delay(delay + Self.duration * 0.86)) { hasLanded = true }
        }
    }

    private var traveller: some View {
        Text(cell.text ?? "")
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(cell.hasConcern ? Color.amber : .carbon, in: RoundedRectangle(cornerRadius: 4))
            .overlay(alignment: .bottomTrailing) { PointerView(color: .carbon).offset(x: 12, y: 13) }
            .offset(x: hasLeft ? cell.frame.minX + 4 : start.minX, y: hasLeft ? cell.frame.minY + 2 : start.minY)
            .opacity(hasLanded ? 0 : 1)
    }
}

/// The learned rule under its column, such as: after “Total due”, as a plain number.
private struct RuleView: View {
    let text: String
    let frame: CGRect

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Color.carbon)
            .frame(width: frame.width - 14, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, LedgerLayout.padding)
            .padding(.vertical, 6)
            .frame(width: frame.width - 1, height: LedgerLayout.rowHeight * 3 - 1, alignment: .topLeading)
            .background(Color.paper)
            .offset(x: frame.minX, y: frame.maxY)
    }
}

struct PointerView: View {
    let color: Color

    var body: some View {
        PointerShape()
            .fill(color)
            .stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            .frame(width: 15, height: 21)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

/// The usual arrow, with its tip at the top left.
private struct PointerShape: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let points = [(0.0, 0.0), (0.0, 0.83), (0.27, 0.63), (0.46, 1.0), (0.66, 0.92), (0.48, 0.57), (0.86, 0.57)]
        return Path { path in
            path.addLines(points.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
            path.closeSubpath()
        }
    }
}
