// One atomic private record per placement. The record itself is the gate:
// replacing it with an empty newer guard revokes all dates and actions before
// Dart can commit configuration. The launcher never receives the whole cache.
package com.qinghui.tasks.flutter

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate
import java.util.TimeZone
import java.util.UUID

internal object DesktopHosts {
    private val components = mapOf(
        "today" to TodayTasksWidgetProvider::class.java,
        "list" to ListWidgetProvider::class.java,
        "fiveDays" to WeekCalendarWidgetProvider::class.java,
        "quickAdd" to QuickAddWidgetProvider::class.java,
        "nextTask" to NextTaskWidgetProvider::class.java,
        "monthAgenda" to MonthWidgetProvider::class.java,
        "dayProgress" to ProgressWidgetProvider::class.java,
        "assistant" to AssistantWidgetProvider::class.java,
    )
    const val OPEN = "com.qinghui.tasks.flutter.DESKTOP"
    private const val PIN = "desktop.pin"
    private const val TICK = "desktop.tick"
    const val CHECK = "desktop.check"
    private fun root(c: Context) = File(c.noBackupFilesDir, "desk3").also { it.mkdirs() }
    private fun file(c: Context, id: Int) = AtomicFile(File(root(c), "h$id.json"))
    private fun shield(c: Context) = AtomicFile(File(root(c),"suspended"))
    private fun frozen(c: Context): String {
        val marker=shield(c)
        return if(!marker.baseFile.exists()) "" else marker.readFully().toString(Charsets.UTF_8)
    }

    // Commit the global deny rule before touching the first individual host.
    // Single-card failures leave it in place across restart and timezone changes.
    private fun transition(c: Context, op: String, token: String): String {
        require(token.isNotBlank())
        val marker=shield(c)
        if(op=="freeze"){
            val f=marker.startWrite()
            try { f.write(token.toByteArray()); marker.finishWrite(f) }
            catch (e:Exception) { marker.failWrite(f); throw e }
            check(frozen(c)==token)
            all(c).forEach { (id,kind) -> draw(c,id,kind) }
        } else {
            check(frozen(c)==token)
            if(op=="reset"){
                for ((id,kind) in all(c)) revoke(c,id,host(c,id,kind),UUID.randomUUID().toString(),true)
                File(root(c),"actions").deleteRecursively()
                File(root(c),"fallback").deleteRecursively()
            }
            marker.delete()
            check(frozen(c).isEmpty())
            all(c).forEach { (id,kind) -> draw(c,id,kind) }
        }
        return JSONObject().put("ok",true).put("token",token).toString()
    }
    private fun read(c: Context, id: Int): JSONObject? = runCatching {
        JSONObject(file(c, id).readFully().toString(Charsets.UTF_8))
    }.getOrNull()
    private fun save(c: Context, id: Int, record: JSONObject) {
        val file = file(c, id)
        val stream = file.startWrite()
        try {
            stream.write(record.toString().toByteArray())
            file.finishWrite(stream)
        } catch (e: Exception) {
            file.failWrite(stream)
            throw e
        }
    }
    fun ids(c: Context, kind: String): IntArray = AppWidgetManager.getInstance(c)
        .getAppWidgetIds(ComponentName(c, components.getValue(kind)))
    private fun all(c: Context) = components.keys.flatMap { kind -> ids(c, kind).map { it to kind } }

    private fun host(c: Context, id: Int, kind: String): JSONObject {
        val old = read(c, id)
        if (old != null && old.optString("kind") == kind) return old
        val migration = !File(root(c),"migrated").exists() &&
            File(c.noBackupFilesDir,"qinghui_widget_snapshots").listFiles()?.any { it.isFile && it.extension=="json" }==true
        val value = JSONObject().put("key", UUID.randomUUID().toString())
            .put("kind", kind).put("guard", "").put("legacy", migration && kind in listOf("today", "fiveDays", "quickAdd"))
        save(c, id, value)
        return value
    }

    @Synchronized fun restore(c: Context, from: Int, to: Int, kind: String) {
        if (from == to) return
        val record = read(c, from)
        if (record != null && record.optString("kind") == kind && read(c, to) == null) save(c, to, record)
        forget(c, from)
    }

    @Synchronized fun forget(c: Context, id: Int) {
        file(c, id).delete()
        alarm(c, id, 0)
    }

