# Review private information

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Review Area Before Copying

Choose **More Capture Options → Review Area Before Copying** and drag a rectangle. Use this command for a one-off screenshot that needs checking before any automatic copy. It keeps the capture in memory, bypasses the usual preview, Collection, URL lookup, automatic save and clipboard actions, and leaves your previous area and preferences intact. It cannot start during a Recorte recording, Live Pin or Capture workflow. Finish or discard the review to take another screenshot.

1. Drag across any missed details to cover them in solid black. Use the numbered checkboxes to include or exclude masks. **Undo** reverses an edit. Zoom in to check the edges. Automatic suggestions follow **Scan previews and editor images for sensitive data**. Check the whole image even when the scan finds nothing.
2. Choose **Check PNG** to inspect the flattened pixels. **Back** lets you edit and check again. The previous approval expires when you go back.
3. Choose **Copy Reviewed PNG** to copy exactly what you checked. **Discard** or close the window to leave without copying. The review has no file, project, drag or AI destination. A permission request cancels the pending capture. Start a fresh one after granting access.

| Check and adjust masks | Inspect the final pixels |
| --- | --- |
| ![An opaque manual mask over a build count with undo and Check PNG](screenshots/private-area.png) | ![The flattened result with Back and Copy Reviewed PNG](screenshots/private-proof.png) |

Only the areas you cover are hidden. Other apps may still record your screen or read the clipboard after you copy. A normal capture, including a scrolling capture with review enabled, still follows its usual delivery settings.

## Review in the editor

Select **Privacy** (the crossed-out eye in the left toolbar) to draw a mask or look for sensitive data. **Properties** holds both sets of controls. An orange number counts detected regions that a mask does not fully cover. The count updates when you draw, move, undo or remove masks. An orange **!** means the scan was incomplete. A neutral number counts masks already on the image.

![Two visible email addresses flagged by an orange 2 on the Privacy tool while Arrow stays selected](screenshots/privacy-indicator.png)

The editor reuses the original preview scan when available. Opening a covered preview checks only its visible pixels. The automatic check leaves the image and the active tool unchanged. It does not block copying. Review the result before sharing, even if the badge is absent.

| Workflow | Initial effect | Where changes go |
| --- | --- | --- |
| Preview eye with detected matches | Opaque cover | The current card and its subsequent exports. Choose **More → Restore original** to undo. |
| Find sensitive data or preview → More → Privacy review | Pixelate | Editable suggestions in Properties |
| Mask tool in a new editor | Black Out | Editable annotations on the current canvas until rendered |

## Check a scan

Choose **Privacy review** in **Properties** when the tool reports matches, **Find sensitive data** for a manual scan, or **More → Privacy review** in a preview. Click a suggestion to locate its mask. Switch tools and come back to the eye to continue reviewing. Use the circular arrow to scan again after editing. The local scan looks for names, email addresses, phones, payment card numbers, labeled security codes, CPF and CNPJ identifiers, some credentials, faces and barcodes. **Pixelate** is the initial effect.

![Privacy tool with five numbered regions on a fictional account card and the shared editor controls](screenshots/privacy.png)

- Toggle a numbered region or drag on the image to add a mask. Choose **Black Out** to replace the selected pixels with opaque black. Pixelation and blur can leave information recoverable.
- **Copy edit** and **Export** flatten the selected masks. The original, earlier saves, clipboard copies and the collection index remain unchanged.
- Check the entire image. OCR can miss text. Full name suggestions combine Portuguese and English name patterns, field labels, surname clues and the local name tagging model. On receipts the scanner looks for a name after “Paid by” or “Pago por” and skips recognized date and time combinations when looking for phones. A standalone first name may need a custom rule.
- When OCR puts several fields on one line, check each suggestion separately. For example, in **Name: Maël Dupré Email: qa@example.org**, the name and email should have separate masks.

Hovering over a thumbnail shows the privacy badge. If a scan found matches, clicking the badge covers them immediately. To review first, choose **More → Privacy review**. Choose **Settings → Privacy → Scan previews and editor images for sensitive data** to control automatic scanning. You can still start a review manually. A count of zero cannot establish that the screenshot is safe to share.

## Correct a detection

Use **…** beside a text suggestion to **Ignore** that value in future scans. Unchecking a box only affects the current review. For missed text, open **Privacy rules… → Add rule…**, enter the value and choose **Always mask**. The open review updates after a new scan. Change or remove rules in **Preferences → Privacy**, where you can also turn off automatic scanning.

![Local privacy rules with sample labels for a project code and a support number](screenshots/rules.png)

Rules apply to recognized text on one line. Numbers can match across spaces and common formatting marks. Ordinary text is case-insensitive. Recognized credentials use exact matching. Rules cannot correct unreadable pixels, so use a manual mask if needed. The rule list stores keyed fingerprints, matching metadata and optional visible labels in local app preferences. Use non-sensitive labels. The matching key is stored locally with the rules, so these fingerprints should not be treated as encrypted secrets.

| Missed a value | Flagged a harmless value |
| :---: | :---: |
| ![A new rule with a one-line value and optional label](screenshots/rule-add.png) | ![Ignore selected for a recognized phone number](screenshots/rule-ignore.png) |
| Add an **Always mask** rule, save and verify a new scan. | Choose **Ignore** only if this value should stay visible in future scans. |

For example, use a fictional reference such as `DEMO-4821` to test **Always mask**. Label it *Sample reference*, scan a capture containing it, then remove the test rule. If OCR splits the value across lines, cover it manually.

