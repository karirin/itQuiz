import Cocoa
import WebKit

// Run from it/. Pass the archived ITBasics.bundle as the first argument to check a build.
let app = NSApplication.shared
let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let folder = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) } ?? cwd.appendingPathComponent("Quiz/ITBasics.bundle")

func profile(_ name: String, attack: Int) throws -> [String: Any] {
    func pose(_ asset: String) throws -> String {
        let file = cwd.appendingPathComponent("RuntimeAssets.xcassets/\(asset).imageset/fallback-0.png")
        return "data:image/png;base64," + (try Data(contentsOf: file)).base64EncodedString()
    }
    return ["name": name, "attack": attack, "idle": try pose("アバター/\(name)"),
            "strike": try pose("LeagueOtomoMotion/\(name)-attack")]
}

@MainActor
final class CompanionCheck: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    let view = WKWebView(frame: NSRect(x: 0, y: 0, width: 390, height: 714))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 390, height: 714), styleMask: .borderless, backing: .buffered, defer: false)
    var saved = ""
    func run() throws {
        window.contentView = view
        view.navigationDelegate = self
        let config = view.configuration.userContentController
        config.add(self, name: "courseProgress")
        let data = try JSONSerialization.data(withJSONObject: profile("ネッキー", attack: 10))
        let source = """
        window.courseCompanion = \(String(decoding: data, as: UTF8.self))
        window.courseState = {version:'hardware-1',chapter:0,progress:{0:{v:6,done:4,otomo:'rabbit'}}}
        """
        config.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        view.loadFileURL(folder.appendingPathComponent("index.html"), allowingReadAccessTo: folder)
        DispatchQueue.main.asyncAfter(deadline: .now()+45) { exit(2) }
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        saved = message.body as? String ?? ""
    }
    func snapshot(_ name: String) async throws {
        guard let prefix = ProcessInfo.processInfo.environment["BASICS_SCREENSHOTS"] else { return }
        try await Task.sleep(nanoseconds: 350_000_000)
        let image = try await view.takeSnapshot(configuration: nil)
        let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: prefix+"-"+name+".png"))
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            do {
                func check(_ code: String, _ args: [String: Any] = [:]) async throws {
                    let script = """
                    const one=q=>document.querySelector(q)
                    const assert=(test,msg)=>{if(!test)throw Error(msg)}
                    const tap=q=>one(q).click()
                    const enterThirdLesson=async()=>{
                        tap('[data-go=start-2]')
                        for(let i=0;one('.lessonEntrance')&&i<30;i++)await new Promise(resolve=>setTimeout(resolve,50))
                        assert(!one('#lime-screen').inert&&!one('.lessonEntrance'),'third lesson transition')
                    }
                    \(code)
                    """
                    _ = try await view.callAsyncJavaScript(script, arguments: args, in: nil, contentWorld: .page)
                }
                try await check("""
                    assert(one('[data-go=area-0]').textContent.includes('1 / 17'),'saved progress')
                """)
                try await snapshot("areas")
                try await check("""
                    tap('[data-go=area-0]')
                    assert(one('.tile[aria-pressed=true]').textContent.includes('レッスン 3'),'current lesson')
                """)
                try await snapshot("lessons")
                try await check("""
                    await enterThirdLesson()
                    assert(one('.enemyBar b').textContent==='50 / 80','weak third lesson')
                    assert(one('.level').textContent==='Lv.1','weak third lesson level')
                    assert(one('.bird').ariaLabel==='ネッキー','weak companion')
                    tap('[data-go=pick0]')
                    for(let i=0;!one('.response')&&i<80;i++)await new Promise(resolve=>setTimeout(resolve,75))
                    assert(one('.enemyBar b').textContent==='40 / 80','first damage')
                    tap('[data-go=next]')
                """)
                let strong = try profile("深海王 リヴァイアス", attack: 1089)
                try await check("""
                    const question=one('.prompt').textContent
                    window.setCourseCompanion(selection)
                    assert(one('.prompt').textContent===question,'lost question')
                    assert(one('.bird').ariaLabel===selection.name,'new companion')
                    assert(getComputedStyle(one('.bird')).backgroundImage.includes(selection.idle),'normal art')
                    assert(getComputedStyle(one('.bird'),'::after').backgroundImage.includes(selection.strike),'attack art')
                    assert(one('.enemyBar b').textContent==='4356 / 8712','switch preserves HP fraction')
                    assert(one('.level').textContent==='Lv.73','switch updates third lesson level')
                    assert(document.documentElement.scrollWidth<=innerWidth,'battle overflow')
                """, ["selection": strong])
                try await snapshot("second-lesson")
                try await check("""
                    tap('[data-go=menu]')
                    tap('.bmenu [data-go=list]')
                    assert(one('.tile[aria-pressed=true]').textContent.includes('続きから'),'back to lessons')
                    await enterThirdLesson()
                    assert(one('.enemyBar b').textContent==='4356 / 8712','saved question')
                    assert(one('.level').textContent==='Lv.73','resumed level uses maximum HP')
                    tap('[data-go=pick0]')
                    for(let i=0;!one('.response')&&i<80;i++)await new Promise(resolve=>setTimeout(resolve,75))
                    assert(one('.stage .foe'),'early knockout')
                    tap('[data-go=next]')
                    assert(one('.enemyBar b').textContent==='3267 / 8712','same enemy')
                    assert(one('.sort')&&one('.foe')&&one('.chain').textContent.startsWith('2'),'last question and combo')
                """, ["selection": strong])
                try await snapshot("last-question")
                window.setContentSize(NSSize(width: 320, height: 568))
                try await Task.sleep(nanoseconds: 200_000_000)
                try await check("""
                    const checkHUD=(level,hp)=>{
                        const name=one('.enemyName')
                        assert(one('.level').textContent===level&&one('.enemyBar b').textContent===hp,'level or HP')
                        assert(name.scrollWidth<=name.clientWidth+1&&one('.enemyBar').getBoundingClientRect().right<=innerWidth,'clipped enemy status')
                    }
                    checkHUD('Lv.73','3267 / 8712')
                    tap('[data-go=menu]')
                    tap('.bmenu [data-go=list]')
                    tap('[data-go=tile-1]')
                    tap('[data-go=start-1]')
                    for(let i=0;one('.lessonEntrance')&&i<30;i++)await new Promise(resolve=>setTimeout(resolve,50))
                    checkHUD('Lv.55','6534 / 6534')
                """)
                try await snapshot("level-320")
                guard !saved.isEmpty, !saved.contains("base64,") else { exit(3) }
                print("PASS companion poses, switching, resume, third lesson, combo and levels at 320pt")
                exit(0)
            } catch { print((error as NSError).userInfo); exit(1) }
        }
    }
}
let runner = MainActor.assumeIsolated { CompanionCheck() }
try MainActor.assumeIsolated { try runner.run() }
app.run()
