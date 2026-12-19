import Cocoa
import Darwin
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    // 嵌入式 CPython + libtorch 在 AppKit 退出流程里 finalize 时会互相等 GIL，
    // 继续走 exit() 的 C++ 析构就会永久卡住。进程边界直接退出，绕开这段
    // 不可靠的清理；所有用户数据都由 Dart 侧同步写入本地文件。
    _exit(0)
  }
}
