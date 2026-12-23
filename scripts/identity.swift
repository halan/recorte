import AppKit
import Security

// Read-only inspection. Never register another copy or request access.
let expected = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let id = "local.halan.Recorte.studio"
let workspace = NSWorkspace.shared
let copies = workspace.urlsForApplications(withBundleIdentifier: id)
print("Registered copies:", copies.count)
for url in copies { print(" ", url.path) }
print("Preferred copy:", workspace.urlForApplication(withBundleIdentifier: id)?.path ?? "none")
let active = NSRunningApplication.runningApplications(withBundleIdentifier: id)
if CommandLine.arguments.contains("--idle") {
  guard active.isEmpty else {
    print("Quit Recorte before replacing the bundle. No sessions were stopped.")
    exit(2)
  }
  exit(0)
}
guard Bundle(url: expected)?.bundleIdentifier == id else {
  print("Missing or unexpected root bundle:", expected.path)
  exit(1)
}
var file: SecStaticCode?
var rule: SecRequirement?
guard SecStaticCodeCreateWithPath(expected as CFURL, [], &file) == errSecSuccess, let file,
  SecStaticCodeCheckValidity(file, [], nil) == errSecSuccess,
  SecCodeCopyDesignatedRequirement(file, [], &rule) == errSecSuccess, let rule
else { exit(1) }
for app in active {
  var guest: SecCode?
  let valid =
    SecCodeCopyGuestWithAttributes(
      nil,
      [kSecGuestAttributePid as String: app.processIdentifier]
        as CFDictionary, [], &guest) == errSecSuccess
    && guest.map { SecCodeCheckValidity($0, [], rule) == errSecSuccess } == true
  let root = app.bundleURL?.resolvingSymlinksInPath().path == expected.path
  print("Process", app.processIdentifier, "root path:", root, "matches signature:", valid)
  guard root && valid else { exit(1) }
}
if CommandLine.arguments.contains("--running") && active.isEmpty { exit(1) }
