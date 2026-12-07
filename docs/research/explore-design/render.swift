// Renders each mockup board in src/ to a PNG next to it, with the Mac's own
// WebKit. Local files only: nothing is fetched.
// Usage: swift docs/research/explore-design/render.swift [board.html ...]
import AppKit
import WebKit

let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let src = dir.appendingPathComponent("src")
let args = Array(CommandLine.arguments.dropFirst())
let boards = args.isEmpty
    ? try! FileManager.default.contentsOfDirectory(atPath: src.path).filter { $0.hasSuffix(".html") }.sorted()
    : args

@MainActor
final class Renderer: NSObject, WKNavigationDelegate {
    var queue: [String]
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1600, height: 1000))

    init(_ boards: [String]) {
        queue = boards
        super.init()
        web.navigationDelegate = self
        next()
    }

    func next() {
        guard let name = queue.first else { exit(0) }
        let url = src.appendingPathComponent(name)
        web.loadFileURL(url, allowingReadAccessTo: src)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            let size = try await web.evaluateJavaScript("(()=>{const b=document.querySelector('.board')||document.body;const r=b.getBoundingClientRect();return [Math.ceil(r.right), Math.ceil(r.bottom)]})()") as! [Double]
            web.setFrameSize(NSSize(width: size[0], height: size[1]))
            try? await Task.sleep(for: .milliseconds(300))
            let config = WKSnapshotConfiguration()
            config.rect = NSRect(x: 0, y: 0, width: size[0], height: size[1])
            config.snapshotWidth = NSNumber(value: size[0] * 2)
            let image = try await web.takeSnapshot(configuration: config)
            let name = queue.removeFirst()
            let out = dir.appendingPathComponent(name.replacingOccurrences(of: ".html", with: ".png"))
            let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
            try rep.representation(using: .png, properties: [:])!.write(to: out)
            print("wrote \(out.lastPathComponent) \(Int(size[0]))x\(Int(size[1]))")
            next()
        }
    }
}

let app = NSApplication.shared
let renderer = MainActor.assumeIsolated { Renderer(boards) }
app.run()
