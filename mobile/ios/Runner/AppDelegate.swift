import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let colaConversion = DispatchQueue(label: "powerlifting_ai.jpeg", qos: .userInitiated)

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ConversorJpeg") else { return }
    // Mismo canal que en Android (MainActivity.kt): fotograma de la cámara -> JPEG.
    let canal = FlutterMethodChannel(name: "powerlifting_ai/imagen", binaryMessenger: registrar.messenger())
    canal.setMethodCallHandler { [weak self] call, result in
      guard call.method == "aJpeg", let args = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.colaConversion.async {
        let jpeg = AppDelegate.aJpeg(args)
        DispatchQueue.main.async {
          if let jpeg = jpeg {
            result(FlutterStandardTypedData(bytes: jpeg))
          } else {
            result(FlutterError(code: "JPEG", message: "No se pudo convertir el fotograma", details: nil))
          }
        }
      }
    }
  }

  /// En iOS la cámara entrega BGRA8888 en un solo plano (ImageFormatGroup.bgra8888).
  private static func aJpeg(_ args: [String: Any]) -> Data? {
    guard let ancho = args["width"] as? Int, let alto = args["height"] as? Int, ancho > 0, alto > 0,
          let planos = args["planes"] as? [FlutterStandardTypedData], let plano = planos.first,
          let pasos = args["rowStrides"] as? [Int], let paso = pasos.first else { return nil }
    let calidad = CGFloat(min(max((args["quality"] as? Int) ?? 70, 1), 100)) / 100.0
    guard let proveedor = CGDataProvider(data: plano.data as CFData) else { return nil }
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue
                            | CGImageAlphaInfo.premultipliedFirst.rawValue)
    guard let imagen = CGImage(width: ancho, height: alto, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: paso, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info,
                               provider: proveedor, decode: nil, shouldInterpolate: false,
                               intent: .defaultIntent) else { return nil }
    return UIImage(cgImage: imagen).jpegData(compressionQuality: calidad)
  }
}
