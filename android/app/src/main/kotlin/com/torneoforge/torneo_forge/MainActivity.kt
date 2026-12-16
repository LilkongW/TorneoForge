package com.torneoforge.torneo_forge

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.torneoforge.torneo_forge/file_intent"
        private const val EVENT_CHANNEL = "com.torneoforge.torneo_forge/file_intent_stream"
        private const val JOIN_EVENT_CHANNEL = "com.torneoforge.torneo_forge/join_code_stream"
        private const val MAX_FILE_BYTES = 5 * 1024 * 1024 // 5 MB safety cap
    }

    private var pendingInitialContent: String? = null
    private var pendingInitialJoinCode: String? = null
    private var eventSink: EventChannel.EventSink? = null
    private var joinEventSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent, emitLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent, emitLive = true)
    }

    private fun handleIncomingIntent(intent: Intent?, emitLive: Boolean) {
        extractJoinCode(intent)?.let { code ->
            val sink = if (emitLive) joinEventSink else null
            if (sink != null) {
                sink.success(code)
            } else {
                pendingInitialJoinCode = code
            }
            return
        }

        extractIntentFileContent(intent)?.let { content ->
            val sink = if (emitLive) eventSink else null
            if (sink != null) {
                sink.success(content)
            } else {
                pendingInitialContent = content
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialFileContent" -> {
                        val content = pendingInitialContent
                        pendingInitialContent = null
                        result.success(content)
                    }
                    "getInitialJoinCode" -> {
                        val code = pendingInitialJoinCode
                        pendingInitialJoinCode = null
                        result.success(code)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, JOIN_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    joinEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    joinEventSink = null
                }
            })
    }

    private fun extractJoinCode(intent: Intent?): String? {
        if (intent == null || intent.action != Intent.ACTION_VIEW) return null
        val uri: Uri = intent.data ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "torneoforge") return null

        val queryCode = uri.getQueryParameter("code")?.trim()?.uppercase()
        if (!queryCode.isNullOrEmpty()) return queryCode

        val segment = uri.pathSegments.lastOrNull()?.trim()?.uppercase()
        return if (!segment.isNullOrEmpty()) segment else null
    }

    private fun extractIntentFileContent(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_VIEW) return null
        val uri: Uri = intent.data ?: return null

        return try {
            contentResolver.openInputStream(uri)?.use { input ->
                val buffer = ByteArrayOutputStream()
                val chunk = ByteArray(8192)
                var total = 0
                while (true) {
                    val read = input.read(chunk)
                    if (read <= 0) break
                    total += read
                    if (total > MAX_FILE_BYTES) return null
                    buffer.write(chunk, 0, read)
                }
                buffer.toString(Charsets.UTF_8.name())
            }
        } catch (_: Exception) {
            null
        }
    }
}
