import SwiftUI

/// Measure the actual scroll content, including localized labels and optional controls.
struct SidebarScrollMetrics: Equatable {
  let offset: CGFloat
  let content: CGFloat
  let viewport: CGFloat

  private var travel: CGFloat { max(0, content - viewport) }
  var above: Bool { travel > 0.5 && offset > 0.5 }
  var below: Bool { travel > 0.5 && travel - offset > 0.5 }

  /// Align the same point in the content and the viewport. Leave enough overlap
  /// for the last partially visible control to reappear beyond the edge button.
  func pageAnchor(up: Bool) -> CGFloat {
    guard travel > 0 else { return 0 }
    let step = max(viewport / 2, viewport - 56)
    return min(1, max(0, (offset + (up ? -step : step)) / travel))
  }
}

struct EditorSidebarScroll<Content: View>: View {
  @ViewBuilder var content: () -> Content
  @Namespace private var scrollSpace
  @Namespace private var bodyID
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var metrics = SidebarScrollMetrics(offset: 0, content: 0, viewport: 0)

  var body: some View {
    GeometryReader { viewport in
      let height = viewport.size.height
      let space = scrollSpace
      ScrollViewReader { proxy in
        ScrollView {
          content()
            .id(bodyID)
            .onGeometryChange(for: SidebarScrollMetrics.self) { geometry in
              let frame = geometry.frame(in: .named(space))
              return SidebarScrollMetrics(
                offset: -frame.minY, content: frame.height, viewport: height)
            } action: {
              metrics = $0
            }
        }
        .scrollIndicators(.hidden)
        .coordinateSpace(name: scrollSpace)
        .overlay(alignment: .top) {
          if metrics.above { edge(up: true, proxy: proxy) }
        }
        .overlay(alignment: .bottom) {
          if metrics.below { edge(up: false, proxy: proxy) }
        }
      }
    }
  }

  private func edge(up: Bool, proxy: ScrollViewProxy) -> some View {
    let background = Color(nsColor: .windowBackgroundColor)
    let title = up ? L("Scroll up") : L("Scroll down")
    return ZStack(alignment: up ? .top : .bottom) {
      LinearGradient(
        colors: [background, background.opacity(0.94), background.opacity(0)],
        startPoint: up ? .top : .bottom, endPoint: up ? .bottom : .top
      ).frame(height: 38).allowsHitTesting(false)

      Button {
        let anchor = UnitPoint(x: 0.5, y: metrics.pageAnchor(up: up))
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
          proxy.scrollTo(bodyID, anchor: anchor)
        }
      } label: {
        Image(systemName: up ? "chevron.up" : "chevron.down")
          .font(.system(size: 11, weight: .bold))
          .frame(width: 34, height: 18)
          .background(.regularMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(.primary.opacity(0.16)))
          .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
          .frame(width: 44, height: 24).contentShape(Rectangle())
      }
      .buttonStyle(.plain).accessibilityLabel(title).help(title)
    }
  }
}
