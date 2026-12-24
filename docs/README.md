# Recorte user guide

[Website](https://halan.github.io/recorte/) · [Project home](../README.md) · [First capture](../README.md#your-first-capture) · [Keyboard reference](SHORTCUTS.md) · [Help](TROUBLESHOOTING.md)

Start with [setup](SETUP.md) if the viewfinder is missing from your menu bar. The screenshots use English controls and sample content. Choose a topic below, or follow one of the workflows at the end of the page.

[Local tools](LOCAL_TOOLS.md) covers editable image projects, pixel inspection, visual comparisons, batch exports, live pins, step-by-step guides, bug reports and expiring links. For video, see [editing the pointer](VIDEO.md#edit-the-pointer).

| [Capture](CAPTURE.md) | [Measure](RULER.md) | [Scroll](SCROLLING.md) |
| :---: | :---: | :---: |
| [![Selection with the optional magnifier](screenshots/magnifier.png)](CAPTURE.md) | [![A card with measured distances](screenshots/fit.png)](RULER.md) | [![The start of a single message](screenshots/message-selection.png)](SCROLLING.md) |
| [Window](CAPTURE.md#capture-a-window) · [Timer](CAPTURE.md#self-timer) · [Text and QR codes](CAPTURE.md#text-and-codes) | [Snap](RULER.md#cut-with-matching-margins) · [Guides](RULER.md#hold-measurements-and-guides) | [Repair joins](SCROLLING.md#repair-a-join-during-capture) · [Smart selection](CAPTURE.md#smart-selection) |
| **[Previews](QUICK_ACCESS.md)** | **[Edit](EDITOR.md)** | **[Privacy](PRIVACY.md)** |
| [![Dark thumbnail controls with a blue Copy button](screenshots/preview-controls.png)](QUICK_ACCESS.md) | [![Selecting the bend of a double arrow](screenshots/arrow-handles.png)](EDITOR.md) | [![The Privacy tool with checked suggestions in Properties](screenshots/privacy.png)](PRIVACY.md) |
| [Drag](QUICK_ACCESS.md#drag-a-screenshot) · [Pins and history](QUICK_ACCESS.md#pins-and-history) | [Copy area](EDITOR.md#copy-move-or-erase-an-area) · [Marker](EDITOR.md#highlight-text) · [Grids](EDITOR.md#composition-grids) · [Export](EDITOR.md#export-an-image) | [Review before copying](PRIVACY.md#review-area-before-copying) · [Rules](PRIVACY.md#correct-a-detection) · [Manual masks](PRIVACY.md#mask-in-the-editor) |
| **[Record](VIDEO.md)** | **[Video Editor](VIDEO.md#video-editor)** | **[AI and MCP](AI.md)** |
| [![Recording cards for Video, GIF and Video Editor](screenshots/recording.png)](VIDEO.md) | [![Video Editor with overlay controls](screenshots/video-editor.png)](VIDEO.md#video-editor) | [![An image ready to copy to a chat](screenshots/ai-image.png)](AI.md) |
| [Window or area](VIDEO.md#choose-a-target) · [Audio](VIDEO.md#choose-inputs) | [Camera overlay](VIDEO.md#camera-overlay) · [Zooms](VIDEO.md#video-editor) · [Projects](VIDEO.md#save-a-project-or-export) | [Image](AI.md#send-an-image) · [Connect an MCP client](AI.md#connect-an-mcp-client) |

## Guided tour

Tips appear in context the first time you use a feature. A bright outline surrounds the actual control and a small card points to it. The rest of that window dims. During area selection the window covers the display.

- Choose **Next** or **Back** to move between visible controls. **Done** and **Skip** close this feature’s guide.
- Start working whenever you like. A click or drag goes through to the real control and dismisses the tip. In the capture selector, **Tab** and **Shift-Tab** move between tips. **Esc** still cancels the capture.
- Choose the crossed-out lightbulb to turn off all tips. **Show tips again** in the menu bar or **Help** restores first-use tips for every feature. If a supported window has focus, its tips can start immediately.
- Recorte remembers which features have shown tips in local preferences. Skipping one leaves other features available.

![The second OCR tip points to the highlighted Remove line breaks checkbox.](screenshots/ocr-tip.png)

Try **[Capture Tools](screenshots/guided-tour.png)** to walk through area, window, fullscreen, scrolling, OCR, recording and the timer. The area selector and ruler have their own tips. Other guides appear with a thumbnail, thumbnail settings, scrolling controls, recording options, recognized text, Collection, the image editor, selected arrows, masks, the video editor and Send to AI.

## Follow a workflow

- **Report a layout bug.** [Hold the measured gap](RULER.md#hold-measurements-and-guides), capture it with **⌘S**, [add a numbered callout](EDITOR.md#tools), then [pass the PNG and the target spacing to an agent](AI.md#example-request).
- **Share one email.** [Exclude the header and reply](SCROLLING.md), [check for names and addresses](PRIVACY.md), then choose **Copy edit** and export the protected image.
- **Demonstrate a fix.** [Choose the Video Editor card](VIDEO.md#record-with-click-zooms), adjust the zooms, save a project and export a silent GIF.
- **Compare two states.** [Pin the first capture](QUICK_ACCESS.md#pins-and-history), change the app underneath and toggle pin opacity. Hide the pin before [capturing the same area again](CAPTURE.md#choose-a-command).

## Reference

[Where copies remain](PRIVACY.md#where-copies-can-remain) · [All settings](SETTINGS.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md) · [Build and test](DEVELOPMENT.md) · [Architecture](ARCHITECTURE.md) · [PII detection](PII_DETECTION.md) · [Acceptance criteria](SPECS.md)

[Product proposals](PROPOSALS.md) describe future experiments. This guide covers the features available in the current source tree.

## Reusing this guide

The guide text is available under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See [attribution and separate terms for code and images](../LICENSING.md).
