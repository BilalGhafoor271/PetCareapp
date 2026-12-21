import CoreImage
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
    let first = cgOrientation(image.imageOrientation)
    var best = recognize(cg, orientation: first, page: 0)
    // A bill photographed sideways or upside down (a saved or forwarded picture has no "this way up"):
    // few prices come out, so read it turned the other ways too and keep the turn with clearly more prices.
    var bestScore = prices(best)
    if bestScore >= 3 { return best }
    for o: CGImagePropertyOrientation in [.up, .right, .down, .left] where o != first {
      let lines = recognize(cg, orientation: o, page: 0)
      let score = prices(lines)
      if score >= bestScore + 2 { best = lines; bestScore = score }
    }
    return best
  }

  /// How many read lines hold a price (12.50, 1,234.00, 12,50).
  static func prices(_ lines: [[String: Any]]) -> Int {
    let re = try! NSRegularExpression(pattern: "\\d[.,]\\d{2}(?!\\d)")
    return lines.filter { l in
      guard let t = l["text"] as? String else { return false }
      return re.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
    }.count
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
