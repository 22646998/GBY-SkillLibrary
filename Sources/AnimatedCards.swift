import SwiftUI

// Native version of the React Bits AnimatedList pop motion. Keep effects outside
// the button and its accessories so the whole card moves as a single unit.
struct CardPop: ViewModifier {
    let index: Int
    let presented: Bool
    var threshold = 0.5
    @State private var inViewport = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let spring = Animation.spring(response: 0.38, dampingFraction: 0.62)
        let fade = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.30)
        // Stagger only the first viewport. Scrolling a long list never queues
        // a delay based on the item's position in the library.
        let delay = Double(min(index, 10)) * 0.05
        let visible = presented || reduceMotion
        content
            .animation(reduceMotion ? nil : spring.delay(delay)) { card in
                card.scaleEffect(visible ? 1 : 0.8).offset(y: visible ? 0 : 12)
            }
            .animation(reduceMotion ? nil : fade.delay(delay)) { card in
                card.opacity(visible ? 1 : 0)
            }
            .scrollTransition(reduceMotion ? .identity : .animated(spring).threshold(.visible(threshold)),
                              axis: .vertical) { effect, phase in
                effect.scaleEffect(phase.isIdentity ? 1 : 0.8)
                    .offset(y: 12 * phase.value)
                    .opacity(phase.isIdentity ? 1 : 0)
            }
            // Scroll transitions only change drawing. Disable clicks on the
            // invisible part of a row, including its star and context menu.
            .allowsHitTesting(reduceMotion || inViewport)
            .onScrollVisibilityChange(threshold: threshold) { inViewport = $0 }
    }
}

struct LibraryCardSurface: ViewModifier {
    let selected: Bool
    let highlighted: Bool
    let hoverRing: Namespace.ID
    @Environment(\.pixelLength) private var pixel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func shape(inset: CGFloat = 0) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: max(0, 15 - inset), style: .continuous)
    }

    func body(content: Content) -> some View {
        let cardShape = Self.shape()
        content
            .background {
                cardShape.fill(highlighted && !selected ? Color(white: 0.945) : .white)
                    .animation(reduceMotion || selected ? nil : .easeOut(duration: 0.12), value: highlighted)
            }
            .overlay {
                if highlighted {
                    cardShape.strokeBorder(Color(white: 0.84), lineWidth: pixel)
                        .matchedGeometryEffect(id: "hover", in: hoverRing)
                        .transition(.identity)
                        .allowsHitTesting(false)
                }
                if selected { cardShape.strokeBorder(Color.libraryBlack, lineWidth: 2 * pixel) }
            }
            .contentShape(cardShape)
    }
}

struct CardScrollEdge: ViewModifier {
    let contentWidth: CGFloat
    @State private var depths = EdgeInsets()
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: EdgeInsets.self) { scroll in
                let above = scroll.contentOffset.y + scroll.contentInsets.top
                let below = scroll.contentSize.height + scroll.contentInsets.bottom
                    - scroll.contentOffset.y - scroll.containerSize.height
                return EdgeInsets(top: min(56, max(0, above)), leading: 0,
                                  bottom: min(56, max(0, below)), trailing: 0)
            } action: { _, value in depths = value }
            .mask {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        if !reduceTransparency && depths.top > 0 {
                            fade.frame(height: depths.top)
                        }
                        Color.black
                        if !reduceTransparency && depths.bottom > 0 {
                            fade.frame(height: depths.bottom).scaleEffect(y: -1)
                        }
                    }.frame(width: contentWidth)
                    // Keep the native scroll bar outside the fade.
                    Color.black
                }
            }
    }

    private var fade: LinearGradient {
        LinearGradient(colors: [.clear, .black.opacity(0.10), .black.opacity(0.5),
                                .black.opacity(0.90), .black], startPoint: .top, endPoint: .bottom)
    }
}
