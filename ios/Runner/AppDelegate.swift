import Flutter
import PDFKit
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Show Petlee reminders even while the app is open (flutter_local_notifications).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BillReader") {
      BillReader.register(messenger: registrar.messenger())
    }
  }
}

/// Reads the text of a bill photo or PDF on the phone itself (Apple Vision and PDFKit, no internet).
/// Returns every line with its box on the page (0..1, top-left origin) so Dart can rebuild the rows.
enum BillReader {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "petlee/bill_reader", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "read", let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let lines = path.lowercased().hasSuffix(".pdf") ? readPdf(path) : readImage(path)
        DispatchQueue.main.async { result(lines) }
      }
    }
  }

  static func readImage(_ path: String) -> [[String: Any]] {
    guard let image = UIImage(contentsOfFile: path), let cg = image.cgImage else { return [] }
    return recognize(cg, orientation: cgOrientation(image.imageOrientation), page: 0)
  }

  static func readPdf(_ path: String) -> [[String: Any]] {
    guard let doc = PDFDocument(url: URL(fileURLWithPath: path)) else { return [] }
    var out: [[String: Any]] = []
    for i in 0..<min(doc.pageCount, 6) {
      guard let page = doc.page(at: i) else { continue }
      let box = page.bounds(for: .mediaBox)
      // A PDF made by a computer has real text: use it with its line positions.
      if let text = page.string, text.trimmingCharacters(in: .whitespacesAndNewlines).count > 20,
         let lines = page.selection(for: box)?.selectionsByLine(), !lines.isEmpty {
        for s in lines {
          let t = (s.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
          if t.isEmpty { continue }
          let b = s.bounds(for: page)
          out.append(["text": t, "x": (b.minX - box.minX) / box.width, "y": 1 - (b.maxY - box.minY) / box.height,
                      "w": b.width / box.width, "h": b.height / box.height, "page": i, "a": 0.0, "ar": box.width / box.height])
        }
      } else {
        // A scanned PDF: draw the page as a picture and read it like a photo.
        let scale = 2000 / max(box.width, box.height)
        let img = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox)
        if let cg = img.cgImage { out += recognize(cg, orientation: .up, page: i) }
      }
    }
    return out
  }

  static func recognize(_ image: CGImage, orientation: CGImagePropertyOrientation, page: Int) -> [[String: Any]] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false // keeps medicine names and codes as printed
    let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
    let turned = [.left, .right, .leftMirrored, .rightMirrored].contains(orientation)
    let iw = Double(turned ? image.height : image.width), ih = Double(turned ? image.width : image.height)
    do { try handler.perform([request]) } catch { return [] }
    return (request.results ?? []).compactMap { obs in
      guard let t = obs.topCandidates(1).first?.string else { return nil }
      let b = obs.boundingBox // normalised, bottom-left origin
      // Tilt of the line (radians, y pointing down) so Dart can straighten a photo taken at an angle.
      let a = atan2(-Double(obs.topRight.y - obs.topLeft.y) * ih, Double(obs.topRight.x - obs.topLeft.x) * iw)
      return ["text": t, "x": b.minX, "y": 1 - b.maxY, "w": b.width, "h": b.height, "page": page, "a": a, "ar": iw / max(ih, 1)]
    }
  }

  static func cgOrientation(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch o {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }
}
