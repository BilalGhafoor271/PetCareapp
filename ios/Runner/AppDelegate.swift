import CoreImage
import CoreML
import CoreLocation
import CoreMotion
import Flutter
import PDFKit
import UIKit
import UserNotifications
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Show Petlee reminders even while the app is open (flutter_local_notifications).
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    // The walk check: iOS wakes the app in the background when you leave or reach home.
    WalkWatcher.shared.wake()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BillReader") {
      BillReader.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WalkWatcher") {
      WalkWatcher.shared.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PetCutout") {
      PetCutout.register(messenger: registrar.messenger())
    }
  }
}

/// Lifts the pet out of a photo, on the phone (Apple Vision, iOS 17+; no internet): writes a
/// see-through PNG cropped around the pet, and returns what Vision thinks the photo shows
/// (for the matching cartoon). When a person holds the pet, only the animal is kept.
enum PetCutout {
  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "petlee/pet_cutout", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "cutout", let a = call.arguments as? [String: Any], let src = a["path"] as? String, let dest = a["dest"] as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let out = cut(src, dest)
        DispatchQueue.main.async { result(out) }
      }
    }
  }

  static func cut(_ src: String, _ dest: String) -> [String: Any] {
    guard let photo = UIImage(contentsOfFile: src) else { return ["ok": false] }
    // Draw it upright first so the mask and the picture line up.
    let fmt = UIGraphicsImageRendererFormat()
    fmt.scale = 1
    let upright = UIGraphicsImageRenderer(size: photo.size, format: fmt).image { _ in photo.draw(at: .zero) }
    guard let cg = upright.cgImage else { return ["ok": false] }
    let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
    let classify = VNClassifyImageRequest()
    let animals = VNRecognizeAnimalsRequest()
    try? handler.perform([classify, animals])
    let labels: [[Any]] = (classify.results ?? []).filter { $0.confidence > 0.05 }.prefix(12).map { [$0.identifier.replacingOccurrences(of: "_", with: " "), Double($0.confidence)] }
    // Apple's cut-out needs iOS 17 and the Neural Engine; elsewhere (simulator, older iPhones) use the bundled model.
    guard #available(iOS 17.0, *) else { return ["ok": cutWithModel(cg, dest), "labels": labels] }
    let mask = VNGenerateForegroundInstanceMaskRequest()
    do { try handler.perform([mask]) } catch { return ["ok": cutWithModel(cg, dest), "labels": labels] }
    guard let obs = mask.results?.first, !obs.allInstances.isEmpty else { return ["ok": false, "labels": labels] }
    var keep = obs.allInstances
    if let box = animals.results?.max(by: { $0.confidence < $1.confidence })?.boundingBox, let only = instances(obs, inside: box) { keep = only }
    guard let buf = try? obs.generateMaskedImage(ofInstances: keep, from: handler, croppedToInstancesExtent: true) else { return ["ok": false, "labels": labels] }
    let ci = CIImage(cvPixelBuffer: buf)
    guard let out = CIContext().createCGImage(ci, from: ci.extent), let png = UIImage(cgImage: out).pngData(),
          FileManager.default.createFile(atPath: dest, contents: png) else { return ["ok": false, "labels": labels] }
    return ["ok": true, "labels": labels]
  }

  /// Second way to cut the pet out, for when Apple's cut-out can't run: DeepLabV3 (Apple's sample
  /// Core ML model, bundled, runs on the CPU too) marks which pixels are a dog, cat or other animal.
  /// Edges are a little softer than Apple's cut-out.
  static func cutWithModel(_ cg: CGImage, _ dest: String) -> Bool {
    guard let url = Bundle.main.url(forResource: "DeepLabV3", withExtension: "mlmodelc") else { return false }
    let cfg = MLModelConfiguration()
    #if targetEnvironment(simulator)
    cfg.computeUnits = .cpuOnly
    #endif
    guard let ml = try? MLModel(contentsOf: url, configuration: cfg), let vm = try? VNCoreMLModel(for: ml) else { return false }
    let req = VNCoreMLRequest(model: vm)
    req.imageCropAndScaleOption = .scaleFill
    try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([req])
    guard let arr = (req.results?.first as? VNCoreMLFeatureValueObservation)?.featureValue.multiArrayValue, arr.shape.count == 2 else { return false }
    let mh = arr.shape[0].intValue, mw = arr.shape[1].intValue, rs = arr.strides[0].intValue, cs = arr.strides[1].intValue
    let p = arr.dataPointer.bindMemory(to: Int32.self, capacity: arr.count)
    // Pascal VOC classes: bird 3, cat 8, cow 10, dog 12, horse 13, sheep 17. Keep the biggest animal class.
    let animals: Set<Int32> = [3, 8, 10, 12, 13, 17]
    var counts = [Int32: Int]()
    for y in 0..<mh { for x in 0..<mw { let c = p[y * rs + x * cs]; if animals.contains(c) { counts[c, default: 0] += 1 } } }
    guard let best = counts.max(by: { $0.value < $1.value }), best.value > mw * mh / 80 else { return false }
    var px = [UInt8](repeating: 0, count: mw * mh)
    var x0 = mw, y0 = mh, x1 = -1, y1 = -1
    for y in 0..<mh {
      for x in 0..<mw where p[y * rs + x * cs] == best.key {
        px[y * mw + x] = 255
        x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
      }
    }
    guard let provider = CGDataProvider(data: Data(px) as CFData),
          let maskCG = CGImage(width: mw, height: mh, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: mw, space: CGColorSpaceCreateDeviceGray(),
                               bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return false }
    let W = CGFloat(cg.width), H = CGFloat(cg.height), sx = W / CGFloat(mw), sy = H / CGFloat(mh)
    // Smooth the blocky mask up to photo size, then firm the edge up again.
    let mask = CIImage(cgImage: maskCG)
      .transformed(by: CGAffineTransform(scaleX: sx, y: sy)).samplingLinear()
      .clampedToExtent().applyingGaussianBlur(sigma: Double(max(sx, sy)) * 0.9)
      .applyingFilter("CIColorMatrix", parameters: ["inputRVector": CIVector(x: 2.6, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 2.6, z: 0, w: 0),
                                                     "inputBVector": CIVector(x: 0, y: 0, z: 2.6, w: 0), "inputBiasVector": CIVector(x: -0.8, y: -0.8, z: -0.8, w: 0)])
      .applyingFilter("CIColorClamp") // keep the mask between 0 and 1, or the photo gets brighter
      .cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
    let photo = CIImage(cgImage: cg)
    let out = photo.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: mask])
    // crop to the animal (Core Image counts y from the bottom)
    let pad = 4 * max(sx, sy)
    let box = CGRect(x: CGFloat(x0) * sx - pad, y: H - CGFloat(y1 + 1) * sy - pad, width: CGFloat(x1 - x0 + 1) * sx + 2 * pad, height: CGFloat(y1 - y0 + 1) * sy + 2 * pad)
      .intersection(CGRect(x: 0, y: 0, width: W, height: H)).integral
    guard let result = CIContext().createCGImage(out, from: box), let png = UIImage(cgImage: result).pngData() else { return false }
    return FileManager.default.createFile(atPath: dest, contents: png)
  }

  /// The parts Vision lifted out that lie mostly inside the animal's box (drops the person holding it).
  @available(iOS 17.0, *)
  static func instances(_ obs: VNInstanceMaskObservation, inside box: CGRect) -> IndexSet? {
    let m = obs.instanceMask
    CVPixelBufferLockBaseAddress(m, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(m, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(m) else { return nil }
    let w = CVPixelBufferGetWidth(m), h = CVPixelBufferGetHeight(m), row = CVPixelBufferGetBytesPerRow(m)
    let px = base.assumingMemoryBound(to: UInt8.self)
    // box is normalised with the origin at the bottom left; the mask rows go top to bottom
    let x0 = Int(box.minX * CGFloat(w)), x1 = Int(box.maxX * CGFloat(w))
    let y0 = Int((1 - box.maxY) * CGFloat(h)), y1 = Int((1 - box.minY) * CGFloat(h))
    var total = [Int: Int](), inside = [Int: Int]()
    for y in 0..<h {
      for x in 0..<w {
        let label = Int(px[y * row + x])
        if label == 0 { continue }
        total[label, default: 0] += 1
        if x >= x0 && x < x1 && y >= y0 && y < y1 { inside[label, default: 0] += 1 }
      }
    }
    let keep = total.keys.filter { Double(inside[$0] ?? 0) / Double(total[$0]!) > 0.6 && obs.allInstances.contains($0) }
    return keep.isEmpty ? nil : IndexSet(keep)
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


/// The walk check, all on the phone (no internet, no location history kept).
/// Watches a circle around home. When you come back 8 minutes to 4 hours after leaving, it asks
/// the motion chip how long you were walking; if you walked, it shows "Back from a walk?" with a
/// button that logs the walk (handled in Dart by flutter_local_notifications, so the notification
/// carries the keys that plugin looks for).
final class WalkWatcher: NSObject, CLLocationManagerDelegate {
  static let shared = WalkWatcher()
  private var manager: CLLocationManager?
  private let motion = CMMotionActivityManager()
  private let store = UserDefaults.standard
  private let regionId = "petlee.home"
  private var hereResult: FlutterResult?
  private var enableResult: FlutterResult?

  private var lm: CLLocationManager {
    if let m = manager { return m }
    let m = CLLocationManager()
    m.delegate = self
    m.desiredAccuracy = kCLLocationAccuracyHundredMeters
    manager = m
    return m
  }

  /// Make sure region events reach us after iOS relaunches the app in the background.
  func wake() {
    guard store.bool(forKey: "walk.on") else { return }
    _ = lm
    if #available(iOS 17.0, *) { Task { await HomeMonitor.shared.listen { inside in DispatchQueue.main.async { WalkWatcher.shared.crossed(inside: inside) } } } }
  }

  func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "petlee/walk", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "here": self.here(result, always: ((call.arguments as? [String: Any])?["always"] as? Bool) ?? true)
      case "enable":
        let a = call.arguments as? [String: Any] ?? [:]
        guard let lat = (a["lat"] as? NSNumber)?.doubleValue, let lng = (a["lng"] as? NSNumber)?.doubleValue else { result("unsupported: no home"); return }
        self.store.set(lat, forKey: "walk.lat")
        self.store.set(lng, forKey: "walk.lng")
        self.store.set(a["pet"] as? String ?? "your dog", forKey: "walk.pet")
        self.store.set(a["minAway"] as? Int ?? 8, forKey: "walk.minAway")
        self.enable(result)
      case "disable":
        let wasOn = self.store.bool(forKey: "walk.on")
        self.store.set(false, forKey: "walk.on")
        for r in self.lm.monitoredRegions where r.identifier == self.regionId { self.lm.stopMonitoring(for: r) }
        if #available(iOS 17.0, *), wasOn { Task { await HomeMonitor.shared.clear() } }
        self.store.removeObject(forKey: "walk.exit")
        result(nil)
      case "launchAction": result(nil) // iPhone taps arrive through flutter_local_notifications
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: where am I (to save home)

  /// [always]: the walk check needs "Always"; the Lost & found map only needs "While using the app".
  private func here(_ result: @escaping FlutterResult, always: Bool = true) {
    hereResult?(nil)
    hereResult = result
    switch lm.authorizationStatus {
    case .notDetermined: if always { lm.requestAlwaysAuthorization() } else { lm.requestWhenInUseAuthorization() } // continues in didChangeAuthorization
    case .denied, .restricted: finishHere(nil)
    default: lm.requestLocation()
    }
  }

  private func finishHere(_ loc: CLLocation?) {
    guard let r = hereResult else { return }
    hereResult = nil
    if let l = loc { r(["lat": l.coordinate.latitude, "lng": l.coordinate.longitude]) } else { r(nil) }
  }

  // MARK: watching home

  private func enable(_ result: @escaping FlutterResult) {
    if #unavailable(iOS 17.0), !CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) { result("unsupported: no region monitoring"); return }
    enableResult?("denied")
    enableResult = result
    // ask for motion now too, so the check can tell walking from driving later
    if CMMotionActivityManager.isActivityAvailable() {
      motion.queryActivityStarting(from: Date().addingTimeInterval(-60), to: Date(), to: .main) { _, _ in }
    }
    switch lm.authorizationStatus {
    case .authorizedAlways: startMonitoring()
    case .notDetermined: lm.requestAlwaysAuthorization() // continues in didChangeAuthorization
    case .authorizedWhenInUse: lm.requestAlwaysAuthorization()
    default: finishEnable("denied")
    }
    // if the person keeps "While using", iOS may not call back: answer after a while
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
      guard let self = self, self.enableResult != nil else { return }
      if self.lm.authorizationStatus == .authorizedAlways { self.startMonitoring() } else { self.finishEnable("denied") }
    }
  }

  private func startMonitoring() {
    let lat = store.double(forKey: "walk.lat"), lng = store.double(forKey: "walk.lng")
    for r in lm.monitoredRegions where r.identifier == regionId { lm.stopMonitoring(for: r) }
    store.removeObject(forKey: "walk.exit")
    if #available(iOS 17.0, *) {
      // iOS 17+: CLMonitor (the older region monitoring is not available on newer systems)
      Task { [weak self] in
        await HomeMonitor.shared.set(lat: lat, lng: lng)
        await HomeMonitor.shared.listen { inside in DispatchQueue.main.async { WalkWatcher.shared.crossed(inside: inside) } }
        await MainActor.run {
          self?.store.set(true, forKey: "walk.on")
          self?.finishEnable("ok")
        }
      }
      return
    }
    let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lng), radius: 120, identifier: regionId)
    region.notifyOnExit = true
    region.notifyOnEntry = true
    lm.startMonitoring(for: region)
    store.set(true, forKey: "walk.on")
    finishEnable("ok")
  }

  private func finishEnable(_ value: String) {
    guard let r = enableResult else { return }
    enableResult = nil
    r(value)
  }

  // MARK: CLLocationManagerDelegate

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let s = manager.authorizationStatus
    if hereResult != nil {
      if s == .authorizedWhenInUse || s == .authorizedAlways { manager.requestLocation() }
      else if s != .notDetermined { finishHere(nil) }
    }
    if enableResult != nil {
      switch s {
      case .authorizedAlways: startMonitoring()
      case .authorizedWhenInUse: break // waiting for the "Always" answer (see enable)
      case .notDetermined: break
      default: finishEnable("denied")
      }
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    finishHere(locations.last)
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    finishHere(nil)
  }

  func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
    guard region.identifier == regionId else { return }
    crossed(inside: false)
  }

  func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
    guard region.identifier == regionId else { return }
    crossed(inside: true)
  }

  /// Leaving home saves the time; coming back checks how long and whether you walked.
  func crossed(inside: Bool) {
    guard inside else {
      if store.double(forKey: "walk.exit") == 0 { store.set(Date().timeIntervalSince1970, forKey: "walk.exit") }
      return
    }
    let left = store.double(forKey: "walk.exit")
    store.removeObject(forKey: "walk.exit")
    guard left > 0 else { return }
    let start = Date(timeIntervalSince1970: left), now = Date()
    let away = now.timeIntervalSince(start) / 60
    let minAway = store.object(forKey: "walk.minAway") as? Int ?? 8
    guard away >= Double(minAway), away <= 240 else { return }
    var task = UIBackgroundTaskIdentifier.invalid
    task = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(task) }
    let done = { UIApplication.shared.endBackgroundTask(task) }
    // no motion chip, or motion not allowed: ask anyway, without a walking time
    guard CMMotionActivityManager.isActivityAvailable(), CMMotionActivityManager.authorizationStatus() == .authorized else {
      notify(minutes: Int(away), start: start, sure: false)
      done()
      return
    }
    motion.queryActivityStarting(from: start, to: now, to: .main) { [weak self] acts, _ in
      defer { done() }
      guard let self = self, let acts = acts else { return }
      var walked: TimeInterval = 0
      for (i, a) in acts.enumerated() where (a.walking || a.running) && a.confidence != .low {
        let end = i + 1 < acts.count ? acts[i + 1].startDate : now
        walked += end.timeIntervalSince(a.startDate)
      }
      let minutes = Int(walked / 60)
      if minutes >= 5 { self.notify(minutes: minutes, start: start, sure: true) }
    }
  }

  private func notify(minutes: Int, start: Date, sure: Bool) {
    let pet = store.string(forKey: "walk.pet") ?? "your dog"
    let id = 900_000 + Int(start.timeIntervalSince1970) % 90_000
    let content = UNMutableNotificationContent()
    content.title = "Back from a walk?"
    content.body = sure
      ? "You walked about \(minutes) min. Did \(pet) come too? Tap to log the walk."
      : "Welcome home. Did \(pet) go for a walk with you? Tap to log it."
    content.sound = .default
    content.categoryIdentifier = "walk"
    content.userInfo = [
      "NotificationId": id, "presentAlert": true, "presentSound": true, "presentBadge": false,
      "presentBanner": true, "presentList": true,
      "payload": "walk|\(minutes)|\(Int(start.timeIntervalSince1970 * 1000))",
    ]
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: String(id), content: content, trigger: nil))
  }
}


