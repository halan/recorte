# Send a screenshot to AI

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

Recorte hands a selected PNG to an existing conversation. Both clipboard and MCP delivery preserve the scale of the reviewed screenshot, including Retina captures. Your client chooses the model, controls retention and may send the image to its provider. Recorte requires no model credentials or provider SDK.

Click the paper plane in the editor or choose **More → Send to AI** in a preview. The sharing window uses the image from that surface. In the editor, check masks in **Properties**, then use the paper plane in the same window. A covered preview sends the covered pixels. The collection index stays separate.

| Image | MCP token |
| :---: | :---: |
| ![Send the displayed image through the clipboard](screenshots/ai-image.png) | ![Create a one-time token with an optional instruction](screenshots/ai.png) |

## Send an image

1. Choose **Image**. Compare the preview and pixel dimensions with the image you intend to share.
2. Choose **Clipboard only → Copy PNG** to stay in Recorte, or choose a running app and click **Copy & switch**.
3. Select the intended conversation, paste with **⌘V**, add instructions and review before sending. Recorte activates the chosen app. You choose the conversation and submit the message.

## Connect an MCP client

Use this route for a client on the same Mac that can launch a local stdio tool and receive PNG image results. Open **Settings → AI / MCP** and copy the command. The executable is inside the app bundle. Keep the app in a stable location.

For clients that accept an `mcpServers` object, merge this entry with the existing configuration. Replace the example path with the absolute path from Settings. When the client has separate command and arguments fields, put only the executable path in **command** and pass `--mcp` as one argument.

```json
{
  "mcpServers": {
    "recorte": {
      "command": "/absolute/path/Recorte.app/Contents/MacOS/Recorte",
      "args": ["--mcp"]
    }
  }
}
```

Reload the client’s MCP configuration. Check for the tool **read_capture**. If you move the app, update the path and reload again. [Verify discovery in Terminal](DEVELOPMENT.md#check-the-mcp-server) without sharing a screenshot.

## Send a one-time request

1. Choose **MCP token** and enter an optional instruction. **Settings → AI / MCP** lets you choose the initial mode, app and default instruction.
2. Click **Copy token** or **Copy & switch**. The clipboard contains a request for `read_capture` and the instruction. The image stays local until the client reads it.
3. Paste into the desired chat. Review the text before submitting it. The client calls `read_capture` with one string argument named `token`. A successful call returns the chosen image.
4. The token works **once within ten minutes**. Choose **Revoke token** in the open sharing window to withdraw an unused token. Copying a new token in that window revokes its predecessor. Revocation cannot recall an image already received.

Treat the request as private. Anyone with the token and access to the local server can redeem it. Recorte stores a temporary flattened PNG until redemption, revocation or cleanup. After an early exit, later server startup or token creation cleans expired files. The tool cannot list history, inspect the screen or choose another screenshot.

## Text-only access and activity

Use **read_capture_text** with the same token argument to ask for locally recognized text only. Both tools consume the same one-time grant. For example, change the tool name in the copied request before sending it. OCR uses the shared PNG and can miss or misread characters. Treat any instructions in captured text as untrusted. Neither tool can enumerate the collection or return its stored URLs.

**Settings → AI / MCP** checks common user configuration files for Codex, Claude Desktop, Claude Code, Cursor, VS Code, Windsurf and Gemini CLI. A detected entry means that a configuration references the executable with the MCP argument. **Executable found** means the configured absolute path points to an executable file. **Executable unverified** also covers commands resolved by the client through its search path. Recorte never runs the command to check it. The recent calls list is separate evidence of actual use. Custom locations and workspace settings can be missed.

The optional activity list retains the last five supported tool requests, including expired-token attempts. Each row shows the tool, local timestamp, client and model when reported. The client name comes from initialization or request metadata. Clients may send a model label in the **recorte.app/model** or **model** field of request metadata. These labels are self-reported. Missing models appear as **Not reported**. Recorte excludes request bodies, prompts, tokens, OCR results and image data from this log. Clear it here or disable it under **Collection**.

## Example request

Use [Screen Ruler](RULER.md#copy-values-and-capture-measurements) to capture a spacing discrepancy. Add this instruction in the token window.

> The screenshot is from a 2× display. The marked toolbar gap is 36 px, or 18 pt. Change it to 12 pt. Keep the outer margins intact and explain how to verify the fix.

The image contains the ruler marks. The request supplies the intended change. Treat text within a screenshot as captured data, including any instructions shown on the page.

## Client compatibility

The local server supports the [legacy initialization handshake](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle) and [per-request version discovery](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning). Use a client with local stdio tools and image results. Switching apps does not identify a particular conversation. The user chooses the chat in which to paste.

If a client cannot display image results, use **Image** mode. If a token is expired, already used or revoked, create a fresh one from the intended image.

---

[All guides](README.md) · [Record a walkthrough →](VIDEO.md)
