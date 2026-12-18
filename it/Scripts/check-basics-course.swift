import Cocoa
import WebKit

// Run from the it directory, or pass the archived ITBasics.bundle path.
let app = NSApplication.shared
let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let folder = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath:$0) } ?? cwd.appendingPathComponent("Quiz/ITBasics.bundle")
let script = try String(contentsOf: cwd.appendingPathComponent("Tests/BasicsCourse.js"), encoding:.utf8)
@MainActor
final class Runner: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    let view = WKWebView(frame: NSRect(x:0,y:0,width:390,height:714))
    let window = NSWindow(contentRect:NSRect(x:0,y:0,width:390,height:714),styleMask:.borderless,backing:.buffered,defer:false)
    var saved: String?
    var phase = 0
    let sizes = [(390,714),(320,568),(402,758),(430,800),(440,840),(1024,768)]
    func run() {
        window.contentView = view
        view.navigationDelegate = self
        view.configuration.userContentController.add(self,name:"courseProgress")
        // Older archived courses use the original fixed-size host.
        if CommandLine.arguments.count == 1 || (try? String(contentsOf: folder.appendingPathComponent("course.js"), encoding: .utf8))?.contains("courseFullscreen") == true {
            view.configuration.userContentController.add(self,name:"courseFullscreen")
        }
        load()
        DispatchQueue.main.asyncAfter(deadline:.now()+65){exit(2)}
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        precondition(message.frameInfo.isMainFrame && message.webView?.url?.lastPathComponent=="index.html")
        if message.name == "courseFullscreen" {
            // Simulate the navigation and tab bars disappearing during the ripple.
            if phase == 0 && message.body as? Bool == true {
                window.setContentSize(NSSize(width:390,height:818))
            }
            return
        }
        saved = message.body as? String
    }
    func load() {
        let styles = view.configuration.userContentController
        styles.removeAllUserScripts()
        if let saved {
            let encoded=Data(saved.utf8).base64EncodedString()
            styles.addUserScript(WKUserScript(source:"window.courseState = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('\(encoded)'), c => c.charCodeAt(0))))",injectionTime:.atDocumentStart,forMainFrameOnly:true))
        }
        view.loadFileURL(folder.appendingPathComponent("index.html"), allowingReadAccessTo:folder)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds:300_000_000)
                for (width,height) in sizes {
                    if phase == 0 && width != 390 {continue}
                    window.setContentSize(NSSize(width:width,height:height))
                    try await Task.sleep(nanoseconds:100_000_000)
                    let result = try await view.callAsyncJavaScript(script, arguments:["phase":phase],in:nil,contentWorld:.page)
                    print(width,height,result ?? "no result")
                    if let prefix=ProcessInfo.processInfo.environment["BASICS_SCREENSHOTS"] {
                        let img = try await view.takeSnapshot(configuration:nil)
                        let dest=URL(fileURLWithPath:prefix+"-\(phase)-\(width).png")
                        try NSBitmapImageRep(data:img.tiffRepresentation!)!.representation(using:.png,properties:[:])!.write(to:dest)
                    }
                }
                if phase == 0 {
                    guard let saved, saved.contains("resume") else {exit(3)}
                    phase = 1
                    load()
                } else {exit(0)}
            } catch {print((error as NSError).userInfo);exit(1)}
        }
    }
}
let runner=MainActor.assumeIsolated { Runner() }
MainActor.assumeIsolated { runner.run() }
app.run()
