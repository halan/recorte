import SwiftUI

struct ScrollControls: View {
  @ObservedObject var session: ScrollSession
  var interactiveMenu = true
  var compact = false
  var sideTitle: String {
    session.sideways ? L("Use vertical scrolling") : L("Use horizontal scrolling")
  }
  var body: some View {
    let layout =
      compact ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: FloatingControls.gap))
    layout {
      status
      if !compact { Divider().frame(height: 46) }
      actions
    }.padding(12).frame(minWidth: compact ? 0 : 592).floatingPanel()
  }

  private var status: some View {
    HStack(spacing: FloatingControls.gap) {
      ZStack {
        RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.12))
        if let img = session.thumb {
          Image(nsImage: img).resizable().scaledToFit()
        } else {
          Image(systemName: "arrow.up.and.down.square")
        }
      }.frame(width: 50, height: 57).clipShape(RoundedRectangle(cornerRadius: 6)).padding(.trailing, 5)
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text(L("Scrolling capture")).font(.system(size: 13, weight: .semibold))
          Spacer()
          Text("\(session.height) px").monospacedDigit().foregroundStyle(.secondary)
        }
        Text(session.statusText).font(.system(size: 11)).lineLimit(3).minimumScaleFactor(0.85)
          .frame(height: 40, alignment: .leading)
        if session.retaking == nil {
          Toggle(
            session.sideways ? L("Review requires vertical scrolling") : L("Review on finish"),
            isOn: $session.reviewOnFinish
          )
          .toggleStyle(ReviewCheckbox()).controlSize(.small)
          .disabled(session.sideways || session.finishing)
        }
      }
      .frame(width: compact ? 210 : 250).padding(.trailing, 4)
    }
  }

  private var actions: some View {
    HStack(spacing: FloatingControls.gap) {
      if session.accessPause != nil {
        action(L("Auto")) { session.toggleAuto() }
        action(L("Resume"), primary: true) { session.resumeAfterGuide() }
        FloatingIconButton(symbol: "xmark", title: L("Cancel")) { session.close() }
      } else if session.retaking != nil {
        action(L("Back")) { session.endRetake() }.disabled(session.replacing)
        action(L("Recapture"), primary: true) { session.replaceJoin() }
          .disabled(session.replacing)
      } else {
        FloatingMenu(title: L("Direction and speed"), width: 38, height: 30, interactive: interactiveMenu) {
          HStack(spacing: 4) {
            Image(systemName: session.sideways ? "arrow.left.and.right" : "arrow.up.and.down")
            Image(systemName: "chevron.down").font(.caption)
          }
        } items: {
          if !session.sideways {
            Button(L("Review scrolling capture")) { session.finish(review: true) }
              .disabled(session.count == 0)
            Divider()
          }
          Button(sideTitle) { session.toggleDirection() }.disabled(
            !session.canChangeDirection)
          Picker(L("Speed"), selection: $session.speed) {
            Text(L("Slow")).tag(1)
            Text(L("Normal")).tag(2)
            Text(L("Fast")).tag(3)
          }
        }.guide(.direction).disabled(session.finishing)
        action(session.automatic ? L("Stop") : L("Auto")) { session.toggleAuto() }.disabled(
          session.paused || session.count == 0 || session.finishing
        ).guide(.auto)
        action(
          session.partial ? L("Use part") : (session.reviewOnFinish ? L("Review") : L("Finish")),
          primary: true
        ) {
          session.finish()
        }
        .disabled(session.count == 0 || session.finishing).guide(
          .finish)
        FloatingIconButton(symbol: "xmark", title: L("Cancel")) { session.close() }
      }
    }
  }

  private func action(_ title: String, primary: Bool = false, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
      Text(title).lineLimit(1).padding(.horizontal, 11).frame(minWidth: 56, minHeight: 30)
    }.floatingButton(primary ? .primary : .secondary)
  }
}
