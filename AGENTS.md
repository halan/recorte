# Delivery workflow

Start each change by checking `git status -sb`, the current branch, open pull requests and the live `main` on GitHub. Fetch before branching. If local and remote state differ, identify unpublished work and preserve it before continuing. Never rely on a cached upstream or discard someone else's edits.

Use a short-lived branch for each coherent change. Keep code, version, guide and matching synthetic screenshots together. Run local QA, inspect the diff and commit only the intended files. Push the branch and confirm its remote commit. Open a pull request with QA results, check CI and merge when authorized. Resolve any failed checks or report the blocker. Avoid starting a new version on top of unpublished work.

After merging, fetch, switch to `main`, fast-forward and run `zsh scripts/check-sync.sh`. Only report full synchronization when it passes. Report the PR, live main SHA, version, QA and any remaining local changes or skipped checks. If publication or merge is pending, say exactly where the work lives. A bundle, a branch push or a README update alone does not complete delivery.

# README and visual review

Review the root README and linked user guide with every product change. Update affected copy, commands, version, links and alt text in the same PR. Regenerate the affected screenshots and demos from the final UI with English synthetic fixtures, including shared controls visible in other examples. Inspect the actual outputs at full size before publishing. Repeat the review after late UI changes. Never publish private captures or blindly copy a QA folder.

Run `node scripts/check-docs.mjs` and report which sections and visuals you reviewed in the PR. For genuinely unaffected text or images, follow the explanation format in docs/DEVELOPMENT.md. After merging, verify the live main README and its linked assets against the reviewed files before reporting delivery.

# Local QA

For live macOS permission checks, use only `Recorte.app` in the primary project root. Verify that the running path and signature match that bundle, including after relaunch. Use simulated permission states in the isolated UI test app for automated regression checks.

Every bug fix must include an automated regression test in the same change. Reproduce the failure with a synthetic fixture, assert the observable outcome, and keep the test in the regular suite. Run it against the previous behavior and the fix whenever possible. Report both results and any blocked checks in the PR. For UI bugs, cover the underlying behavior and add a desktop check for the interaction.

Before opening a pull request, run local QA and inspect the relevant screenshots and outputs. Use `zsh qa-local.sh` or the equivalent stages in the README. Include the results and any unverified steps in the pull request. Use synthetic fixtures and keep private material out of commits and reports.

# Capture review

Use the independent `ux_auditor` reviewer before signing off capture changes. Measure task success, recovery from mistakes, keyboard access, accessibility, readability and exported pixels against Recorte's own specs and synthetic fixtures. Review compact and large windows, display scaling and Reduce Motion. Recheck after fixes and separate observed failures from unverified states. Keep private evidence out of the repository.

Define interactions from user needs and documented platform behavior. Preserve the design rationale and include regression checks for the outcomes.
