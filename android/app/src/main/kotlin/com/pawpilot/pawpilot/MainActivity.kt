package com.pawpilot.pawpilot

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var walkChannel: MethodChannel? = null
    private var permissionDone: ((Boolean) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The walk check (home geofence + step counter, all on the phone).
        walkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petlee/walk").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "here" -> askPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)) { ok ->
                        if (!ok) result.success(null) else WalkWatch.here(this@MainActivity) { loc ->
                            result.success(loc?.let { mapOf("lat" to it.latitude, "lng" to it.longitude) })
                        }
                    }
                    "enable" -> {
                        val lat = call.argument<Double>("lat")
                        val lng = call.argument<Double>("lng")
                        if (lat == null || lng == null) { result.success("unsupported"); return@setMethodCallHandler }
                        WalkWatch.prefs(this@MainActivity).edit().putFloat("lat", lat.toFloat()).putFloat("lng", lng.toFloat())
                            .putString("pet", call.argument<String>("pet") ?: "your dog")
                            .putInt("minAway", call.argument<Int>("minAway") ?: 8).apply()
                        enableWalk(result)
                    }
                    "disable" -> { WalkWatch.disable(this@MainActivity); result.success(null) }
                    "launchAction" -> {
                        val p = intent?.getStringExtra(WalkWatch.EXTRA)
                        intent?.removeExtra(WalkWatch.EXTRA)
                        result.success(p)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Reads the text of a bill photo or PDF on the phone (ML Kit bundled model, no internet).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petlee/bill_reader").setMethodCallHandler { call, result ->
            val path = call.argument<String>("path")
            if (call.method != "read" || path == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            worker.execute {
                val lines = try {
                    if (path.lowercase().endsWith(".pdf")) readPdf(path) else readImage(path)
                } catch (e: Throwable) {
                    // shows in logcat; the app then says "No text found"
                    android.util.Log.e("PetleeBill", "reading $path failed", e)
                    emptyList()
                }
                Handler(Looper.getMainLooper()).post { result.success(lines) }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val p = intent.getStringExtra(WalkWatch.EXTRA) ?: return
        intent.removeExtra(WalkWatch.EXTRA)
        walkChannel?.invokeMethod("walkAction", p)
    }

    private fun enableWalk(result: MethodChannel.Result) {
        val first = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION)
        if (Build.VERSION.SDK_INT >= 29) first += Manifest.permission.ACTIVITY_RECOGNITION
        askPermissions(first.toTypedArray()) { fine ->
            if (!hasPermission(Manifest.permission.ACCESS_FINE_LOCATION)) { result.success("denied"); return@askPermissions }
            // "Allow all the time" has to be asked on its own (Android 10+)
            val bg = if (Build.VERSION.SDK_INT >= 29) arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION) else emptyArray()
            askPermissions(bg) { ok ->
                result.success(if (ok && WalkWatch.enable(this)) "ok" else "denied")
            }
        }
    }

    private fun hasPermission(p: String) = checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun askPermissions(perms: Array<String>, done: (Boolean) -> Unit) {
        val missing = perms.filter { !hasPermission(it) }
        if (missing.isEmpty()) { done(true); return }
        permissionDone?.invoke(false)
        permissionDone = done
        requestPermissions(missing.toTypedArray(), 7101)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 7101) return
        val d = permissionDone ?: return
        permissionDone = null
        // location is what matters; step counting is a bonus
        val ok = permissions.indices.all { permissions[it] == Manifest.permission.ACTIVITY_RECOGNITION || grantResults.getOrNull(it) == PackageManager.PERMISSION_GRANTED }
        d(ok)
    }

    private fun readImage(path: String): List<Map<String, Any>> {
        val image = InputImage.fromFilePath(this, android.net.Uri.fromFile(File(path)))
        var best = recognize(image, image.width, image.height, 0)
        // A bill photographed sideways or upside down (a saved or forwarded picture has no "this way up"):
        // few prices come out, so read it turned the other ways too and keep the turn with clearly more prices.
        var bestScore = prices(best)
        if (bestScore >= 3) return best
        val opts = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeFile(path, opts)
        var sample = 1
        while (maxOf(opts.outWidth, opts.outHeight) / (sample * 2) >= 2000) sample *= 2
        val bmp = android.graphics.BitmapFactory.decodeFile(path, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }) ?: return best
        for (deg in intArrayOf(0, 90, 180, 270)) {
            val lines = recognize(InputImage.fromBitmap(bmp, deg), bmp.width, bmp.height, 0)
            val score = prices(lines)
            if (score >= bestScore + 2) { best = lines; bestScore = score }
        }
        bmp.recycle()
        return best
    }

    /** How many read lines hold a price (12.50, 1,234.00, 12,50). */
    private fun prices(lines: List<Map<String, Any>>): Int {
        val re = Regex("\\d[.,]\\d{2}(?!\\d)")
        return lines.count { re.containsMatchIn(it["text"] as? String ?: "") }
    }

    private fun readPdf(path: String): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use { pdf ->
                for (i in 0 until minOf(pdf.pageCount, 6)) {
                    pdf.openPage(i).use { page ->
                        val scale = 2000f / maxOf(page.width, page.height)
                        val bmp = Bitmap.createBitmap((page.width * scale).toInt(), (page.height * scale).toInt(), Bitmap.Config.ARGB_8888)
                        bmp.eraseColor(Color.WHITE)
                        page.render(bmp, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                        out += recognize(InputImage.fromBitmap(bmp, 0), bmp.width, bmp.height, i)
                        bmp.recycle()
                    }
                }
            }
        }
        return out
    }

    private fun recognize(image: InputImage, w: Int, h: Int, page: Int): List<Map<String, Any>> {
        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        val text = Tasks.await(recognizer.process(image))
        recognizer.close()
        // InputImage.fromFilePath applies EXIF rotation, so boxes match the upright size.
        val rotated = image.rotationDegrees == 90 || image.rotationDegrees == 270
        val fw = (if (rotated) h else w).toDouble().coerceAtLeast(1.0)
        val fh = (if (rotated) w else h).toDouble().coerceAtLeast(1.0)
        val out = mutableListOf<Map<String, Any>>()
        for (block in text.textBlocks) for (line in block.lines) {
            val b = line.boundingBox ?: continue
            // Tilt of the line (radians, y pointing down) so Dart can straighten a photo taken at an angle.
            val cp = line.cornerPoints
            val a = if (cp != null && cp.size >= 2) Math.atan2((cp[1].y - cp[0].y).toDouble(), (cp[1].x - cp[0].x).toDouble()) else 0.0
            out += mapOf("text" to line.text, "x" to b.left / fw, "y" to b.top / fh, "w" to b.width() / fw, "h" to b.height() / fh, "page" to page, "a" to a, "ar" to fw / fh)
        }
        return out
    }
}


