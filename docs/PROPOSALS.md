# Product proposals for AI-assisted development

These are experiments to evaluate. The shipped MCP tool is `read_capture`. The proposed names below describe possible future operations. No customer usage counts or adoption forecasts are assumed.

## Product direction

Recorte should own the evidence a person chooses to share. The user's existing agent should interpret that evidence and change the code. Keep model selection, provider credentials and billing in the client. Keep capture, redaction, measurements and comparison useful without an agent. A local MCP connection still allows a chosen client to forward approved content to its own provider.

**First experiment.** Take a screenshot, mark a gap, attach its observed and expected sizes and compare the same crop after a change. Use a local PNG and a short text block first. This tests the value of precise feedback before adding another protocol operation.

| Priority | Prototype | Why it could earn repeated use | Effort and main risk |
| --- | --- | --- | --- |
| 1 | Numbered annotations with acceptance criteria | The engineer can ask for a 12 pt gap and specify which toolbar must stay unchanged. An agent receives the approved crop, scale, measurements and targets. | Small to medium. Mixing points, physical pixels and CSS pixels gives a misleading task. |
| 2 | Recapture and compare | Reopen a reference from the Dock, align the same region and alternate images or drag an opacity slider. A difference map highlights changed pixels. | Medium. Flag different scales, unaligned crops and animation as inconclusive. List ignored regions. |
| 3 | A capture requested from the current conversation | An agent calls `request_capture`. A person picks an image, reviews the exact output and confirms. The result follows the requesting tool call. | Medium to high. Two simultaneous clients, timeout and cancellation must never release the wrong image. |
| 4 | A minimal component description | In a browser panel, opt in to selected dimensions, viewport, font, color and spacing. Compare the same component at two widths. | Medium. Exclude HTML, URLs, hidden text, arbitrary attributes and input values by default. |
| 5 | Three-frame reproduction | Mark before, action and failure in Video Editor. Export the three reviewed frames and relative timestamps for a reproducible bug report. | Medium. Exclude unused frames, audio and click history. |
| 6 | Local review package | Select before and after images, criteria, language, scale and coverage gaps. Generate Markdown and PNGs for a pull request without publishing them. | Small. Avoid local paths and make every included image explicit. |

## One portable task

A possible payload beside a numbered PNG, with coordinates relative to the crop. This example is a design sketch.

```json
{
  "instruction": "Match the marked spacing and preserve the toolbar height.",
  "coordinateSpace": "crop-local",
  "unit": "pt",
  "pixelsPerPoint": 2,
  "checks": [
    { "mark": 1, "metric": "horizontalGap", "observed": 18, "expected": 12, "tolerance": 0.5 },
    { "mark": 2, "metric": "toolbarHeight", "expected": 54, "tolerance": 0.5 }
  ],
  "verification": "pending"
}
```

Keep measurement values explicit even if the receiving client resizes the PNG. Only include measurements approved alongside the image. A reviewed copy must be the sole source of thumbnails, extracted text and payloads. Reviewing and sharing remain separate actions. A privacy review must never require an AI client.

## How a conversation could ask for a capture

1. The user asks an agent to inspect a visible problem. The agent invokes `request_capture` with a short purpose. Recorte shows the request locally. It does not choose the frontmost conversation or inspect the display silently.
2. The user chooses a crop, an existing edit or a reviewed copy. The request bypasses automatic saves, clipboard writes and capture history. Recorte shows exactly what will leave the app, including optional metadata. Rejecting or cancelling releases nothing.
3. The response returns through the requesting [MCP tool call](https://modelcontextprotocol.io/specification/2026-07-28/server/tools). A long review could issue a short-lived receipt bound to that client for an explicit `collect_capture` step. Handle [cancellation](https://modelcontextprotocol.io/specification/2026-07-28/basic/patterns/cancellation) and process exit. Never expose a “latest capture” endpoint.
4. A later `compare_captures` operation could work on an authorized pair. An optional `propose_annotations` tool would create a reversible layer for approval. Agent-written text should be treated as untrusted input.

Preserve the single-use token and manual PNG paths. Client capabilities vary. Check the [MCP versioning rules](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning), local server configuration in [VS Code](https://code.visualstudio.com/docs/agent-customization/mcp-servers) and [Gemini CLI](https://geminicli.com/docs/tools/mcp-server/), and [image handling in Claude Code](https://code.claude.com/docs/en/mcp#images-in-tool-results) before relying on an exact image size or retention policy. The current app can focus a running application. That alone does not select a conversation.

## What other tools suggest

The examples below establish existing product behavior. Recorte's adaptations and their likely frequency are hypotheses.

| Existing precedent | Candidate adaptation | First validation |
| --- | --- | --- |
| [Shottr overlays](https://shottr.cc/) | Add side-by-side, blink and opacity comparisons in session history. | Seed margin and color regressions. Count misses and false positives. |
| [Xnapper redaction](https://xnapper.com/) | Provide an explicit action on a reviewed copy to open that flattened image in the separate handoff window. | Compare every delivered pixel with the approved PNG, including under opaque masks. |
| [ShareX workflows](https://getsharex.com/) and [Snagit](https://www.techsmith.com/snagit/features/) | Save two local presets, such as area capture followed by privacy review. | Count steps and accidental clipboard writes during repeated tasks. |
| [ScreenFloat's browser](https://blog.eternalstorms.at/2024/01/17/get-to-know-screenfloat-2-part-iv-the-shots-browser-exporting-printing/) | Search recent error screenshots using on-demand local OCR. Clear the in-memory index together with the image. | Find a known message among similar thumbnails and verify deletion. |
| [Screen Studio captions](https://screen.studio/guide/captions) | Offer editable local captions for narrated demos and an SRT export. | Verify technical terms and timing after trim or speed changes. |
| [Scribe guides](https://support.scribehow.com/hc/en-us/articles/8951146003741-New-User-Guide-Scribe-101) | Let a person select key frames for a numbered walkthrough. | Have a second person reproduce the bug using only the walkthrough. |
| [Snagit text editing](https://support.techsmith.com/hc/en-us/articles/41686859181581-Can-I-edit-text-in-screenshots-created-with-Snagit) | Replace a recognized line on a uniform background for a localization mockup. | Check font, baseline and accented characters. Keep mockups separate from privacy controls. |

## Capture and editing backlog

- **Measurements.** Pin several distances on the same image and move them to the editor. Add horizontal and vertical guides, numbered notes and expected values such as “18 → 12 pt”.
- **Projects.** Reopen a layered screenshot to adjust a cut or a mask. Record framing relative to a window so a later capture can be compared at the same scale. Keep the source local and separate from the flattened export.
- **Long images.** Find empty rows between paragraphs, then split the image there for numbered sharing. Assemble several captures into a report. An optional walkthrough could turn selected clicks into numbered steps.
- **Evidence mode.** Preserve source frames, their order, the join log and an original message file when available. Keep source material local by default. Export originals separately from edited copies with a SHA-256 manifest and an optional independently verifiable timestamp. These records document integrity and timing. They cannot establish authorship, truth or legal validity on their own.

## A decision test

Repeat five interface fixes with today's workflow and the prototype. Record time from observation to a clear request, follow-up questions, iterations to approval, and known regressions caught by an independent reviewer. Include a changed margin outside the requested region, a mismatched Retina scale and two simultaneous agent sessions. If comparison hides a planted regression, ship the annotated task first and keep the review manual. Collect results locally during the exercise. Do not add background telemetry.
