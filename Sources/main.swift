import AppKit

let app = NSApplication.shared
let delegate = TeumApp(history: .local())
app.setActivationPolicy(.accessory)
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }
