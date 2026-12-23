import Foundation

enum GuideFeature: String, CaseIterable {
  case area, tools, ruler, preview, editor, arrows, masks, scroll, ocr, collection, record, video, ai, layout

  var steps: [GuideStep] {
    switch self {
    case .area: [.area, .timer]
    case .tools: [.mode, .windowMode, .screenMode, .scrollMode, .textMode, .recordMode, .delay]
    case .ruler: [.measure]
    case .preview: [.thumbnail]
    case .editor: [.insert, .objects, .snapObjects, .privacy, .copy]
    case .arrows: [.ends, .bend]
    case .masks: [.opaque, .maskSnap]
    case .scroll: [.direction, .auto, .finish]
    case .ocr: [.review, .lines]
    case .collection: [.search, .group]
    case .record: [.settings, .mic]
    case .video: [.recording, .frame]
    case .ai: [.sendAs, .destination]
    case .layout: [.example, .size, .overlap]
    }
  }
}

enum GuideStep: CaseIterable {
  case area, timer
  case mode, windowMode, screenMode, scrollMode, textMode, recordMode, delay
  case measure
  case thumbnail
  case insert, objects, snapObjects, privacy, copy
  case ends, bend
  case opaque, maskSnap
  case direction, auto, finish
  case review, lines
  case search, group
  case settings, mic
  case recording, frame
  case sendAs, destination
  case example, size, overlap

  var feature: GuideFeature {
    GuideFeature.allCases.first { $0.steps.contains(self) }!
  }

  var title: String {
    switch self {
    case .windowMode: L("Window")
    case .screenMode: L("Fullscreen")
    case .scrollMode: L("Scrolling")
    case .textMode: L("OCR")
    case .recordMode: L("Recording")
    case .objects: L("Objects")
    case .snapObjects: L("Snap objects (G)")
    case .area: L("Capture Area")
    case .timer: L("Timer")
    case .mode: L("Area")
    case .delay: L("Timer")
    case .measure: L("Screen Ruler")
    case .thumbnail: L("Floating preview")
    case .insert: L("Insert")
    case .privacy: L("Privacy")
    case .copy: L("Copy edit")
    case .ends: L("Double Arrow")
    case .bend: L("Curvature")
    case .opaque: L("Blackout")
    case .maskSnap: L("Snap to text and objects")
    case .direction: L("Direction and speed")
    case .auto: L("Auto")
    case .finish: L("Finish")
    case .review: L("OCR")
    case .lines: L("Remove line breaks")
    case .search: L("Search captures")
    case .group: L("Group by")
    case .settings: L("Recording")
    case .mic: L("Record microphone")
    case .recording: L("Insert recording")
    case .frame: L("Export frame")
    case .sendAs: L("Send as")
    case .destination: L("App")
    case .example: L("Previews")
    case .size: L("Fixed thumbnail size")
    case .overlap: L("Overlap")
    }
  }

  var message: String {
    switch self {
    case .windowMode: L("Click a window to capture it without framing it by hand.")
    case .screenMode: L("Capture the entire display in one step.")
    case .scrollMode: L("Frame the part that scrolls. Leave fixed headers outside the selection.")
    case .textMode: L("Select text on screen to review and copy it.")
    case .recordMode: L("Select the recording area, then choose your audio sources.")
    case .objects: L("Switch to Objects to select and reorder annotations.")
    case .snapObjects: L("Align objects with each other and the image edges. Hold ⌥ to move freely.")
    case .area: L("Drag to frame the capture. Press G to toggle snapping to edges.")
    case .timer: L("Click here or press T to add a countdown before capture.")
    case .mode: L("Drag to select an area. Use the other buttons to change capture mode.")
    case .delay: L("Click here or press T to add a countdown before capture.")
    case .measure: L("Point at a gap and click to keep its measurement. G toggles snapping.")
    case .thumbnail: L("Double-click to edit. Drag down to minimize or left to dismiss this preview.")
    case .insert: L("Add a screenshot or file. Place it over the image or attach it to an edge.")
    case .privacy:
      L("Find sensitive data") + " · " + L("Review suggested masks and draw over anything missed.")
    case .copy: L("Copy the finished PNG with your edits applied.")
    case .ends: L("Add a second tip to any arrow, including a curved one.")
    case .bend: L("Bend the arrow here or drag its middle handle.")
    case .opaque: L("Use an opaque mask for sensitive data. Check that it covers every character.")
    case .maskSnap: L("Snap to text and objects (G). Hold ⌥ to draw freely.")
    case .direction: L("Choose the direction before scrolling. Adjust the speed for automatic scrolling.")
    case .auto: L("Scroll manually or start automatic scrolling here.")
    case .finish: L("Finish when the last line you want is visible.")
    case .review: L("Check the recognized text here. You can correct it before copying.")
    case .lines: L("Turn this on to copy the text as one line.")
    case .search: L("Type a word from a screenshot to find it when text indexing is enabled.")
    case .group: L("Choose how to group your results.")
    case .settings: L("Set recording options before you start.")
    case .mic: L("Turn on the microphone only if you want to narrate.")
    case .recording: L("Record a new clip to add to this project.")
    case .frame: L("Move the playhead, then export the frame as an independent screenshot.")
    case .sendAs: L("Choose an image or a single-use MCP token. Check for sensitive data first.")
    case .destination: L("Choose a chat app or keep the result on the clipboard.")
    case .example: L("See how your thumbnails will stack as you change the settings below.")
    case .size: L("Adjust the size of every thumbnail in the stack.")
    case .overlap: L("Move the slider to change how much the thumbnails overlap.")
    }
  }
}

struct GuideHistory {
  let defaults: UserDefaults
  private let key = "seenFeatureTips"
  private let disabled = "disableFeatureTips"

  func shouldShow(_ feature: GuideFeature) -> Bool {
    !defaults.bool(forKey: disabled) && !(defaults.stringArray(forKey: key) ?? []).contains(feature.rawValue)
  }

  func markShown(_ feature: GuideFeature) {
    guard shouldShow(feature) else { return }
    defaults.set((defaults.stringArray(forKey: key) ?? []) + [feature.rawValue], forKey: key)
  }

  func disable() { defaults.set(true, forKey: disabled) }

  func reset() {
    defaults.removeObject(forKey: key)
    defaults.removeObject(forKey: disabled)
  }
}
