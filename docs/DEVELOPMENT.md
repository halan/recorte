# Development and local QA

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Build from source

Follow [setup](SETUP.md#build-and-run). See [architecture and module ownership](ARCHITECTURE.md), [behavior specifications](SPECS.md) and [proposed experiments](PROPOSALS.md). Use [VERSION](../VERSION) for the release number and the bundled Settings window to check which version is running.

## Developer commands

Run `./dev doctor` from a checkout. Use `./dev build` to compile and `./dev run` to build and open the app. Existing shell scripts remain available. The project uses Swift 6 and Node.js 22 or later for documentation and reports.

| Command | Purpose |
| --- | --- |
| `./dev tools` | Download checksum-pinned SwiftLint 0.65.1 and Periphery 3.8.0 through GitHub CLI into the local build cache. Review tool updates before changing the pins. |
| `./dev format` | Rewrite tracked Swift source and test directories using the project configuration. Review before committing. |
| `./dev lint` | Check formatting without rewriting. Run SwiftLint if installed. Set `REQUIRE_SWIFTLINT=1` to require it. Complexity warnings identify review candidates. Errors fail the command. |
| `./dev strict` | Compile the app with complete concurrency checks and warnings as errors. |
| `./dev test` | Run Swift tests. Pass SwiftPM arguments such as `--filter RecordingLifecycle`. |
| `./dev coverage` | Run instrumented tests, then open `Artifacts/Coverage/index.html` manually. The module report in `modules.json` tracks changes since the last local run. |
| `./dev unused` | Inspect the coverage build index with Periphery. Refresh coverage after changing code. Verify dynamic AppKit callbacks and public uses before deleting anything. |
| `./dev docs` | Check Markdown links, screenshots, version and reporting tests. |
| `./dev qa` | Run quiet QA, including offscreen image comparisons. |
| `./dev desktop changed` | Open only the selected desktop suites in English. Append a locale to override English. |
| `./dev desktop en` | Open the integrated English desktop harness. Omit the language for every locale. |
| `./dev verify` | Run lint, strict compilation and local QA. |
| `./dev benchmark` | Run the optional release image benchmark on an idle Mac. |
| `./dev release` | Build and verify an unsigned local installer. |

Unit coverage checks the six core targets at 90%, MacAdapters at 70% and RecorteApp at 14%. These are regression floors. Aim for 85% in the adapters, 35% in the app and at least 90% for new domain rules. Desktop interactions run separately. Use Swift 6.3 for consistent formatting. Keep mechanical changes in separate commits.

## Deliver a change

Start from an up-to-date `main` and use a short-lived branch. Check for outstanding local work and open pull requests first. Include the code, version, guide and corresponding synthetic screenshots in the same pull request. Run the checks below, publish the branch, confirm its remote commit and review CI before merging.

After the merge, start with a clean working tree and run the following commands.

```sh
git fetch origin
git switch main
git merge --ff-only origin/main
zsh scripts/check-sync.sh
```

The last command checks the live remote branch, local commit and working tree, including untracked files. It exits unsuccessfully if any check fails or the remote cannot be verified. It can use the GitHub CLI when Git transport is unavailable for this repository. If the branches diverge, preserve the local work and reconcile the commits before continuing.

## Keep the README current

1. Check the [project home](../README.md) and the relevant guide pages when changing behavior, defaults, controls, requirements or the version. Update the example, shortcut, caption and alt text wherever the feature appears.
2. Run the [desktop checks](#tests) on the final interface. Review the English synthetic output against the existing screenshots, including other views that share a toolbar or inspector. Update affected assets in the same pull request. Repeat after any late interface changes.
3. Run `node scripts/check-docs.mjs` to check the README release number, local links, section targets and nonempty linked images. Inspect the images yourself for accuracy and private data.
4. Describe the reviewed text and visuals in the pull request. For product changes, CI checks for an updated README and at least one updated linked visual. If either remains accurate, explain why on its own line using the appropriate form below. Editing the description reruns the documentation check.
5. After merging, compare the published README and linked images on GitHub with the reviewed files on the merged commit.

```text
README unchanged — The change only affects the internal OCR cache.
Screenshots unchanged — The fix changes cache invalidation without changing the interface.
```

## Languages

Keep source code, comments, documentation and test messages in English. Wrap interface text in `L("English source key")`. Add each key to every `Localizable.strings` file in [Resources](../Resources), preserving formatting placeholders. Put permission prompts in the matching `InfoPlist.strings` files. The build discovers all `.lproj` folders.

## Tests

Every bug fix must include an automated regression test in the same change. Reproduce the failure with a synthetic fixture, assert the observable outcome, and keep the test in the regular suite. Run it against the previous behavior and the fix whenever possible. Report both results and any blocked checks in the PR. For UI bugs, cover the underlying behavior and add a desktop check for the interaction.

Before opening a pull request, run `./dev qa` or `zsh qa-local.sh`. Both run documentation checks, Swift tests, offscreen renders of capture controls, previews, scrolling, guided tips and the ruler, eight permission arrow comparisons, release signing checks, translations and a signed harness build. The desktop harness stays closed. Review `Artifacts/qa-summary.*` for passed, failed and pending stages and `Artifacts/Visual` for image differences. `./dev verify` adds lint and strict compilation. Coverage runs separately with `./dev coverage`.

Desktop checks open windows and take focus. Schedule them for an idle session when changing interactions and before releases. Use `./dev desktop changed` after fetching origin. It compares the working tree to the merge base with origin/main, includes untracked files and uses the CI rules. Documentation alone skips desktop checks. Shared, unknown or empty changes select every suite. See `Artifacts/Suites-*/results.json`. For integrated checks across all languages run `./dev desktop` and review `Artifacts/QA-local.*`. To reuse an unchanged signed harness from quiet QA, run `zsh scripts/qa-desktop.sh pt-BR`. Rebuild after source changes. Explicit suite commands such as `./dev test editor` also open windows.

The CI domain job checks strict concurrency and builds the signed test bundle once. Each language runs independently with its own report. The installer job is independent of desktop results. A missing runner or a skipped permission check leaves that scenario unverified.

The temporary link tests send a synthetic PNG through a connected socket pair on every run. The separate HTTP test binds to 127.0.0.1 on an ephemeral port. Only a permission denial from an independent socket probe (EPERM or EACCES) can skip this test locally. A listener failure after a successful probe still fails the test. CI requires TCP. To require the same check on a Mac, run \`RECORTE_REQUIRE_LOOPBACK=1 zsh unit.sh --filter temporaryLinkServesOnlyTheExportOnLoopback\`. Report a skipped loopback check as unverified.

For a repeatable image benchmark, run `RECORTE_BENCHMARK=1 zsh unit.sh -c release --filter detailedMaskWorkload` on an idle Mac. The workload uses eight separate edits on a detailed 4K image, renders the result offscreen, encodes a PNG and undoes all eight steps. After warmup it records 30 samples, p50 and p95 times and process peak resident memory. Use the same test file and machine on both revisions. These figures exclude display latency.

To run individual stages, use the commands below.

```sh
zsh unit.sh
zsh build.sh
```

Run these additional checks in a logged-in macOS session.

```sh
for catalog in Resources/*.lproj; do
  language="${catalog##*/}"
  language="${language%.lproj}"
  "Recorte.app/Contents/MacOS/Recorte" -AppleLanguages "($language)" --test
done
zsh ./qa.sh
# Optional visible checks
zsh scripts/qa-desktop.sh en
```

The command-line tests check the packaged translations, formatting placeholders, image rendering, and filenames. The UI test app opens windows, simulates edits, and writes screenshots and a report to `Artifacts/QA/`. The suite generates a short movie to test Video Editor. To override it, provide a local clip at `Artifacts/QA/source.mov` or a project at `Artifacts/QA/studio-demo.recortevideo` with its companion movie. The test renders the video preview in `Artifacts/QA/video-editor.png`. For a synthetic camera overlay in normal and compact windows, place an empty `camera-only` file beside the test bundle. This also exercises the selector shortcut and generates the sharing examples without using a camera. For dedicated normal and compact snapshots, place an empty `video-only` file beside the test bundle with `studio-demo.recortevideo` and its source movie. Remove the marker to restore the full suite. Use synthetic content if sharing test images. Scrolling tests include a synthetic conversation in a real AppKit scroll view. ScreenCaptureKit samples only the test window when access already exists. Live desktop capture, browser behavior and recording require separate checks.

Use `./dev test all` for independent desktop checks. Each suite runs sequentially in its own signed QA process with fresh output and a three-minute timeout. Inspect `Artifacts/Suites-*/results.json` for elapsed times and failures. A failed process leaves its logs in place and the next suite still runs. The command exits unsuccessfully if any suite failed. Keep the full desktop pass for interactions between features and the complete screenshot inventory.

For the WindowServer routing check alone, run `RECORTE_CHECK_SCROLL_WINDOW=1 zsh unit.sh --filter suggestedScrollClickRequestsAutomaticCapture`. It briefly shows a nonactivating synthetic selector and checks the receiving window without posting input. Quiet QA checks the overlay pixels without showing a panel. Use `RECORTE_CHECK_SCROLL_WINDOW=1 zsh unit.sh --filter liveWheelRecipient` to verify that the click-through border preserves the recipient and a covering control panel blocks delivery. This check shows a small nonactivating window and posts no input.

Run a single suite with `./dev test permissions`, `recording`, `editor`, `collection`, `video`, `privacy`, `selection` or `visual`. The visual suite renders Settings in Dark Aqua with a synthetic owner window, then checks editor window layouts. Append an optional language, for example `./dev test recording pt-BR`. Use `./dev test --filter RecordingLifecycle` for a Swift unit filter. Only run one desktop job at a time on a Mac.

To render the English scrolling controls and private review examples, run `RECORTE_RENDER_COMPONENTS="$PWD/.build/renders" zsh unit.sh --filter renderReviewControls`. The component snapshots use synthetic content, static direction controls and no keyboard focus. Use the desktop harness to check focus and interaction. Review the four PNGs at full size before updating the guide.

For an isolated permission check, build the desktop harness and run it in a fresh folder. The test uses a private pasteboard and synthetic Settings windows. It changes the available display area while keeping the window fixed and starts fresh QA processes with matching, incompatible and unreadable signing requirements. Permission decisions are simulated. The test never grants permission or captures the desktop.

```sh
folder="$(mktemp -d Artifacts/PermissionGuide.XXXXXX)"
ditto "Artifacts/QA/Recorte UI Test.app" "$folder/Recorte UI Test.app"
touch "$folder/guide-only"
"$folder/Recorte UI Test.app/Contents/MacOS/Recorte" -AppleLanguages "(en)"
```

The regular unit suite supplies synthetic Accessibility attributes to the same list interpreter as the app. It checks separate labels, switch titles and descriptions, missing rows, unrelated removals, incomplete footers and unsupported layouts. The arrow test renders into the footer at 1× and 2×. The former 12 pt spacing must leave pixels there and the current spacing must leave none.

For a manual integration check on a test Mac, use the same project-root Recorte.app throughout. With an existing incompatible grant and Accessibility already enabled, confirm that the first list shows the old entry, both footer buttons stay visible and removing the entry advances the card. With Accessibility unavailable, confirm that Next works without a new request. After dragging, follow the system prompts, reopen the same bundle and start Capture Area again. Record the macOS version, display scale and result without sharing Settings screenshots or permission data.

To distinguish a failed drag from a failed grant on a development Mac, filter Console for the Recorte process and the `PermissionDrag` category. The two flags indicate whether the drag carried the running app’s file URL and whether a destination accepted it. Neither flag establishes access. Confirm that a new Capture Area command opens the selector after relaunch.

For an isolated run of the local tools after building the desktop harness, use a fresh folder. This keeps focus-dependent tasks in the full suite and exercises synthetic project reopening, Spotlight, Smart Move, monitor recovery, batch and pointer controls without accessing a display stream.

```sh
folder="$(mktemp -d Artifacts/LocalTools.XXXXXX)"
ditto "Artifacts/QA/Recorte UI Test.app" "$folder/Recorte UI Test.app"
touch "$folder/local-tools-only"
"$folder/Recorte UI Test.app/Contents/MacOS/Recorte" -AppleLanguages "(en)"
```

### Review screenshots

![A synthetic scene exercises the capture selector without exposing a private desktop](screenshots/selection-default.png)

Check the matching images and `screen-tests.txt` in each output folder. Review long labels, dark and light surfaces, Retina geometry, edge pixels and the final delivered file. The recording fixture tests its own window. Record a real region separately when testing macOS permissions. Report any stages skipped in local QA.

Use English fixtures with invented data for public [screenshots](screenshots/). Review screenshots at full size for file paths, personal data, private previews and tokens. Never use a personal inbox as a documentation fixture. Keep machine-specific output in `Artifacts/`.

## Verify the installer

Run `zsh scripts/package.sh` to stage a clean release in a temporary directory, create the native package and validate it. This does not install the app. The script forwards Swift build flags. Each package contains one architecture. Increment `CFBundleVersion` in `Resources/Info.plist` on release.

The verifier expands the package, checks the destination and upgrade policy, validates the ad hoc signatures, checks Installer’s active package and compares both localized pages with the source strings. It runs the extracted app’s command-line tests. Only run it on trusted local builds.

```sh
package="Recorte-$(cat VERSION)-$(uname -m).pkg"
(cd Artifacts/Installer && shasum -a 256 -c "$package.sha256")
zsh scripts/check-package.sh "Artifacts/Installer/$package"
```

For desktop QA, open the package and inspect the introduction and installation type. Test installation and upgrades separately on a disposable Mac. Check the resulting app version, first capture, native selection and MCP command. Add matching welcome and conclusion strings in [Installer](../Installer) for every new app language.

CI retains the unsigned package and checksum as test artifacts for five days. A checksum detects changes to the file. Public distribution still needs Developer ID signing and notarization.

## Check the MCP server

From the repository root, query the local server without creating or redeeming a token.

```sh
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | \
  "Recorte.app/Contents/MacOS/Recorte" --mcp
```

Check that `result.tools` contains `read_capture` with a required string argument named `token`. For an end-to-end test use [Send to AI](AI.md) with synthetic imagery and a local MCP client. Verify one successful read, rejection of a second read, and rejection of a separate revoked token.

## Versioning

[VERSION](../VERSION) follows `major.minor.patch`. Fixes and visual refinements increment the patch. New features and workflow changes increment the minor version. The project will stay on 0.x until its first stable release.

---

[All guides](README.md) · [Read the architecture →](ARCHITECTURE.md)

## Offline component review

Use the same output variable with the GuidedTourTests filter to render the capture toolbar, spotlight and first tip over a synthetic desktop. The fixture supplies a fixed target because ImageRenderer cannot host AppKit anchors. The desktop suite checks real anchor discovery and navigation on a synthetic OCR window, then composites its guide panels.

Run `RECORTE_RENDER_COMPONENTS=/tmp/recorte-components zsh unit.sh --filter InteractionRenderTests` from the project root to render the SwiftUI toolbar, compact warning, image controls, recording controls and miniature desktops. Use English with the timer disabled for guide illustrations. The fixtures use a synthetic dashboard and a static More symbol. They exercise layout without opening windows. Inspect native menus, glass, keyboard focus, gestures, hover and the final capture separately in the desktop suite.

### Local bundle recovery

Use `./dev build` or `./dev run` from the primary checkout. Both check the staged signature and identifier before updating the root bundle in place. Stop any running Recorte first. A changed ad hoc signature can still require a new grant. Keep the same trusted signing identity for upgrades. Use `./dev identity` to inspect registered copies and compare running code with the root bundle. It never changes grants.

Every replacement prints a recovery command such as `./dev restore backup.ABC123`. This verifies the archived bundle before restoring it and backs up the current valid build. Archives live under `Artifacts/Local` until you remove them. Linked worktrees support QA only. QA uses a temporary build and a separate desktop identifier.

### Visual checks and diagnostics

Run `./dev snapshots` for deterministic, offscreen renders of the permission arrow. The eight fixtures use light and dark backgrounds at 1× and 2× in a compact crop at rest with Reduce Motion and a wider crop at the peak of the jump. They cover the arrow only. Use desktop QA for layout, text and interactions. The comparison ignores channel deltas up to 8 and fails above 0.1% changed pixels. Inspect reference, actual and highlighted difference PNGs with counts in `Artifacts/Visual`. Run `./dev snapshots record` only for intentional changes, inspect every updated file under `Fixtures/Visual` and commit those references with the UI change.

Use `./dev sanitize address` and `./dev sanitize thread` separately. Both accept Swift test filters and isolate build products. `./dev benchmark` records the release 4K mask workload in `Artifacts/Benchmark/latest.log`. With Xcode selected and the root application already open, `./dev profile` attaches Time Profiler for 20 seconds. Keep traces local because they may contain private activity.

The documentation workflow checks every pull request, including module import boundaries. Documentation-only PRs skip macOS jobs. Changes confined to image editing, video or privacy run the corresponding independent English desktop suites alongside unit, visual and signed bundle checks. Shared files and unknown paths run the full matrix and installer. Main, weekly and manual checks also use the full matrix. Weekly and manual runs add both sanitizers, module coverage and the release benchmark.

The full desktop script runs Collection first in a dedicated process per language. Check both `collection-tests.txt` and `screen-tests.txt` in the same output directory. A missing or incomplete Collection report fails the run.
