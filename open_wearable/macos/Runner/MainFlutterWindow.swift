import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.titlebarSeparatorStyle = .none

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerWindowAppearance(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  /// Lets the AppKit title bar use the same surface color as the Flutter page.
  private func registerWindowAppearance(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "open_wearable/window_appearance",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setBackground" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let argb = call.arguments as? NSNumber else {
        result(FlutterError(code: "invalid_color", message: "Expected an ARGB color.", details: nil))
        return
      }
      let value = argb.uint32Value
      self?.backgroundColor = NSColor(
        srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
        green: CGFloat((value >> 8) & 0xFF) / 255,
        blue: CGFloat(value & 0xFF) / 255,
        alpha: CGFloat(value >> 24) / 255
      )
      self?.titlebarAppearsTransparent = true
      result(nil)
    }
  }
}
