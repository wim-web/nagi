import AppKit
import NagiCore

let arguments = CommandLine.arguments

if arguments.contains("--version") {
    print("Nagi 1.0.0")
    exit(0)
}

if arguments.contains("--self-test") {
    let result = SelfTest.runAll()
    for line in result.lines { print(line) }
    print("自己診断: \(result.passed) 件成功 / \(result.failed) 件失敗")
    exit(result.failed == 0 ? 0 : 1)
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = AppDelegate()
    application.delegate = appDelegate
    application.run()
}