/// The walk check on Android: a proximity alert around home (built-in LocationManager, no Google
/// services) and the step counter. Coming home 8 minutes to 4 hours after leaving, with enough steps,
/// shows "Back from a walk?"; tapping it opens Petlee, which logs the walk.
object WalkWatch {
    const val EXTRA = "petlee_walk"
    private const val RADIUS = 120f

    fun prefs(ctx: Context) = ctx.getSharedPreferences("petlee_walk", Context.MODE_PRIVATE)

    private fun alertIntent(ctx: Context): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(ctx, 7102, Intent(ctx, WalkReceiver::class.java), flags)
    }

    @Suppress("MissingPermission")
    fun enable(ctx: Context): Boolean {
        val p = prefs(ctx)
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        return try {
            lm.removeProximityAlert(alertIntent(ctx))
            lm.addProximityAlert(p.getFloat("lat", 0f).toDouble(), p.getFloat("lng", 0f).toDouble(), RADIUS, -1, alertIntent(ctx))
            p.edit().putBoolean("on", true).apply()
            true
        } catch (e: SecurityException) {
            false
        }
    }

    fun disable(ctx: Context) {
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        try { lm.removeProximityAlert(alertIntent(ctx)) } catch (_: Exception) {}
        prefs(ctx).edit().putBoolean("on", false).remove("exitAt").remove("exitSteps").apply()
    }

    @Suppress("MissingPermission", "DEPRECATION")
    fun here(ctx: Context, done: (Location?) -> Unit) {
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val provider = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER).firstOrNull { lm.isProviderEnabled(it) }
        if (provider == null) { done(null); return }
        val main = Handler(Looper.getMainLooper())
        var answered = false
        val finish = { l: Location? -> if (!answered) { answered = true; done(l ?: lm.getLastKnownLocation(provider)) } }
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                lm.getCurrentLocation(provider, null, ctx.mainExecutor) { finish(it) }
            } else {
                lm.requestSingleUpdate(provider, { finish(it) }, Looper.getMainLooper())
            }
            main.postDelayed({ finish(null) }, 15000)
        } catch (e: SecurityException) {
            finish(null)
        }
    }

    /// Reads the step counter once (steps since the phone started), or -1 when there is none.
    fun readSteps(ctx: Context, done: (Long) -> Unit) {
        val sm = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val sensor = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
        val allowed = Build.VERSION.SDK_INT < 29 || ctx.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED
        if (sensor == null || !allowed) { done(-1); return }
        var answered = false
        val listener = object : SensorEventListener {
            override fun onSensorChanged(e: SensorEvent) {
                if (answered) return
                answered = true
                sm.unregisterListener(this)
                done(e.values[0].toLong())
            }
            override fun onAccuracyChanged(s: Sensor?, a: Int) {}
        }
        sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)
        Handler(Looper.getMainLooper()).postDelayed({ if (!answered) { answered = true; sm.unregisterListener(listener); done(-1) } }, 4000)
    }

    fun notify(ctx: Context, minutes: Int, startMs: Long, sure: Boolean) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel("walk", "Walk check", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Asks if your dog came along when you come home from a walk"
            })
        }
        val pet = prefs(ctx).getString("pet", "your dog")
        val payload = "walk|$minutes|$startMs"
        val open = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA, payload)
        }
        val pi = PendingIntent.getActivity(ctx, 7103, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val text = if (sure) "You walked about $minutes min. Did $pet come too? Tap to log the walk."
            else "Welcome home. Did $pet go for a walk with you? Tap to log it."
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, "walk") else Notification.Builder(ctx)
        val n = b.setSmallIcon(R.drawable.ic_stat_petlee)
            .setColor(0xFFF5C443.toInt())
            .setContentTitle("Back from a walk?")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setContentIntent(pi)
            .addAction(Notification.Action.Builder(null, "Yes, log the walk", pi).build())
            .build()
        try { nm.notify(7104, n) } catch (_: SecurityException) {}
    }
}

/// Gets the proximity alert: leaving home saves the time and step count; coming back checks them.
class WalkReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val p = WalkWatch.prefs(ctx)
        if (!p.getBoolean("on", false)) return
        val entering = intent.getBooleanExtra(LocationManager.KEY_PROXIMITY_ENTERING, false)
        val pending = goAsync()
        WalkWatch.readSteps(ctx) { steps ->
            try {
                val now = System.currentTimeMillis()
                if (!entering) {
                    p.edit().putLong("exitAt", now).putLong("exitSteps", steps).apply()
                } else {
                    val left = p.getLong("exitAt", 0)
                    val before = p.getLong("exitSteps", -1)
                    p.edit().remove("exitAt").remove("exitSteps").apply()
                    val away = ((now - left) / 60000).toInt()
                    if (left > 0 && away in p.getInt("minAway", 8)..240) {
                        if (steps >= 0 && before >= 0 && steps >= before) {
                            val walked = steps - before
                            // about 100 steps a minute at a dog-walking pace
                            if (walked >= 600) WalkWatch.notify(ctx, maxOf(5, (walked / 100).toInt()), left, true)
                        } else {
                            WalkWatch.notify(ctx, away, left, false)
                        }
                    }
                }
            } finally {
                pending.finish()
            }
        }
    }
}

/// Proximity alerts are forgotten when the phone restarts: set the walk check up again,
/// without Petlee having to be opened.
class WalkBootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (WalkWatch.prefs(ctx).getBoolean("on", false)) WalkWatch.enable(ctx)
    }
}
