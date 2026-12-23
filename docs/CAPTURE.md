# Capture a screen, window or region

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Choose a command

The area selector waits for the display snapshots before dimming any screen. It leaves Collection and the editors in place. If another app takes focus during this initial read, start a new selection. A crop includes visible [preview cards](QUICK_ACCESS.md#manage-the-stack) inside the selected area. Tuck them first to see underneath. The finished capture animates into its preview. If macOS asks for [screen recording access](SETUP.md#permissions-and-optional-tools), that attempt ends. Start a new capture once you are back on the intended screen.

The first group contains the capture modes and **More Capture Options**. The next group opens **Screenshot Editor**, **Video Editor** and **Collection**. Text recognition, measurement and **Previews & Pins** follow. Preferences and app commands are at the bottom.

Open the viewfinder menu or use a global shortcut. **⌃** means Control and **⌥** means Option. [Change the defaults](SETTINGS.md#shortcuts) if another app uses the same keys.

| Command | Default | What happens |
| --- | --- | --- |
| Capture Tools | **⌃⌥A** | Review a rectangle before choosing a capture mode. |
| Capture Area | **⌃⌥4** | Click a highlighted region or drag to frame your own shot. |
| Capture Previous Area | More Capture Options | Take a fresh shot at the last area coordinates. With no prior area, draw one. |
| Capture Window | **⌃⌥5** | Pick a window. Choose whether to include its shadow in Settings. |
| Capture Fullscreen | **⌃⌥3** | Capture the display selected under **Capture → Full-screen display**. |
| Capture All Displays | More Capture Options | Deliver a separate image for each display. |
| Self-Timer | More Capture Options | Toggle a countdown for native captures. Set the delay in Settings → Capture. |
| Capture Text (OCR) | **⌃⌥T** | Review recognized text and code contents. |
| [Scrolling Capture](SCROLLING.md) | **⌃⌥S** | Stitch overlapping views of one region. |
| [Record Screen](VIDEO.md) | **⌃⌥R** | Choose a recording area and inputs. |
| [Screen Ruler](RULER.md) | **⌃⌥M** | Measure first, optionally capturing the marks. |

**Capture Previous Area** reads the screen again. To retrieve the existing image instead, choose **Reopen Last Capture** (**⌃⌥L**) from [Previews & Pins](QUICK_ACCESS.md).

## Capture a window

Choose **Capture Window** (**⌃⌥5**). Move over a window and click inside the highlighted area. Press **Esc** to cancel without interacting with the app underneath. To omit the shadow, see [Capture settings](SETTINGS.md#capture-and-files).

Recorte shows its own picker when the timer is on or Collection saves the source app or browser URL. Press **Return** to confirm the highlighted window. Moving to another display clears the previous highlight. If enabled, the timer starts after selection. With these options off, macOS handles window selection.

![Recorte highlighting a document window with the surrounding desktop dimmed and the timer available](screenshots/window-selection.png)

## Smart selection

![The second message is highlighted below its sender and beside the mailbox list](screenshots/smart-selection.png)

1. Press **⌃⌥4** and pause over the subject. Look for a blue outline. Press **G** if snap is off.
2. **Tab** or **↑** expands to a surrounding region. **⇧Tab** or **↓** returns to a smaller region. A single detected region has no further levels.
3. Click or press **Return** for the visible selection. For a long panel, press **S** to [start scrolling](SCROLLING.md#capture-one-long-message) with that rectangle. The viewport needs at least 60 × 100 pt.
4. If the outline misses, drag your own rectangle. Hold **Option** to bypass snap. **Esc** cancels.

Recorte uses visual edges and on-device text recognition. When macOS Accessibility is already enabled for Recorte, the selector also checks the geometry of controls in the app underneath. Suggestions depend on contrast, text layout and what the app exposes. They stop at the visible boundary. Selection geometry stays in memory for this capture. [Collection settings](SETTINGS.md#collection) control indexing of the finished screenshot.

## Adjust a rectangle

| Default selection | Optional magnifier |
| :---: | :---: |
| ![Drag around the Builds card with a dimension label and crosshairs](screenshots/selection-default.png) | ![A magnified pixel grid at the same corner](screenshots/magnifier.png) |

1. Press **⌃⌥A** and drag over the subject. Hold **Shift** to start a square. Press **G** to toggle [edge snapping](RULER.md#cut-with-matching-margins) or hold **Option** to bypass it for one drag.
2. Release to review. Drag inside to move the box, use the side or corner handles to resize it or draw outside to start again. Arrow keys move by 1 pt, or 10 pt with **Shift**.
3. Enter width and height in **screen points**. Lock the size with the padlock to reuse exact dimensions. Unlock it to choose **Freeform**, a square or a landscape or portrait ratio.
4. Click **Area**, double-click inside the box or press **Return** with the box focused. **Esc** cancels. Capture Tools remembers the last adjusted rectangle during the session, even after cancellation.

![Capture Tools with a blue Area button, keyboard hints and a separate timer switch](screenshots/capture-tools.png)

**Area** is the primary action. After you draw a box, the size fields, lock and aspect ratio join the toolbar. On narrower displays they move below the actions.

Inside the selector, **A** captures the area, **F** captures a display and **W** or **Space** starts window selection. Use **S** for scrolling, **O** for OCR or **R** for recording with the same selection. **T** toggles the timer and keeps the selection open. When the timer is on, its button shows the delay in seconds. The toolbar stays outside the saved image.

### Live and frozen selections

Under **Settings → Capture**, switch on **Magnify while selecting** for fine alignment. It starts off. **Selection guides** controls the crosshairs separately. Edge detection and magnification require a screen snapshot.

Capture Tools can freeze the selection while you adjust it. For direct area captures, enable **Freeze area selection**. A delay, pointer inclusion or temporarily hiding desktop icons requires a live capture. Leave those options off when you want to preserve a transient state from the snapshot.

Use [Live Pin](LOCAL_TOOLS.md#keep-a-region-in-view) or [Capture workflow](LOCAL_TOOLS.md#document-a-procedure) under **More Capture Options** for a region that updates over time.

**More Capture Options → Hide Desktop Icons** covers the desktop icons until you choose **Show Desktop Icons**. The setting **Hide desktop icons during capture** applies temporarily. Neither action moves your files.

## Choose a destination

To check one area before it reaches any automatic destination, choose [Review Area Before Copying](PRIVACY.md#review-area-before-copying). Drag a rectangle and check the covered PNG in the same window.

Use **More Capture Options** when you know what you want to do before selecting. Choose **Capture Area & Annotate**, **Copy to Clipboard**, **Save…** or **Keep on Screen**. Each routes the shot directly to the named action. A dedicated save follows the Previews save preference.

Automatic saving applies to standard captures. History and automatic clipboard copy can still receive the original when you choose a dedicated action such as **Capture Area & Annotate**. Check [General settings](SETTINGS.md#general) before capturing sensitive content.

## Self-Timer

Press **T** or click the timer in the selector. The button turns blue and shows the delay. Your selection stays in place. Press **T** again to switch it off. The setting persists across captures and launches.

![The five-second timer is enabled in the selection toolbar](screenshots/timer.png)

For keyboard shortcuts and full-screen captures, enable **More Capture Options → Self-Timer** from the menu bar before starting. The checkmark indicates that it is on. In [Settings → Capture](SETTINGS.md#capture-and-files), set the delay from 1 to 99 seconds. It starts at five seconds and is off by default.

- For an area or OCR, the timer starts after selection. Recorte reads live pixels at the end of the delay. Use the dimensions and lock in Capture Tools for a fixed size, or **Capture Previous Area** to reuse the last rectangle.
- For a window, click the window first. For multiple displays, there is one countdown for the whole set. When capturing all displays, Recorte discards an incomplete batch. If a display disconnects during capture, wait for the display layout to settle and try again.
- For scrolling, the countdown runs once before sampling. For the ruler, it runs before the desktop freezes.
- For video and GIF, the shared timer supplies the initial delay. After you choose an area, click the blue delay or press **T** to turn it off for this recording. This also suppresses any default video countdown.

<img src="screenshots/capture-countdown.png" alt="Three seconds left on the capture timer" width="120">

The large number counts down once per second. It floats over the selected area or display and lets clicks pass through. The panel disappears before capture. On macOS 26 the counter and recording controls use clear Liquid Glass. Reduce Transparency and Increase Contrast switch to the regular style. Earlier versions use a translucent system material. **Reduce Motion** keeps the number visible and turns off the digit animation.

## Text and codes

| Source | Editable result |
| :---: | :---: |
| ![Highlighted document with short instructions](screenshots/highlighter-output.png) | ![The same words in the text review window with a character count and Copy text](screenshots/ocr.png) |

Press **⌃⌥T** and drag over text, a QR code or a barcode. Recorte uses local Vision recognition, detects language automatically and appends decoded payloads after text lines. Edit the result and check similar characters such as **0** and **O**. Enable **Remove line breaks** to join lines with spaces on copy. Use **Copy text** when ready. Review links before opening them.

A direct OCR capture goes to this review and bypasses normal screenshot history, automatic saving and automatic copy. You can also recognize an existing preview from its context menu or use **More → Capture Text** in the editor on the rendered image.

---

[All guides](README.md) · [Work with the floating preview →](QUICK_ACCESS.md)
