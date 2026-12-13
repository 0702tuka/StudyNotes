import Flutter
import PencilKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // PencilKit availability channel (studynote/pencilkit).
    // PencilKit ships with iOS 13+, and this app targets iOS 15+, so the
    // canvas classes are always present; referencing PKCanvasView keeps the
    // framework linked.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "StudyNotePencilKit") {
      let channel = FlutterMethodChannel(
        name: "studynote/pencilkit",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "isAvailable" {
          _ = PKCanvasView.self
          result(true)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
      registrar.register(
        PencilKitViewFactory(messenger: registrar.messenger()),
        withId: "studynote/pencilkit_view"
      )
    }
  }
}

/// Factory for the dedicated PencilKit canvas platform view.
class PencilKitViewFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    return PencilKitPlatformView(
      frame: frame,
      viewId: viewId,
      messenger: messenger
    )
  }
}

/// PKCanvasView with the system tool picker. Reports the stroke count to
/// Dart on every drawing change; accepts a "clear" call from Dart.
class PencilKitPlatformView: NSObject, FlutterPlatformView, PKCanvasViewDelegate {
  private let canvasView: PKCanvasView
  private let channel: FlutterMethodChannel
  private var toolPicker: PKToolPicker?

  init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger) {
    canvasView = PKCanvasView(frame: frame)
    canvasView.drawingPolicy = .anyInput
    canvasView.backgroundColor = .systemBackground
    channel = FlutterMethodChannel(
      name: "studynote/pencilkit_view_\(viewId)",
      binaryMessenger: messenger
    )
    super.init()
    canvasView.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "clear" {
        self?.canvasView.drawing = PKDrawing()
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    // Show the tool picker once the canvas is in a window.
    DispatchQueue.main.async { [weak self] in
      guard let self = self, let window = self.canvasView.window else { return }
      let picker = PKToolPicker.shared(for: window)
      picker?.setVisible(true, forFirstResponder: self.canvasView)
      picker?.addObserver(self.canvasView)
      self.canvasView.becomeFirstResponder()
      self.toolPicker = picker
    }
  }

  func view() -> UIView {
    return canvasView
  }

  func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
    channel.invokeMethod(
      "drawingChanged",
      arguments: canvasView.drawing.strokes.count
    )
  }
}
