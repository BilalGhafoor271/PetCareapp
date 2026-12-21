// Reads bill images with Apple Vision, the same way the iPhone app does (ios/Runner/AppDelegate.swift),
// and prints one JSON line per image: {"file": ..., "lines": [{text,x,y,w,h,page,a,ar}, ...]}.
// Used only to make training and test data for the bill model; not part of the app.
// Run: swift tool/bill_model/ocr_vision.swift <image> [<image> ...]   (or a folder)
import Foundation
import Vision
import ImageIO

// Same as the app (BillReader.readImage): read upright; with fewer than 3 prices, try the other turns
// and keep the one with clearly more prices.
func recognize(_ url: URL) -> [[String: Any]] {
  guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return [] }
  var best = recognize(image, .up), bestScore = prices(best)
  if bestScore >= 3 { return best }
  for o: CGImagePropertyOrientation in [.right, .down, .left] {
    let lines = recognize(image, o), score = prices(lines)
    if score >= bestScore + 2 { best = lines; bestScore = score }
  }
  return best
}

func prices(_ lines: [[String: Any]]) -> Int {
  let re = try! NSRegularExpression(pattern: "\\d[.,]\\d{2}(?!\\d)")
  return lines.filter { l in
    guard let t = l["text"] as? String else { return false }
    return re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
  }.count
}

func recognize(_ image: CGImage, _ orientation: CGImagePropertyOrientation) -> [[String: Any]] {
  let request = VNRecognizeTextRequest()
  request.recognitionLevel = .accurate
  request.usesLanguageCorrection = false
  let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
  let turned = [.left, .right].contains(orientation)
  let iw = Double(turned ? image.height : image.width), ih = Double(turned ? image.width : image.height)
  do { try handler.perform([request]) } catch { return [] }
  return (request.results ?? []).compactMap { obs in
    guard let t = obs.topCandidates(1).first?.string else { return nil }
    let b = obs.boundingBox
    let a = atan2(-Double(obs.topRight.y - obs.topLeft.y) * ih, Double(obs.topRight.x - obs.topLeft.x) * iw)
    return ["text": t, "x": b.minX, "y": 1 - b.maxY, "w": b.width, "h": b.height, "page": 0, "a": a, "ar": iw / max(ih, 1)]
  }
}

var files: [URL] = []
for arg in CommandLine.arguments.dropFirst() {
  var isDir: ObjCBool = false
  if FileManager.default.fileExists(atPath: arg, isDirectory: &isDir), isDir.boolValue {
    let items = (try? FileManager.default.contentsOfDirectory(atPath: arg)) ?? []
    for f in items.sorted() where f.hasSuffix(".png") || f.hasSuffix(".jpg") || f.hasSuffix(".jpeg") {
      files.append(URL(fileURLWithPath: arg).appendingPathComponent(f))
    }
  } else {
    files.append(URL(fileURLWithPath: arg))
  }
}
for f in files {
  let out: [String: Any] = ["file": f.lastPathComponent, "lines": recognize(f)]
  if let d = try? JSONSerialization.data(withJSONObject: out), let s = String(data: d, encoding: .utf8) { print(s) }
  fflush(stdout)
}
