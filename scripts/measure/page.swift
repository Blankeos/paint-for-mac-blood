// page URL SCRIPT.js : opens the old app's page in the same kind of web view as Tauri's, off screen, runs a script in it and prints what it says.
// With KEEP=seconds, and the height of the page without a title bar, it then says what the page and WebKit's processes take, and stays that long.
import AppKit
import WebKit

let a = CommandLine.arguments
typealias Owner = @convention(c) (pid_t) -> pid_t
let owner = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "responsibility_get_pid_responsible_for_pid"), to: Owner.self)
func webkits() -> Set<pid_t> {
    var all = [pid_t](repeating: 0, count: 8192), b = [CChar](repeating: 0, count: 256)
    let n = Int(proc_listallpids(&all, Int32(all.count * 4)))
    return Set(all.prefix(n).filter { $0 > 0 && proc_name($0, &b, 256) > 0 && String(cString: b).hasPrefix("com.apple.WebKit") && owner($0) == owner(getpid()) })
}
let before = webkits()
var clock = mach_timebase_info(); mach_timebase_info(&clock)
func usage(_ pid: pid_t) -> rusage_info_v4 {
    var i = rusage_info_v4()
    _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) } }
    return i
}
func worked(_ pid: pid_t) -> Double {
    let u = usage(pid)
    let ticks = Double(u.ri_user_time + u.ri_system_time)
    return ticks * Double(clock.numer) / Double(clock.denom) / 1000
}
func ours() -> [pid_t] { [getpid()] + webkits().subtracting(before) }
// How long the processor worked for the page so far, in this process and in WebKit's own, in microseconds.
final class Work: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        var sum = 0.0
        for p in ours() { sum += worked(p) }
        replyHandler(sum, nil)
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let how = WKWebViewConfiguration()
how.websiteDataStore = .nonPersistent()
how.userContentController.addScriptMessageHandler(Work(), contentWorld: .page, name: "work")
let keep = Double(ProcessInfo.processInfo.environment["KEEP"] ?? "0")!
let frame = NSRect(x: 0, y: 0, width: 1220, height: keep > 0 ? 788 : 820)
let web = WKWebView(frame: frame, configuration: how)
let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
window.contentView = web
window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
// A page that nobody sees is slowed down. This one should run as if somebody did, with two pixels to a point. For memory it has what the screen has, like the new app's window.
let seen = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
if web.responds(to: seen) { typealias F = @convention(c) (AnyObject, Selector, Bool) -> Void; unsafeBitCast(web.method(for: seen), to: F.self)(web, seen, false) }
let sharp = NSSelectorFromString("_setOverrideDeviceScaleFactor:")
if keep == 0 && web.responds(to: sharp) { typealias G = @convention(c) (AnyObject, Selector, CGFloat) -> Void; unsafeBitCast(web.method(for: sharp), to: G.self)(web, sharp, 2) }
window.orderFrontRegardless()
web.load(URLRequest(url: URL(string: a[1])!))
let script = try! String(contentsOfFile: a[2], encoding: .utf8)
DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
    web.callAsyncJavaScript(script, arguments: [:], in: nil, in: .page) { r in
        switch r { case .success(let v): print(v); case .failure(let e): print("failed:", e) }
        fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline: .now() + keep) {
            if keep > 0 { let all: [Double] = ours().map { Double(usage($0).ri_phys_footprint) / 1048576 }; print("memory total=\(Int(all.reduce(0, +))) MB", all.map { "\(Int($0))" }) }
            exit(0)
        }
    }
}
app.run()
