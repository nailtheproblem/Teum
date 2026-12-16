import AppKit

let app = NSApplication.shared
let delegate = TeumApp()
app.setActivationPolicy(.accessory)
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }
