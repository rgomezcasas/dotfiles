import AppKit
import ApplicationServices

let claudeBundleId = "com.anthropic.claudefordesktop"
let maxSearchDepth = 80
let treeBuildRetries = 10
let treeBuildRetryDelay: TimeInterval = 0.2

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("Usage: press_popup_button <title prefix>\n".data(using: .utf8)!)
    exit(2)
}
let titlePrefix = CommandLine.arguments[1]

guard AXIsProcessTrusted() else {
    FileHandle.standardError.write("Accessibility permission missing for the calling process\n".data(using: .utf8)!)
    exit(3)
}

guard let claude = NSRunningApplication.runningApplications(withBundleIdentifier: claudeBundleId).first else {
    FileHandle.standardError.write("Claude is not running\n".data(using: .utf8)!)
    exit(1)
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func findPopupButton(in element: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if depth > maxSearchDepth { return nil }

    if attribute(element, kAXRoleAttribute) as? String == kAXPopUpButtonRole,
       let title = attribute(element, kAXTitleAttribute) as? String ?? attribute(element, kAXDescriptionAttribute) as? String,
       title.hasPrefix(titlePrefix) {
        return element
    }

    for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
        if let match = findPopupButton(in: child, depth: depth + 1) { return match }
    }
    return nil
}

let app = AXUIElementCreateApplication(claude.processIdentifier)
AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)

for _ in 0..<treeBuildRetries {
    let focusedWindow = attribute(app, kAXFocusedWindowAttribute).map { $0 as! AXUIElement }
    let searchRoot = focusedWindow ?? app
    if let button = findPopupButton(in: searchRoot) {
        exit(AXUIElementPerformAction(button, kAXPressAction as CFString) == .success ? 0 : 1)
    }
    Thread.sleep(forTimeInterval: treeBuildRetryDelay)
}

FileHandle.standardError.write("No popup button titled '\(titlePrefix)…' found in Claude\n".data(using: .utf8)!)
exit(1)
