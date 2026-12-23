package com.nulloongzi.nulloongzido

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.location.Location
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.util.Calendar

/**
 * 새 동네 알림 — 팀이 있는 동네에 머물면 "이 근처에 배구팀이 있어요"를 띄운다.
 *
 * 백그라운드 위치(ACCESS_BACKGROUND_LOCATION)는 이 파일에서만 쓴다. 위치는 구역 계산에만 쓰고
 * 저장하거나 서버로 보내지 않는다. 화면·문구·안내는 lib/screens/near_alert_sheet.dart.
 */
object NearAlert {
    private const val CHANNEL = "near_alert"
    private const val NOTICE_ID = 4101
    private const val DAY_MS = 24 * 60 * 60 * 1000L

    // 안드로이드는 앱 하나에 구역 100개까지. 한 칸은 '고른 범위를 벗어났는지' 보는 구역(RANGE_ID)이 쓴다.
    private const val MAX_PLACES = 99
    private const val RANGE_ID = "_range"

    const val ACTION_OFF = "com.nulloongzi.nulloongzido.NEAR_ALERT_OFF"

    /** key = "club:id" / "spot:id" — 구역 이름이자 '이미 알림' 목록의 이름. */
    private class Place(val key: String, val name: String, val lat: Double, val lng: Double) {
        fun metersFrom(lat: Double, lng: Double): Float {
            val out = FloatArray(1)
            Location.distanceBetween(lat, lng, this.lat, this.lng, out)
            return out[0]
        }

        fun link(): Uri = Uri.parse(
            "https://do.nulloongzi.com/?${key.substringBefore(':')}=${Uri.encode(key.substringAfter(':'))}",
        )
    }

    /** Flutter 가 넘긴 설정(장소 목록·반경·머무는 시간·문구). 앱이 꺼져 있어도 읽게 기기에 둔다. */
    private class Config(json: JSONObject) {
        val radius = json.getDouble("radius").toFloat()
        val dwellMs = json.getInt("dwellMs")
        val texts: JSONObject = json.getJSONObject("texts")
        val places: List<Place> = json.getJSONArray("places").let { a ->
            List(a.length()) {
                val p = a.getJSONObject(it)
                Place(p.getString("key"), p.getString("name"), p.getDouble("lat"), p.getDouble("lng"))
            }
        }
    }

    private fun prefs(c: Context): SharedPreferences =
        c.getSharedPreferences("near_alert", Context.MODE_PRIVATE)

    private fun config(c: Context): Config? = prefs(c).getString("config", null)?.let { Config(JSONObject(it)) }

    private fun seen(c: Context): Set<String> = prefs(c).getStringSet("seen", null) ?: emptySet()

    private fun addSeen(c: Context, keys: Collection<String>) =
        prefs(c).edit().putStringSet("seen", seen(c) + keys).apply()

    // ── Flutter 와 잇기 ──

