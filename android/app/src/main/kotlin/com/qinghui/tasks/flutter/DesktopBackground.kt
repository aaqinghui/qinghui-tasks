// Cold refreshes use the same Dart projection and receipt transactions as the UI.
// A live UI engine takes priority. One background engine coalesces broadcasts;
// the durable action queue remains available if Android interrupts the receiver.
package com.qinghui.tasks.flutter

import android.content.BroadcastReceiver
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

internal object DesktopBackground {
    private var active: MethodChannel? = null
    private var engine: FlutterEngine? = null
    private val main = Handler(Looper.getMainLooper())
    private val waiting = mutableListOf<BroadcastReceiver.PendingResult>()
    private var again = false
    fun attach(channel: MethodChannel) {
        active = channel
        // Stop admitting cold callbacks before handing work to the UI.
        if(engine!=null) finish()
    }
    fun detach(channel: MethodChannel?) { if (channel===active) active=null }
    fun request(context: Context, receiver: BroadcastReceiver) {
        active?.let { it.invokeMethod("desktopRefresh", null); return }
        receiver.goAsync()?.let { waiting.add(it) }
        if (engine!=null) { again=true; return }
        val app = context.applicationContext
        runCatching {
            val background = FlutterEngine(app)
            engine = background
            val channel = MethodChannel(background.dartExecutor.binaryMessenger,"qinghui/native_surfaces")
            channel.setMethodCallHandler { call, result ->
                when(call.method) {
                    "syncReminders" -> runCatching {
                        ReminderNative.sync(app,call.argument<String>("plan")?:"[]",call.argument<String>("taskStates")?:"[]")
                    }.onSuccess { result.success(it) }.onFailure { result.error("reminder_failed",null,null) }
                    "desktopWidgets" -> runCatching {
                        DesktopHosts.call(app,call.argument<String>("payload") ?: "{}")
                    }.onSuccess { result.success(it) }.onFailure { result.error("desktop_failed",null,null) }
                    "desktopDone" -> {
                        val redo = again && active == null
                        again=false
                        result.success(redo)
                        if (!redo) main.post { if (background===engine) finish() }
                    }
                    "systemTimezone" -> result.success(java.util.TimeZone.getDefault().id)
                    else -> result.notImplemented()
                }
            }
            val loader = FlutterInjector.instance().flutterLoader()
            background.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(),"desktopBackground"),
            )
            main.postDelayed({ if (engine===background) finish() },8500)
        }.onFailure { finish() }
    }
    private fun finish() {
        engine?.destroy()
        engine=null
        waiting.forEach { it.finish() }
        waiting.clear()
        active?.invokeMethod("desktopRefresh",null)
    }
}
