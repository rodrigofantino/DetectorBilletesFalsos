import DeviceCheck
import Flutter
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
    let platformChannel = FlutterMethodChannel(
      name: "banknote_guide/platform",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    platformChannel.setMethodCallHandler { call, result in
      guard call.method == "guestDeviceProof" else {
        result(FlutterMethodNotImplemented)
        return
      }
      Self.guestDeviceProof(result: result)
    }
  }

  private static func guestDeviceProof(result: @escaping FlutterResult) {
    #if targetEnvironment(simulator)
      result(FlutterError(code: "guest_device_proof_unavailable", message: nil, details: nil))
    #else
      let device = DCDevice.current
      guard device.isSupported else {
        result(FlutterError(code: "guest_device_proof_unavailable", message: nil, details: nil))
        return
      }
      device.generateToken { token, error in
        DispatchQueue.main.async {
          guard error == nil, let token, !token.isEmpty else {
            result(FlutterError(code: "guest_device_proof_failed", message: nil, details: nil))
            return
          }
          result(["platform": "ios", "deviceToken": token.base64EncodedString()])
        }
      }
    #endif
  }
}