    fun attach(context: Context, messenger: BinaryMessenger) {
        val c = context.applicationContext
        MethodChannel(messenger, "nulloongzido/near_alert").setMethodCallHandler { call, result ->
            when (call.method) {
                "state" -> result.success(
                    mapOf("on" to (config(c) != null), "location" to hasLocation(c), "notify" to canNotify(c)),
                )
                "enable" -> enable(c, call, result)
                "sync" -> {
                    if (config(c) != null) sync(c, call.arguments as String)
                    result.success(null)
                }
                "disable" -> {
                    disable(c)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // 켤 때 이미 있는 동네의 팀은 지도에서 바로 보이므로 알린 것으로 친다.
    @SuppressLint("MissingPermission")
    private fun enable(c: Context, call: MethodCall, result: MethodChannel.Result) {
        if (!hasLocation(c)) {
            result.success(false)
            return
        }
        val json = call.arguments as String
        val config = Config(JSONObject(json))
        makeChannel(c, config)
        locate(c) { here ->
            if (here != null) {
                addSeen(c, config.places.filter { it.metersFrom(here.latitude, here.longitude) <= config.radius }.map { it.key })
            }
            prefs(c).edit().putString("config", json).apply()
            register(c, here) { ok ->
                if (!ok) disable(c)
                result.success(ok)
            }
        }
    }

    // 앱을 열 때마다 새 목록을 받는다. 구역을 다시 걸면 머문 시간이 0 부터라, 바뀐 게 있을 때만 건다.
    private fun sync(c: Context, json: String) {
        val p = prefs(c)
        val same = p.getString("config", null) == json
        p.edit().putString("config", json).apply()
        makeChannel(c, Config(JSONObject(json)))
        // 휴대폰 설정에서 알림을 껐으면 위치도 보지 않는다. 다시 켜고 앱을 열면 새로 건다.
        if (!canNotify(c)) {
            p.edit().putBoolean("stale", true).apply()
            LocationServices.getGeofencingClient(c).removeGeofences(geofenceIntent(c))
            return
        }
        val old = System.currentTimeMillis() - p.getLong("registeredAt", 0) > 7 * DAY_MS
        if (!same || old || p.getBoolean("stale", true)) register(c, null) {}
    }

    fun disable(c: Context) {
        prefs(c).edit().remove("config").remove("registeredAt").putBoolean("stale", true).apply()
        LocationServices.getGeofencingClient(c).removeGeofences(geofenceIntent(c))
        NotificationManagerCompat.from(c).cancel(NOTICE_ID)
    }

    // ── 구역 걸기 ──

    /** [at]: 지금 위치를 이미 알면 넘긴다. 장소가 [MAX_PLACES] 를 넘을 때만 쓴다. */
    @SuppressLint("MissingPermission")
    fun register(c: Context, at: Location?, done: (Boolean) -> Unit) {
        val config = config(c)
        if (config == null || !hasLocation(c)) {
            prefs(c).edit().putBoolean("stale", true).apply()
            done(false)
            return
        }
        val left = seen(c).let { s -> config.places.filter { it.key !in s } }
        if (left.size <= MAX_PLACES) {
            addFences(c, config, left, null, done)
            return
        }
        // 너무 많으면 가까운 곳부터 걸고, 그 범위를 벗어나면 그 자리에서 다시 고른다.
        val pick = { here: Location? ->
            if (here == null) {
                prefs(c).edit().putBoolean("stale", true).apply()
                done(false)
            } else {
                val near = left.sortedBy { it.metersFrom(here.latitude, here.longitude) }.take(MAX_PLACES)
                val reach = near.last().metersFrom(here.latitude, here.longitude)
                addFences(c, config, near, fence(RANGE_ID, here.latitude, here.longitude, maxOf(reach, config.radius))
                    .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_EXIT).build(), done)
            }
        }
        if (at != null) pick(at) else locate(c, pick)
    }

    @SuppressLint("MissingPermission")
    private fun addFences(c: Context, config: Config, places: List<Place>, range: Geofence?, done: (Boolean) -> Unit) {
        val finish = { ok: Boolean ->
            prefs(c).edit().putBoolean("stale", !ok).putLong("registeredAt", System.currentTimeMillis()).apply()
            done(ok)
        }
        val fences = places.map {
            fence(it.key, it.lat, it.lng, config.radius)
                .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_DWELL)
                .setLoiteringDelay(config.dwellMs)
                .build()
        } + listOfNotNull(range)
        val client = LocationServices.getGeofencingClient(c)
        client.removeGeofences(geofenceIntent(c)).addOnCompleteListener {
            if (fences.isEmpty()) {
                finish(true)
                return@addOnCompleteListener
            }
            val request = GeofencingRequest.Builder()
                .setInitialTrigger(GeofencingRequest.INITIAL_TRIGGER_DWELL)
                .addGeofences(fences)
                .build()
            client.addGeofences(request, geofenceIntent(c)).addOnCompleteListener { finish(it.isSuccessful) }
        }
    }

    private fun fence(id: String, lat: Double, lng: Double, radius: Float) = Geofence.Builder()
        .setRequestId(id)
        .setCircularRegion(lat, lng, radius)
        .setExpirationDuration(Geofence.NEVER_EXPIRE)

    // 구역 결과는 Play 서비스가 채워 보내므로 MUTABLE 이어야 한다(받는 곳은 이 앱 안으로 고정).
    private fun geofenceIntent(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c, 0, Intent(c, NearAlertReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0),
    )

    @SuppressLint("MissingPermission")
    private fun locate(c: Context, done: (Location?) -> Unit) {
        LocationServices.getFusedLocationProviderClient(c)
            .getCurrentLocation(Priority.PRIORITY_BALANCED_POWER_ACCURACY, null)
            .addOnCompleteListener { done(if (it.isSuccessful) it.result else null) }
    }

    // ── 구역에서 온 소식 ──

    /** 끝나면 [done]. 수신기가 그때까지 살아 있는다. */
    fun onGeofence(c: Context, event: GeofencingEvent, done: () -> Unit) {
        val config = config(c)
        if (config == null || event.hasError()) {
            // 위치가 꺼지면 구역이 사라진다. 다음에 앱을 열거나 폰을 켤 때 다시 건다.
            prefs(c).edit().putBoolean("stale", true).apply()
            done()
            return
        }
        if (event.geofenceTransition == Geofence.GEOFENCE_TRANSITION_EXIT) {
            register(c, event.triggeringLocation) { done() }
            return
        }
        if (event.geofenceTransition == Geofence.GEOFENCE_TRANSITION_DWELL) {
            arrive(c, config, event.triggeringGeofences.orEmpty().map { it.requestId }.toSet(), event.triggeringLocation)
        }
        done()
    }

    private fun arrive(c: Context, config: Config, hit: Set<String>, at: Location?) {
        val p = prefs(c)
        val now = System.currentTimeMillis()
        // 하루 한 번까지. 넘긴 구역은 다시 걸릴 때(앱을 열거나 폰을 켤 때) 알릴 기회가 또 있다.
        if (now - p.getLong("noticeAt", 0) < DAY_MS || !canNotify(c)) {
            p.edit().putBoolean("stale", true).apply()
            return
        }
        // 겹친 구역은 소식이 따로 온다. 첫 소식 때 근처 팀을 한꺼번에 알리고 모두 알린 것으로 친다.
        val done = seen(c)
        val near = config.places
            .filter { it.key !in done }
            .map { it to (at?.let { l -> it.metersFrom(l.latitude, l.longitude) } ?: 0f) }
            .filter { (place, meters) -> place.key in hit || (at != null && meters <= config.radius) }
            .sortedBy { it.second }
            .map { it.first }
        if (near.isEmpty()) return
        show(c, config, near)
        addSeen(c, near.map { it.key })
        p.edit().putLong("noticeAt", now).apply()
        LocationServices.getGeofencingClient(c).removeGeofences(near.map { it.key })
    }

    // ── 알림 ──

    @SuppressLint("MissingPermission")
    private fun show(c: Context, config: Config, near: List<Place>) {
        val texts = config.texts
        val first = near.first()
        val body = if (near.size == 1) {
            texts.getString("one").replace("{name}", first.name)
        } else {
            texts.getString("many").replace("{name}", first.name).replace("{n}", "${near.size - 1}")
        }
        // 한 곳이면 그 팀, 여러 곳이면 가장 가까운 동호회 둘레의 지도(내 위치가 아니라 팀의 좌표).
        // 픽업만 여러 곳이면 동호회 지도에는 핀이 없으니 가장 가까운 픽업을 연다.
        val club = near.firstOrNull { it.key.startsWith("club:") }
        val link = if (near.size == 1 || club == null) first.link() else {
            Uri.parse("https://do.nulloongzi.com/?near=${club.lat},${club.lng}")
        }
        val immutable = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(
            c, NOTICE_ID, Intent(Intent.ACTION_VIEW, link, c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), immutable,
        )
        val off = PendingIntent.getBroadcast(
            c, NOTICE_ID, Intent(c, NearAlertReceiver::class.java).setAction(ACTION_OFF), immutable,
        )
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        val notice = NotificationCompat.Builder(c, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ContextCompat.getColor(c, R.color.notification))
            .setContentTitle(texts.getString("title"))
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .setSilent(hour >= 22 || hour < 8) // 밤에는 소리 없이
            .addAction(0, texts.getString("off"), off)
            .build()
        NotificationManagerCompat.from(c).notify(NOTICE_ID, notice)
    }

    // 휴대폰 설정의 알림 목록에 '새 동네 알림'이 따로 보이게 켤 때 미리 만든다.
    private fun makeChannel(c: Context, config: Config) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        c.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, config.texts.getString("channel"), NotificationManager.IMPORTANCE_DEFAULT),
        )
    }

    // 앱 알림 전체나 '새 동네 알림'만 꺼도 막힌 것이다.
    private fun canNotify(c: Context): Boolean {
        val m = NotificationManagerCompat.from(c)
        return m.areNotificationsEnabled() &&
            m.getNotificationChannelCompat(CHANNEL)?.importance != NotificationManagerCompat.IMPORTANCE_NONE
    }

    // 구역 감지는 '정확한 위치'와 '항상 허용'이 둘 다 있어야 된다.
    private fun hasLocation(c: Context): Boolean {
        val need = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) need += Manifest.permission.ACCESS_BACKGROUND_LOCATION
        return need.all { ContextCompat.checkSelfPermission(c, it) == PackageManager.PERMISSION_GRANTED }
    }
}

/** 구역 소식 · 알림의 '알림 끄기' · 폰을 다시 켠 뒤(구역이 지워진다) 다시 걸기. */
class NearAlertReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val c = context.applicationContext
        when (intent.action) {
            NearAlert.ACTION_OFF -> NearAlert.disable(c)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                val pending = goAsync()
                NearAlert.register(c, null) { pending.finish() }
            }
            else -> {
                val event = GeofencingEvent.fromIntent(intent) ?: return
                val pending = goAsync()
                NearAlert.onGeofence(c, event) { pending.finish() }
            }
        }
    }
}
