import SwiftUI
import AppKit
import Foundation
if CommandLine.arguments.contains("--system-test") {
    _=NSApplication.shared
    tests()
    uiTest()
} else if CommandLine.arguments.contains("--test") {
    tests()
} else if CommandLine.arguments.contains("--probe") {
    let r=Radio()
    r.status={msg,_ in print(msg)}
    r.start()
    let until=Date().addingTimeInterval(18)
    while Date()<until && (r.pipe?.parser.frames ?? 0)<500 {RunLoop.main.run(until:Date().addingTimeInterval(0.1))}
    let count=r.pipe?.parser.frames ?? 0
    print("TX frames",count)
    r.stop()
    exit(count>=500 ? 0:1)
} else {
    let app=NSApplication.shared
    let delegate=Delegate()
    app.delegate=delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