    private fun alarm(c: Context, id: Int, at: Long) {
        val intent = Intent(c, DesktopEvents::class.java).setAction(TICK).putExtra("id", id)
        val pi = PendingIntent.getBroadcast(c, id, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val alarms = c.getSystemService(AlarmManager::class.java)
        if (at == 0L) alarms.cancel(pi)
        else alarms.setAndAllowWhileIdle(AlarmManager.RTC, at, pi)
    }

    private fun dimensions(c:Context,id:Int):Pair<Int,Int>{
        val options=AppWidgetManager.getInstance(c).getAppWidgetOptions(id)
        val portrait=c.resources.configuration.orientation!=android.content.res.Configuration.ORIENTATION_LANDSCAPE
        return options.getInt(if(portrait) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH) to
            options.getInt(if(portrait) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
    }
    private fun actualSize(c: Context, id: Int): String {
        val (w,h)=dimensions(c,id)
        return when {
            w == 0 || h == 0 -> ""
            w < 210 -> "2×2"
            h < 195 -> "4×2"
            else -> "4×4"
        }
    }

    private fun inspect(c: Context): JSONObject {
        val live = all(c)
        val inventory = JSONArray()
        for ((id, kind) in live) {
            val record = host(c, id, kind)
            inventory.put(JSONObject().put("key", record.getString("key")).put("kind", kind)
                .put("guard", record.optString("guard")).put("size", actualSize(c,id))
                .put("width", dimensions(c,id).first).put("height", dimensions(c,id).second)
                .put("fontScale",c.resources.configuration.fontScale.toDouble())
                .put("identifyId",record.optString("identifyId")).put("identifyUntil",record.optLong("identifyUntil"))
                .put("request", record.optString("request")).put("legacy", record.optBoolean("legacy")))
        }
        File(root(c),"migrated").createNewFile()
        File(c.noBackupFilesDir, "qinghui_widget_snapshots").deleteRecursively()
        c.getSharedPreferences("qinghui_widget_snapshot", Context.MODE_PRIVATE).edit().clear().apply()
        root(c).listFiles()?.filter { it.name.matches(Regex("h[0-9]+[.]json")) }?.forEach { f ->
            val id = f.nameWithoutExtension.drop(1).toIntOrNull()
            if (id != null && live.none { it.first == id }) forget(c, id)
        }
        return JSONObject().put("os", "android").put("root", root(c).absolutePath)
            .put("complete", true).put("hosts", inventory)
            .put("queued",File(root(c),"actions").listFiles()?.isNotEmpty() == true)
            .put("pin", AppWidgetManager.getInstance(c).isRequestPinAppWidgetSupported)
    }

    private fun pin(c: Context, body: JSONObject): Boolean {
        val kind = body.getString("kind")
        val manager = AppWidgetManager.getInstance(c)
        if (!manager.isRequestPinAppWidgetSupported) return false
        val request = body.getString("request")
        val callback = Intent(c, DesktopEvents::class.java).setAction(PIN)
            .setData(Uri.parse("qinghui-desktop://pin/$request")).putExtra("kind",kind)
        val flags = PendingIntent.FLAG_ONE_SHOT or
            (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        val pi = PendingIntent.getBroadcast(c, request.hashCode(), callback, flags)
        return manager.requestPinAppWidget(ComponentName(c, components.getValue(kind)), null, pi)
    }

    private fun revoke(c: Context, id: Int, host: JSONObject, next: String, privacy: Boolean) {
        failedRows.remove(host.optString("guard"))
        host.remove("frame")
        host.remove("identifyUntil")
        host.remove("identifyId")
        host.remove("request")
        host.put("guard", next).put("private", privacy).put("legacy", false)
        save(c,id,host)
        check(read(c,id)?.optString("guard") == next)
        draw(c,id,host.getString("kind"))
    }

    @Synchronized fun call(c: Context, raw: String): String {
        val data = JSONObject(raw)
        val op = data.getString("op")
        val ok = JSONObject().put("ok",true).toString()
        if(op=="location")return JSONObject().put("root",root(c).absolutePath).toString()
        if(op in setOf("freeze","resume","reset")) return transition(c,op,data.getString("token"))
        val blocked=frozen(c)
        if (op == "inspect" && blocked.isNotEmpty()) return JSONObject().put("frozen",blocked).toString()
        check(blocked.isEmpty())
        if (op == "inspect") return inspect(c).toString()
        if (op == "queue") {
            val actions = JSONArray()
            File(root(c),"actions").listFiles()?.filter { it.name.matches(Regex("[a-f0-9-]{36}")) }?.forEach { f ->
                runCatching { actions.put(JSONObject(f.readText())) }
            }
            return JSONObject().put("actions",actions).toString()
        }
        if (op=="ack") {
            val token=data.getString("token")
            require(token.matches(Regex("[a-f0-9-]{36}")))
            File(File(root(c),"actions"),token).delete()
            return ok
        }
        if (op == "pin") return JSONObject().put("ok",pin(c,data)).toString()
        val (id,kind) = all(c).first { read(c,it.first)?.optString("key") == data.getString("key") }
        val host = host(c,id,kind)
        check(host.getString("guard")==data.getString("guard"))
        when (op) {
            "protect" -> revoke(c,id,host,data.getString("next"),data.optBoolean("private"))
            "identify" -> {
                for ((other,otherKind) in all(c)) {
                    val prior = read(c,other) ?: continue
                    if (prior.has("identifyUntil") && (!data.optBoolean("stop") ||
                        (id==other && data.getString("identifyId")==prior.optString("identifyId")))) {
                        prior.remove("identifyId")
                        prior.remove("identifyUntil")
                        save(c,other,prior)
                        draw(c,other,otherKind)
                    }
                }
                if (!data.optBoolean("stop")) {
                    host.put("identifyId",data.getString("identifyId")).put("identifyUntil", data.getLong("identifyUntil")).put("number",data.getString("number"))
                    save(c,id,host)
                    draw(c,id,kind)
                }
            }
            "publish" -> {
                check(data.getInt("version")==3 && data.getString("kind")==kind)
                check(data.getLong("seq") >= (host.optJSONObject("frame")?.optLong("seq") ?: 0L))
                if (!data.optBoolean("unbound") && host.optBoolean("private")) {
                    check(data.optBoolean("private"))
                    val windows = data.getJSONArray("windows")
                    for (i in 0 until windows.length()) {
                        val w = windows.getJSONObject(i)
                        check(w.keys().asSequence().all { it in setOf("date","from","until","offset","title","total","private","invalid") })
                    }
                }
                host.put("legacy",false).put("frame",data).put("number",data.optString("number"))
                save(c,id,host)
                draw(c,id,kind)
            }
            else -> error("unknown_desktop_action")
        }
        return ok
    }

    fun window(host: JSONObject, now: Long): JSONObject? {
        val frame = host.optJSONObject("frame") ?: return null
        if (host.optString("guard") != frame.optString("guard")) return null
        val windows = frame.optJSONArray("windows") ?: return null
        if (host.getString("kind") in listOf("assistant","quickAdd")) return windows.optJSONObject(0)
        val zone = TimeZone.getDefault().getOffset(now)/60000
        val date = LocalDate.now().toString()
        for (i in 0 until windows.length()) {
            val w = windows.getJSONObject(i)
            if (now>=w.optLong("from") && now<w.optLong("until") && date==w.optString("date") && zone==w.optInt("offset")) return w
        }
        return null
    }

    @Synchronized fun draw(c: Context,id: Int,kind: String) {
        if (id !in ids(c,kind)) return
        val host = host(c,id,kind)
        val now = System.currentTimeMillis()
        if (frozen(c).isNotEmpty()){
            val safe=android.widget.RemoteViews(c.packageName,R.layout.desk_loading)
            AppWidgetManager.getInstance(c).updateAppWidget(id,safe)
            return
        }
        val w = window(host,now)
        val identify = host.optLong("identifyUntil").takeIf { it>now }
        val view = DesktopRenderer(c,id,host).render(w,identify!=null)
        AppWidgetManager.getInstance(c).updateAppWidget(id,view)
        val next = if (kind=="quickAdd"||kind=="assistant") 0L else w?.optLong("until") ?: 0L
        alarm(c,id,identify ?: next)
    }

    fun rowKey(row:JSONObject)=row.optString("taskId")+":"+row.optString("occurrenceDate")

    // Storage exhaustion still needs an accessible, user-confirmed foreground path.
    private val failedRows = mutableMapOf<String, MutableSet<String>>()
    fun pending(c:Context,host:JSONObject):Set<String> {
        val fallback=failedRows[host.optString("guard")].orEmpty()
        val queued=File(root(c),"actions").listFiles() ?: return fallback
        return queued.mapNotNull { file ->
            val action=runCatching { JSONObject(file.readText()) }.getOrNull()
            if (action!=null && action.optString("guard")==host.optString("guard"))rowKey(action) else null
        }.toSet()+fallback
    }

    @Synchronized fun event(c: Context,intent: Intent): Boolean {
        if(frozen(c).isNotEmpty())return false
        if (intent.action == PIN) {
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID,-1)
            val kind = intent.getStringExtra("kind") ?: return false
            if (id !in ids(c,kind)) return false
            val host = host(c,id,kind)
            if (host.optString("guard").isEmpty()) {
                host.put("request",intent.data?.lastPathSegment)
                save(c,id,host)
            }
            draw(c,id,kind)
            return true
        }
        val id = intent.getIntExtra("id",-1)
        val record = read(c,id) ?: return false
        if (intent.action==CHECK) {
            val payload = capture(c,intent) ?: return false
            if (rowKey(payload) in pending(c,record)) return true
            payload.put("issuedAt",System.currentTimeMillis())
            val directory = File(root(c),"actions").also { it.mkdirs() }
            val token = UUID.randomUUID().toString()
            payload.put("launchId",token)
            val queue = AtomicFile(File(directory,token))
            try {
                val f=queue.startWrite()
                try { f.write(payload.toString().toByteArray()); queue.finishWrite(f) }
                catch (e:Exception) { queue.failWrite(f); throw e }
            } catch (_:Exception) {
                failedRows.getOrPut(record.getString("guard")){mutableSetOf()}.add(rowKey(payload))
                draw(c,id,record.getString("kind"))
                return false
            }
        }
        draw(c,id,record.getString("kind"))
        return true
    }

    // The launcher supplies only a number. Derive kind and credentials from
    // live system membership and local state, then recheck at MainActivity.
    @Synchronized fun configurationIntent(c: Context, id: Int): Intent? {
        if (id <= 0 || frozen(c).isNotEmpty()) return null
        val provider = AppWidgetManager.getInstance(c).getAppWidgetInfo(id)?.provider ?: return null
        val kind = components.entries.singleOrNull {
            ComponentName(c, it.value) == provider
        }?.key ?: return null
        if (id !in ids(c, kind)) return null
        val record = host(c, id, kind)
        // On launchers requiring initial configuration, onUpdate may never
        // arrive. Draw only the safe placeholder until the editor is saved.
        if (!record.has("frame")) draw(c, id, kind)
        val payload = JSONObject().put("target", "edit")
            .put("key", record.getString("key")).put("guard", record.getString("guard"))
        return Intent(c, MainActivity::class.java).apply {
            action = OPEN
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("id", id)
            putExtra("desk", payload.toString())
        }
    }

    @Synchronized fun capture(c: Context,intent: Intent): JSONObject? {
        val id = intent.getIntExtra("id",-1)
        if(frozen(c).isNotEmpty())return null
        val record = read(c,id) ?: return null
        val action = JSONObject(intent.getStringExtra("desk") ?: return null)
        if (action.optString("key")!=record.getString("key") || action.optString("guard")!=record.getString("guard"))return null
        if (id !in ids(c,record.getString("kind")))return null
        if (action.optString("target")!="edit") {
            if (record.optLong("identifyUntil")>System.currentTimeMillis())return null
            val now=System.currentTimeMillis()
            if (window(record,now)==null)return null
            if (record.getString("kind") !in listOf("quickAdd","assistant") &&
                (action.optLong("until") <= now || action.optInt("offset") != TimeZone.getDefault().getOffset(now)/60000))return null
            if (intent.action!=CHECK && action.optString("target")=="check")return null
        }
        if(action.optString("target")=="retry") failedRows[record.getString("guard")]?.remove(rowKey(action))
        if(action.optString("target")=="edit" && action.has("identifyId") &&
            action.getString("identifyId")==record.optString("identifyId")){
            record.remove("identifyId")
            record.remove("identifyUntil")
            save(c,id,record)
            draw(c,id,record.getString("kind"))
        }
        return action.put("action","desktop").put("kind",record.getString("kind"))
    }
}

class DesktopEvents : BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        if (runCatching { DesktopHosts.event(context,intent) }.getOrDefault(false)) {
            DesktopBackground.request(context,this)
        }
    }
}
