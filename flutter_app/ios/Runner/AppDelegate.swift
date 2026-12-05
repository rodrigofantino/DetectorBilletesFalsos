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
        guard error == nil, let token, !token.isEmpty else {
          DispatchQueue.main.async {
            result(FlutterError(code: "guest_device_proof_failed", message: nil, details: nil))
          }
          return
        }
        // DeviceCheck tokens are single-use. Querying and updating the trial
        // bit each require a separately generated token.
        device.generateToken { updateToken, updateError in
          DispatchQueue.main.async {
            guard updateError == nil, let updateToken, !updateToken.isEmpty,
                  updateToken != token else {
              result(FlutterError(code: "guest_device_proof_failed", message: nil, details: nil))
              return
            }
            result([
              "platform": "ios",
              "deviceToken": token.base64EncodedString(),
              "updateDeviceToken": updateToken.base64EncodedString(),
            ])
          }
        }
      }
    #endif
  }
}
