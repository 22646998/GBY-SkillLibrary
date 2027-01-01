import SwiftUI

// Use the measured title and image together so a wrapped title cannot overlap
// the next card. Ties go to the left, preserving the shelf's reading order.
struct TwoColumnWaterfall: Layout {
    let width: CGFloat
    private let gap: CGFloat = 10
    private var columnWidth: CGFloat {(width - gap) / 2}

    func frames(for heights:[CGFloat]) -> [CGRect] {
        var left: CGFloat = 0
        var right: CGFloat = 0
        return heights.map { height in
            let onLeft = left <= right
            let frame = CGRect(x:onLeft ? 0 : columnWidth + gap,y:min(left,right),width:columnWidth,height:height)
            if onLeft {left = frame.maxY + gap} else {right = frame.maxY + gap}
            return frame
        }
    }

    func makeCache(subviews:Subviews) -> [CGRect] {[]}

    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout [CGRect]) -> CGSize {
        let size = ProposedViewSize(width:columnWidth,height:nil)
        cache = frames(for:subviews.map {$0.sizeThatFits(size).height})
        return CGSize(width:width,height:cache.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout [CGRect]) {
        for (view,frame) in zip(subviews,cache) {
            view.place(at:CGPoint(x:bounds.minX + frame.minX,y:bounds.minY + frame.minY),
                       anchor:.topLeading,proposal:ProposedViewSize(frame.size))
        }
    }
}

// Neighbours in a waterfall aren't necessarily two indices apart.
@MainActor final class WaterfallNavigation<ID:Hashable> {
    var frames: [ID:CGRect] = [:]

    func next(_ direction:MoveCommandDirection,from selected:ID?,first:ID?) -> ID? {
        guard let selected, let current = frames[selected] else {return first}
        let candidates = frames.filter { _, rect in
            switch direction {
            case .up: rect.midX == current.midX && rect.midY < current.midY
            case .down: rect.midX == current.midX && rect.midY > current.midY
            case .left: rect.midX < current.midX
            case .right: rect.midX > current.midX
            default: false
            }
        }
        return candidates.min {abs($0.value.midY - current.midY) < abs($1.value.midY - current.midY)}?.key ?? selected
    }
}