/// Home watch on iOS 17 and later (CLMonitor). iOS keeps the condition and wakes the app when it
/// changes, so the monitor is opened again by name each time the app starts. Only one monitor with
/// a name may exist at a time, so it is made once, behind an actor.
@available(iOS 17.0, *)
actor HomeMonitor {
  static let shared = HomeMonitor()
  private var making: Task<CLMonitor, Never>?
  private var listening = false

  private func get() async -> CLMonitor {
    // letters only: iOS rejects monitor names with dots ("Monitor name is not valid")
    if making == nil { making = Task { await CLMonitor("PetleeHome") } }
    return await making!.value
  }

  func set(lat: Double, lng: Double) async {
    let m = await get()
    await m.remove("home")
    let home = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: lat, longitude: lng), radius: 120)
    await m.add(home, identifier: "home", assuming: .satisfied) // you're at home when you turn it on
  }

  func clear() async {
    let m = await get()
    await m.remove("home")
  }

  /// Calls [handle] with true when you reach home and false when you leave.
  func listen(_ handle: @escaping @Sendable (Bool) -> Void) async {
    guard !listening else { return }
    listening = true
    let m = await get()
    Task {
      do {
        for try await e in await m.events where e.identifier == "home" {
          switch e.state {
          case .satisfied: await MainActor.run { handle(true) }
          case .unsatisfied: await MainActor.run { handle(false) }
          default: break
          }
        }
      } catch {}
      await self.stopped()
    }
  }

  private func stopped() { listening = false }
}
