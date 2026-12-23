import Privacy
import SwiftUI

/// This window has no document, file proxy, draggable image or general editor actions.
final class PrivateAreaWindow: NSWindow {
  let review: PrivateAreaReview

  init(_ review: PrivateAreaReview) {
    self.review = review
    let visible = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1200, height: 900)
    let size = CGSize(
      width: min(960, max(620, visible.width * 0.66)),
      height: min(760, max(420, visible.height * 0.66)))
    super.init(
      contentRect: CGRect(origin: .zero, size: size),
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered, defer: false)
    title = L("Review Area Before Copying")
    isReleasedWhenClosed = false
    isRestorable = false
    isExcludedFromWindowsMenu = true
    contentMinSize = CGSize(width: 620, height: 420)
    contentView = NSHostingView(
      rootView: PrivateAreaView(review: review) { [weak self] in self?.close() })
    center()
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.contains(.command),
      let key = event.charactersIgnoringModifiers?.lowercased(), ["c", "s", "x", "p"].contains(key)
    {
      NSSound.beep()
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  override func close() {
    review.discard()
    super.close()
  }
}

struct PrivateAreaView: View {
  @ObservedObject var review: PrivateAreaReview
  var keyboardFocus = true
  let dismiss: () -> Void
  @State private var zoom: CGFloat = 1
  @GestureState private var draft: CGRect?
  @FocusState private var backFocused: Bool
  @AccessibilityFocusState private var spokenBack: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label(L("No history or automatic copies"), systemImage: "lock.shield")
          .font(.headline).fixedSize(horizontal: false, vertical: true)
        Spacer()
        Button {
          zoom = max(1, zoom / 1.5)
        } label: {
          Label(L("Zoom Out"), systemImage: "minus.magnifyingglass").labelStyle(.iconOnly)
        }.disabled(zoom <= 1)
        Button(L("Fit to Window")) { zoom = 1 }
        Button {
          zoom = min(12, zoom * 1.5)
        } label: {
          Label(L("Zoom In"), systemImage: "plus.magnifyingglass").labelStyle(.iconOnly)
        }.disabled(zoom >= 12)
      }.padding(14)
      Divider()
      HStack(spacing: 0) {
        GeometryReader { proxy in
          if let image = review.proof?.pixels ?? review.source {
            let natural = image.pointSize(at: review.scale)
            let ratio =
              min(
                1, max(1, proxy.size.width - 32) / natural.width,
                max(1, proxy.size.height - 32) / natural.height) * zoom
            let size = CGSize(width: natural.width * ratio, height: natural.height * ratio)
            let content = canvas(image, size: size)
              .padding(16).frame(minWidth: proxy.size.width, minHeight: proxy.size.height)
            Group {
              if zoom == 1 {
                content
              } else {
                ScrollView([.horizontal, .vertical]) { content }
              }
            }.background(Color(nsColor: .underPageBackgroundColor))
          }
        }
        if review.proof == nil {
          Divider()
          maskList
        }
      }
      Divider()
      if review.proof != nil {
        Text(L("Check the final PNG before copying.")).font(.callout).padding(.top, 8)
      }
      if review.failed {
        Text(review.proof == nil ? L("Could not render the image.") : L("Copy failed"))
          .foregroundStyle(.red).padding(.top, 8)
      }
      HStack {
        Button(L("Discard"), action: dismiss).keyboardShortcut(.cancelAction)
        if review.proof != nil {
          Divider().frame(height: 16)
          let back = Button(L("Back")) { review.back() }.buttonStyle(.bordered)
          if keyboardFocus {
            back.focused($backFocused).accessibilityFocused($spokenBack)
              .accessibilityHint(L("Check the final PNG before copying."))
              .onAppear {
                backFocused = true
                spokenBack = true
              }
          } else {
            back
          }
          Button(L("Copy Reviewed PNG")) {
            if review.copyReviewed() || review.source == nil { dismiss() }
          }.buttonStyle(.borderedProminent)
          // The second click of a double-click on Check PNG must not trigger a copy.
          Spacer()
        } else {
          Spacer()
          Button(L("Undo")) { review.undo() }.keyboardShortcut("z").disabled(!review.canUndo)
          Button(L("Check PNG")) { review.inspect() }
            .buttonStyle(.borderedProminent).disabled(!review.editable)
        }
      }.padding(14)
    }
  }

  private var maskList: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(L("Masks")).font(.headline)
      Text(L("Drag over the image to add a mask.")).foregroundStyle(.secondary)
      if review.scanning {
        Text(L("Scanning locally…"))
      } else if review.incomplete {
        Label(L("Scan incomplete. Check the image."), systemImage: "exclamationmark.triangle")
      }
      ViewThatFits(in: .vertical) {
        entries.fixedSize(horizontal: false, vertical: true)
        ScrollView { entries }
      }
      Spacer(minLength: 0)
    }.padding(16).frame(width: 195).toggleStyle(ReviewCheckbox())
  }

  private var entries: some View {
    VStack(alignment: .leading) {
      ForEach(Array(review.masks.enumerated()), id: \.element.id) { index, mask in
        Toggle(
          "\(index + 1)  \(L(mask.category))",
          isOn: Binding(
            get: { mask.selected }, set: { _ in review.toggle(mask.id) }))
      }
    }
  }

  private func canvas(_ image: CGImage, size: CGSize) -> some View {
    ZStack(alignment: .topLeading) {
      Image(decorative: image, scale: review.scale).resizable()
        .frame(width: size.width, height: size.height)
      if review.editable {
        ForEach(Array(review.masks.enumerated()), id: \.element.id) { index, mask in
          let sx = size.width / CGFloat(image.width)
          let sy = size.height / CGFloat(image.height)
          let rect = mask.rect
          Rectangle().fill(mask.selected ? Color.black : .clear)
            .overlay { Rectangle().strokeBorder(Color.accentColor, lineWidth: 1) }
            .frame(width: rect.width * sx, height: rect.height * sy)
            .overlay(alignment: .topLeading) {
              Text("\(index + 1)").font(.caption.bold()).padding(2)
                .foregroundStyle(.white).background(.blue, in: Capsule())
            }.offset(x: rect.minX * sx, y: size.height - rect.maxY * sy)
        }
        if let draft {
          Rectangle().fill(.black.opacity(0.8))
            .frame(width: draft.width, height: draft.height).offset(x: draft.minX, y: draft.minY)
        }
      }
    }
    .frame(width: size.width, height: size.height).clipped()
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 1)
        .updating($draft) { value, state, _ in
          state = CGRect(origin: value.startLocation, size: value.translation).standardized
        }
        .onEnded { value in
          review.add(CGRect(origin: value.startLocation, size: value.translation), in: size)
        }, including: review.editable ? .all : .none)
  }
}