## Mask in the editor

In **Properties**, choose the redaction bar for **Black Out** (**D**), the mosaic for **Pixelate** (**X**) or the droplet for **Blur** (**U**). The masking tool starts with an opaque cover. A scan starts with pixelation. The zoom, Compare and Drag PNG controls stay below the image.

1. Hover to preview a word, a complete email address or a clear object boundary. Click to apply the selected effect. Recognition runs locally when you open the tool.
2. Drag a rough rectangle to preview edge alignment. Hold **⌥** for manual placement or press **G** to toggle snapping.
3. Orange outlines mark other occurrences. Review them with the arrow, then choose **Mask more** or **Keep visible**. If a sensitive match is pending when you copy, save or share, Recorte asks how to handle it. Moving, shrinking or deleting a mask can reopen that question. A crop checks the regions inside its bounds. Choosing **Keep visible** for the crop leaves the original review pending. Unchecking a suggestion in Properties explicitly excludes that suggestion.
4. Shift-click masks to edit them together or use **⌘A** to select all masks. The menu beside **Privacy** also lets you select all or clear the selection. Move them, change their effect or delete them. Drag a handle on a single mask to resize it. The arrow keys move the selection by one image pixel. Use **⌘Z** to undo.

| 1 · Hover over an address | 2 · Review other matches |
| :---: | :---: |
| ![The target outline encloses the complete address](screenshots/mask-hover.png) | ![An orange border highlights the second occurrence and the tool shows one visible match](screenshots/mask-matches.png) |
| **3 · Select both masks** | **4 · Check the output** |
| ![Two editable opaque masks selected as a batch](screenshots/mask-batch.png) | ![Final PNG with both addresses and the avatar covered](screenshots/mask-output.png) |

A selected mask moves by one image pixel per arrow press, or ten with **Shift**. Use **Delete** to remove selected masks. Check the edges of the target at high zoom, especially punctuation, ascenders, descenders and small avatars.

| Pixelate | Blur |
| :---: | :---: |
| ![The two addresses covered with pixel blocks](screenshots/mask-pixelate.png) | ![The same addresses covered with blur](screenshots/mask-blur.png) |

## Share only the protected copy

1. Use **Black Out** for sensitive text. Inspect the entire result for missed or repeated information.
2. Continue editing directly. **Copy edit** (**⌘C**) writes the flattened result without handles, recognized text or an attached original.
3. For an [AI handoff](AI.md), open the paper plane in the protected editor. Check its preview before copying. The original thumbnail still holds the source.
4. Consider any originals already saved, copied, pinned or left in session history. Applying a mask does not retroactively replace them.

## Where copies can remain

| Action | What remains after you close the window |
| --- | --- |
| Capture with session history on | The original can remain in [history](QUICK_ACCESS.md#pins-and-history) until removed, evicted or the app quits. |
| Save automatically or copy automatically | An original file or clipboard image may already exist before review. Manage these separately. |
| Copy edit | The new rendering contains the visible edits. Existing source files, past exports and the original editor stay independent. |
| Drag into another app | A transfer can leave a temporary PNG for delayed reads. A receiving app may retain its own copy. |
| Create an [MCP token](AI.md#send-a-one-time-request) | A local PNG is held for one-time redemption. Closing the window does not revoke an unused token. Revoke it before closing or allow it to expire. |
| Save an [image project](LOCAL_TOOLS.md#save-an-editable-image) | The file contains the full original, including content behind masks. |
| Export a [workflow](LOCAL_TOOLS.md#document-a-procedure) or bug report | Review every frame and caption. Workflow screenshots do not apply automatic masks. |
| Create an [expiring link](LOCAL_TOOLS.md#share-for-five-minutes) | The Mac serves the rendered PNG on the local subnet over unencrypted HTTP for up to five minutes. Copies already downloaded remain available. |
| Save a [video project](VIDEO.md#save-a-project-or-export) | The original movie remains in full, including trimmed sections. Share the rendered export when you intend to share only the selected interval. |

---

[All guides](README.md) · [Share with an AI client →](AI.md)

## Swift library

[How PII detection works](PII_DETECTION.md) covers match order, Unicode ranges, personal rules and test cases.

Use Swift 6 and macOS 14 or later. Add this checkout as a local Swift package dependency and select the **RecortePII** product. The [example manifest](../Examples/PII/Package.swift) shows how to link it without building the desktop app.

```swift
import RecortePII

let detector = SensitiveTextDetector()
let text = "Nome: Ana Silva\nEmail: qa@example.org"
let matches = detector.regions(in: text)
```

Each match has a string `category` and a `range` for the original input. Results are ordered, do not overlap and stay within one line. Use `text[match.range]` before editing the string. The [example](../Examples/PII/Sources/Example/main.swift) builds a separate masked copy.

The detector recognizes fullwidth ASCII forms and skips zero-width spaces, joiners, direction controls, byte order marks and soft hyphens inside a line. Each returned range still covers the original characters inside the match. For example, **Nome: Ana Silva qa＠example.org** produces separate suggestions for the name and email. Check split lines, lookalike letters and OCR substitutions manually.

Create one detector per serial worker. The default uses local name tagging alongside the rules. Pass `useSystemNames: false` to use only the rules. The library takes text directly. OCR, image masks, saved exceptions, face detection and barcodes belong to the app. Review results for missed or extra matches before sharing.
