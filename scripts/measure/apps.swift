// apps start RUNS APP...          how long each app takes to show its window, and to have drawn in it
// apps memory SECONDS APP [ARG...]  what an app and the WebKit processes it started take, after so many seconds
import AppKit

setvbuf(stdout, nil, _IOLBF, 0)
let a = CommandLine.arguments
typealias Owner = @convention(c) (pid_t) -> pid_t
// The process that another one works for, the way Activity Monitor groups them.
let owner = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "responsibility_get_pid_responsible_for_pid"), to: Owner.self)

// Opened the way the Finder does it, so that the app answers for its own helpers.
func begin(_ app: String, _ args: [String] = []) -> NSRunningApplication {
    let how = NSWorkspace.OpenConfiguration(); how.createsNewApplicationInstance = true; how.arguments = args; how.addsToRecentItems = false
    var got: NSRunningApplication?
    let done = DispatchSemaphore(value: 0)
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: how) { x, e in got = x; if let e { print(e) }; done.signal() }
    done.wait()
    return got!
}
func end(_ p: NSRunningApplication) { let id = p.processIdentifier; kill(id, SIGTERM); while kill(id, 0) == 0 { usleep(20_000) } }
func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1e6 }
func window(_ pid: pid_t) -> CGWindowID? {
    for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]] where w[kCGWindowOwnerPID as String] as? pid_t == pid && w[kCGWindowLayer as String] as? Int == 0 {
        if let b = w[kCGWindowBounds as String] as? [String: Double], b["Height"]! > 300 { return w[kCGWindowNumber as String] as? CGWindowID }
    }
    return nil
}
typealias Look = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
let look = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImage"), to: Look.self)
// Whether the red of the palette is there yet: the window is up long before a web page is. Needs leave to record the screen.
func drawn(_ w: CGWindowID) -> Bool {
    guard let im = look(.null, 8, w, 1)?.takeRetainedValue(), let d = im.dataProvider?.data, let p = CFDataGetBytePtr(d) else { return false }
    let k = im.width / 1220, x = 654 * k
    for y in stride(from: 80 * k, to: 150 * k, by: k) { let c = p + y * im.bytesPerRow + x * 4; if c[2] > 200 && c[1] < 70 && c[0] < 80 { return true } }
    return false
}
func middle(_ x: [Double]) -> Double { let s = x.sorted(); return s[s.count / 2] }
func footprint(_ pid: pid_t) -> Double {
    var i = rusage_info_v4()
    let r = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) } }
    return r == 0 ? Double(i.ri_phys_footprint) / 1048576 : 0
}
func name(_ pid: pid_t) -> String { var b = [CChar](repeating: 0, count: 4096); proc_name(pid, &b, 4096); return String(cString: b) }
func family(_ pid: pid_t) -> [pid_t] {
    var all = [pid_t](repeating: 0, count: 8192)
    let n = Int(proc_listallpids(&all, Int32(all.count * 4)))
    return [pid] + all.prefix(n).filter { $0 > 0 && $0 != pid && owner($0) == pid }
}

if a[1] == "start" {
    var took: [String: [Double]] = [:], full: [String: [Double]] = [:]
    for _ in 0..<Int(a[2])! {
        for app in a[3...] {
            let t = now(), p = begin(app)
            var w: CGWindowID?
            while w == nil && now() - t < 15000 { w = window(p.processIdentifier); usleep(500) }
            took[app, default: []].append(now() - t)
            while w != nil && !drawn(w!) && now() - t < 15000 { usleep(500) }
            full[app, default: []].append(now() - t)
            usleep(900_000)
            end(p)
            usleep(300_000)
        }
    }
    for app in a[3...] { for (what, x) in [("window", took[app]!), ("drawn", full[app]!)] { print("start", what, app, "n=\(x.count) median=\(Int(middle(x))) ms least=\(Int(x.min()!)) worst=\(Int(x.max()!))") } }
} else {
    let p = begin(a[3], Array(a[4...]))
    Thread.sleep(forTimeInterval: Double(a[2])!)
    let all = family(p.processIdentifier).map { ($0, name($0), footprint($0)) }
    print("memory", a[3], "total=\(Int(all.map { $0.2 }.reduce(0, +))) MB", all.map { "\($0.1)=\(Int($0.2))" }.joined(separator: " "))
    end(p)
}
