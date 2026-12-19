import AVFoundation
import Cocoa
import FlutterMacOS
import MediaPlayer

class MainFlutterWindow: NSWindow {
  private var quitChannel: FlutterMethodChannel?
  private var mediaChannel: FlutterMethodChannel?
  private var remoteCommandsConfigured = false
  private var cachedArtworkKey: String?
  private var cachedArtwork: MPMediaItemArtwork?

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

    // macOS 系统媒体中心与压缩音频真实波形提取通道
    mediaChannel = FlutterMethodChannel(
      name: "aekou/media_center",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    setupRemoteCommands()
    mediaChannel?.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "updateNowPlaying":
        if let args = call.arguments as? [String: Any] {
          self.handleUpdateNowPlaying(args)
        }
        result(nil)
      case "extractWaveform":
        guard let args = call.arguments as? [String: Any],
              let path = args["path"] as? String else {
          result(nil)
          return
        }
        let barCount = (args["barCount"] as? Int) ?? 96
        DispatchQueue.global(qos: .userInitiated).async {
          let bars = Self.extractAudioWaveform(path: path, barCount: barCount)
          DispatchQueue.main.async {
            result(bars)
          }
        }
      default:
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

  private func setupRemoteCommands() {
    guard !remoteCommandsConfigured else { return }
    remoteCommandsConfigured = true

    let center = MPRemoteCommandCenter.shared()

    center.playCommand.isEnabled = true
    center.playCommand.addTarget { [weak self] _ in
      self?.mediaChannel?.invokeMethod("onRemoteCommand", arguments: "play")
      return .success
    }

    center.pauseCommand.isEnabled = true
    center.pauseCommand.addTarget { [weak self] _ in
      self?.mediaChannel?.invokeMethod("onRemoteCommand", arguments: "pause")
      return .success
    }

    center.togglePlayPauseCommand.isEnabled = true
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.mediaChannel?.invokeMethod("onRemoteCommand", arguments: "togglePlayPause")
      return .success
    }

    center.nextTrackCommand.isEnabled = true
    center.nextTrackCommand.addTarget { [weak self] _ in
      self?.mediaChannel?.invokeMethod("onRemoteCommand", arguments: "next")
      return .success
    }

    center.previousTrackCommand.isEnabled = true
    center.previousTrackCommand.addTarget { [weak self] _ in
      self?.mediaChannel?.invokeMethod("onRemoteCommand", arguments: "previous")
      return .success
    }

    center.changePlaybackPositionCommand.isEnabled = true
    center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      let posMs = Int((posEvent.positionTime * 1000.0).rounded())
      self?.mediaChannel?.invokeMethod("onSeek", arguments: posMs)
      return .success
    }
  }

  private func handleUpdateNowPlaying(_ args: [String: Any]) {
    let infoCenter = MPNowPlayingInfoCenter.default()
    let hasContent = (args["hasContent"] as? Bool) ?? false

    if !hasContent {
      infoCenter.nowPlayingInfo = nil
      infoCenter.playbackState = .stopped
      return
    }

    let title = (args["title"] as? String) ?? "Aekou"
    let artist = (args["artist"] as? String) ?? "Aekou"
    let durationMs = (args["durationMs"] as? NSNumber)?.doubleValue ?? 0.0
    let positionMs = (args["positionMs"] as? NSNumber)?.doubleValue ?? 0.0
    let isPlaying = (args["isPlaying"] as? Bool) ?? false
    let speed = (args["playbackSpeed"] as? NSNumber)?.doubleValue ?? 1.0
    let accentHex = (args["accentHex"] as? String) ?? "#00D4B6"
    let initial = (args["initial"] as? String) ?? "♪"

    var info: [String: Any] = [
      MPMediaItemPropertyTitle: title,
      MPMediaItemPropertyArtist: artist,
      MPMediaItemPropertyPlaybackDuration: max(0.0, durationMs / 1000.0),
      MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0.0, positionMs / 1000.0),
      MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
    ]

    let artworkKey = "\(accentHex)|\(initial)"
    if cachedArtworkKey != artworkKey || cachedArtwork == nil {
      cachedArtworkKey = artworkKey
      cachedArtwork = Self.makeVinylArtwork(accentHex: accentHex, initial: initial)
    }
    if let artwork = cachedArtwork {
      info[MPMediaItemPropertyArtwork] = artwork
    }

    infoCenter.nowPlayingInfo = info
    infoCenter.playbackState = isPlaying ? .playing : .paused
  }

  private static func parseHex(_ hex: String) -> NSColor {
    let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    var val: UInt64 = 0
    Scanner(string: cleaned).scanHexInt64(&val)
    if cleaned.count == 6 {
      let r = CGFloat((val >> 16) & 0xFF) / 255.0
      let g = CGFloat((val >> 8) & 0xFF) / 255.0
      let b = CGFloat(val & 0xFF) / 255.0
      return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
    return NSColor(srgbRed: 0.0, green: 0.83, blue: 0.71, alpha: 1.0)
  }

  private static func makeVinylArtwork(accentHex: String, initial: String) -> MPMediaItemArtwork {
    let side: CGFloat = 256
    let size = NSSize(width: side, height: side)
    let accent = parseHex(accentHex)

    let image = NSImage(size: size)
    image.lockFocus()

    let bgRect = NSRect(origin: .zero, size: size)
    NSColor(srgbRed: 0.06, green: 0.065, blue: 0.08, alpha: 1.0).setFill()
    bgRect.fill()

    if let bgGrad = NSGradient(colors: [
      accent.withAlphaComponent(0.32),
      NSColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1.0),
    ]) {
      bgGrad.draw(in: bgRect, relativeCenterPosition: NSPoint(x: -0.3, y: 0.3))
    }

    // Vinyl disc circle
    let discMargin: CGFloat = 22
    let discRect = bgRect.insetBy(dx: discMargin, dy: discMargin)
    let discPath = NSBezierPath(ovalIn: discRect)
    NSColor(srgbRed: 0.10, green: 0.105, blue: 0.12, alpha: 1.0).setFill()
    discPath.fill()
    NSColor.white.withAlphaComponent(0.12).setStroke()
    discPath.lineWidth = 2.0
    discPath.stroke()

    // Center label medallion
    let labelInset: CGFloat = 86
    let labelRect = bgRect.insetBy(dx: labelInset, dy: labelInset)
    let labelPath = NSBezierPath(ovalIn: labelRect)
    if let labelGrad = NSGradient(colors: [accent, accent.blended(withFraction: 0.45, of: .black) ?? accent]) {
      labelGrad.draw(in: labelPath, angle: -45)
    }

    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attrs: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 34, weight: .heavy),
      .foregroundColor: NSColor.white,
      .paragraphStyle: paragraph,
    ]
    let str = NSString(string: initial)
    let textSize = str.size(withAttributes: attrs)
    let textRect = NSRect(
      x: (side - textSize.width) / 2,
      y: (side - textSize.height) / 2,
      width: textSize.width,
      height: textSize.height
    )
    str.draw(in: textRect, withAttributes: attrs)

    image.unlockFocus()
    return MPMediaItemArtwork(boundsSize: size) { _ in image }
  }

  /// Extracts normalized waveform bars from compressed audio formats (.mp3/.m4a/.flac).
  private static func extractAudioWaveform(path: String, barCount: Int) -> [Double]? {
    guard barCount > 0 else { return nil }
    let url = URL(fileURLWithPath: path)
    guard FileManager.default.fileExists(atPath: path),
          let audioFile = try? AVAudioFile(forReading: url) else {
      return nil
    }

    let format = audioFile.processingFormat
    let totalFrames = Int(audioFile.length)
    let channels = Int(format.channelCount)
    guard totalFrames > 0, channels > 0 else { return nil }

    let maxWindow = 1024
    guard let buffer = AVAudioPCMBuffer(
      pcmFormat: format,
      frameCapacity: AVAudioFrameCount(maxWindow)
    ) else {
      return nil
    }

    var energies = [Double](repeating: 0.0, count: barCount)
    for i in 0..<barCount {
      let bucketStart = (i * totalFrames) / barCount
      let bucketEnd = max(bucketStart + 1, ((i + 1) * totalFrames) / barCount)
      let span = bucketEnd - bucketStart
      let framesToRead = min(maxWindow, span)
      let startFrame = bucketStart + (span - framesToRead) / 2

      audioFile.framePosition = AVAudioFramePosition(startFrame)
      buffer.frameLength = 0
      do {
        try audioFile.read(into: buffer, frameCount: AVAudioFrameCount(framesToRead))
      } catch {
        continue
      }

      let count = Int(buffer.frameLength)
      guard count > 0, let channelData = buffer.floatChannelData else { continue }

      var sumSq: Double = 0.0
      var peak: Double = 0.0
      for f in 0..<count {
        var amp: Double = 0.0
        for c in 0..<channels {
          amp += Double(abs(channelData[c][f]))
        }
        amp /= Double(channels)
        sumSq += amp * amp
        if amp > peak { peak = amp }
      }
      let rms = sqrt(sumSq / Double(count))
      energies[i] = 0.62 * rms + 0.38 * peak
    }

    return energies
  }
}
