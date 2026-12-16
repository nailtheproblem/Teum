import Foundation

/// One short-lived process per explicit click. No polling or persistent helper.
struct FocusShortcut {
    static let name = "Teum Focus"
    let executable: URL
    let identifier: String

    init(identifier: String? = nil, executable: URL = URL(fileURLWithPath: "/usr/bin/shortcuts")) {
        self.identifier = identifier.flatMap(UUID.init(uuidString:))?.uuidString ?? Self.name
        self.executable = executable
    }

    func enable(minutes: Int, completion: @escaping (Bool) -> Void) {
        guard (1...90).contains(minutes) else { completion(false); return }
        let input = Pipe()
        let process = Process()
        process.executableURL = executable
        process.arguments = ["run", identifier]
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        // The input is at most two bytes and fits in the empty pipe.
        input.fileHandleForWriting.write(Data(String(minutes).utf8))
        input.fileHandleForWriting.closeFile()
        process.terminationHandler = { child in
            let success = child.terminationReason == .exit && child.terminationStatus == 0
            DispatchQueue.main.async { completion(success) }
        }
        do {
            try process.run()
            DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak process] in
                if let process, process.isRunning { process.terminate() }
            }
        } catch {
            process.terminationHandler = nil
            completion(false)
        }
    }
}
