import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var quitChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Dart 侧完成 Python finalize 后，通过这个通道再触发一次真正的退出。
    // 第一次退出请求由 Dart 返回 cancel，避免 Flutter 提前拆 Dart VM。
    quitChannel = FlutterMethodChannel(
      name: "aekou/quit",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    quitChannel?.setMethodCallHandler { call, result in
      if call.method == "quit" {
        NSApplication.shared.terminate(nil)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    // Set initial window size matching NetEase Cloud Music (~960x660)
    let screen = NSScreen.main ?? NSScreen.screens.first!
    let width: CGFloat = 960
    let height: CGFloat = 660
    let x = (screen.frame.width - width) / 2
    let y = (screen.frame.height - height) / 2
    let frame = NSRect(x: x, y: y, width: width, height: height)
    self.setFrame(frame, display: true)

    // Make title bar blend with dark app background
    self.titlebarAppearsTransparent = true
    self.titleVisibility = .hidden
    self.styleMask.insert(.fullSizeContentView)
    self.isMovableByWindowBackground = true
    self.backgroundColor = NSColor(red: 0.051, green: 0.051, blue: 0.051, alpha: 1.0) // #0D0D0D

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
