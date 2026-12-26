package com.pixelka.ai

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.AlarmClock
import android.provider.CalendarContract
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.GeneratedPluginRegistrant
import java.io.File
import java.net.Inet4Address
import java.net.NetworkInterface
import java.text.SimpleDateFormat
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.util.Locale

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "pixelka/device_actions"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        GeneratedPluginRegistrant.registerWith(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                try {
                    val response = when (call.method) {
                        "get_timezone" -> mapOf("ok" to true, "timezone" to java.util.TimeZone.getDefault().id)
                        "get_device_status" -> handleGetDeviceStatus()
                        "set_alarm" -> handleSetAlarm(args)
                        "set_timer" -> handleSetTimer(args)
                        "create_calendar_event" -> handleCreateCalendarEvent(args)
                        "create_reminder" -> handleCreateReminder(args)
                        "open_maps" -> handleOpenMaps(args)
                        "draft_email" -> handleDraftEmail(args)
                        "draft_sms" -> handleDraftSms(args)
                        "open_url" -> handleOpenUrl(args)
                        "toggle_flashlight" -> handleToggleFlashlight(args)
                        "save_local_file" -> handleSaveLocalFile(args)
                        else -> mapOf("ok" to false, "message" to "Неизвестное действие: ${call.method}")
                    }
                    result.success(response)
                } catch (e: ActivityNotFoundException) {
                    result.success(
                        mapOf("ok" to false, "message" to "На устройстве не найдено подходящее приложение")
                    )
                } catch (e: Exception) {
                    result.success(
                        mapOf("ok" to false, "message" to (e.message ?: "Ошибка выполнения действия"))
                    )
                }
            }
    }

    private fun handleGetDeviceStatus(): Map<String, Any> {
        val lines = mutableListOf<String>()
        lines.add("Устройство: ${Build.MANUFACTURER} ${Build.MODEL} (Android ${Build.VERSION.RELEASE})")

        // Батарея и статус зарядки
        val bm = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val level = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val batteryIntent = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val status = batteryIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
            status == BatteryManager.BATTERY_STATUS_FULL
        if (level >= 0) {
            lines.add("Батарея: $level%${if (isCharging) " (заряжается)" else ""}")
        }

        // Внутренняя память
        val stat = StatFs(Environment.getDataDirectory().path)
        val totalGb = (stat.blockCountLong * stat.blockSizeLong).toDouble() / (1024.0 * 1024.0 * 1024.0)
        val freeGb = (stat.availableBlocksLong * stat.blockSizeLong).toDouble() / (1024.0 * 1024.0 * 1024.0)
        lines.add(String.format(Locale.US, "Хранилище: свободно %.1f ГБ из %.1f ГБ", freeGb, totalGb))

        // Локальные IPv4 адреса
        val ips = mutableListOf<String>()
        val interfaces = NetworkInterface.getNetworkInterfaces()
        if (interfaces != null) {
            for (iface in interfaces) {
                if (!iface.isUp || iface.isLoopback) continue
                for (addr in iface.inetAddresses) {
                    if (!addr.isLoopbackAddress && addr is Inet4Address) {
                        ips.add("${iface.name}: ${addr.hostAddress}")
                    }
                }
            }
        }
        lines.add("Сеть: ${if (ips.isEmpty()) "нет активных IPv4" else ips.joinToString(", ")}")

        return mapOf(
            "ok" to true,
            "message" to "Статус устройства получен",
            "output" to lines.joinToString("\n")
        )
    }

    private fun handleSetAlarm(args: Map<*, *>): Map<String, Any> {
        val hour = (args["hour"] as? Number)?.toInt()?.coerceIn(0, 23) ?: 8
        val minute = (args["minute"] as? Number)?.toInt()?.coerceIn(0, 59) ?: 0
        val label = (args["label"] as? String)?.trim().orEmpty()

        val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
            putExtra(AlarmClock.EXTRA_HOUR, hour)
            putExtra(AlarmClock.EXTRA_MINUTES, minute)
            if (label.isNotEmpty()) putExtra(AlarmClock.EXTRA_MESSAGE, label)
            putExtra(AlarmClock.EXTRA_SKIP_UI, false)
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Открыт будильник на %02d:%02d".format(hour, minute))
    }

    private fun handleSetTimer(args: Map<*, *>): Map<String, Any> {
        val seconds = (args["seconds"] as? Number)?.toInt()?.coerceAtLeast(1) ?: 60
        val label = (args["label"] as? String)?.trim().orEmpty()

        val intent = Intent(AlarmClock.ACTION_SET_TIMER).apply {
            putExtra(AlarmClock.EXTRA_LENGTH, seconds)
            if (label.isNotEmpty()) putExtra(AlarmClock.EXTRA_MESSAGE, label)
            putExtra(AlarmClock.EXTRA_SKIP_UI, false)
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Таймер запущен")
    }

    private fun handleCreateCalendarEvent(args: Map<*, *>): Map<String, Any> {
        val title = (args["title"] as? String)?.trim().orEmpty().ifEmpty { "Событие" }
        val startIso = (args["start_iso"] as? String)?.trim().orEmpty()
        val endIso = (args["end_iso"] as? String)?.trim().orEmpty()
        val description = (args["description"] as? String)?.trim().orEmpty()
        val location = (args["location"] as? String)?.trim().orEmpty()

        val startMillis = parseIsoToMillis(startIso)
        val endMillis = parseIsoToMillis(endIso) ?: startMillis?.plus(3_600_000L)

        val intent = Intent(Intent.ACTION_INSERT).apply {
            data = CalendarContract.Events.CONTENT_URI
            putExtra(CalendarContract.Events.TITLE, title)
            if (description.isNotEmpty()) putExtra(CalendarContract.Events.DESCRIPTION, description)
            if (location.isNotEmpty()) putExtra(CalendarContract.Events.EVENT_LOCATION, location)
            if (startMillis != null) putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMillis)
            if (endMillis != null) putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMillis)
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Открыта форма календаря")
    }

    private fun handleCreateReminder(args: Map<*, *>): Map<String, Any> {
        val text = (args["text"] as? String)?.trim().orEmpty().ifEmpty { "Напоминание" }
        val whenIso = (args["when_iso"] as? String)?.trim().orEmpty()
        val recurrence = (args["recurrence"] as? String)?.trim().orEmpty()

        val startMillis = parseIsoToMillis(whenIso)
        val intent = Intent(Intent.ACTION_INSERT).apply {
            data = CalendarContract.Events.CONTENT_URI
            putExtra(CalendarContract.Events.TITLE, text)
            if (recurrence.isNotEmpty()) {
                putExtra(CalendarContract.Events.DESCRIPTION, "Повтор: $recurrence")
            }
            if (startMillis != null) {
                putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMillis)
                putExtra(CalendarContract.EXTRA_EVENT_END_TIME, startMillis + 1_800_000L)
            }
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Открыто сохранение напоминания в календаре")
    }

    private fun handleOpenMaps(args: Map<*, *>): Map<String, Any> {
        val query = (args["query"] as? String)?.trim().orEmpty()
        if (query.isEmpty()) return mapOf("ok" to false, "message" to "Не указан адрес")

        val geoUri = Uri.parse("geo:0,0?q=${Uri.encode(query)}")
        try {
            startActivity(Intent(Intent.ACTION_VIEW, geoUri))
        } catch (_: ActivityNotFoundException) {
            val webUri = Uri.parse("https://yandex.ru/maps/?text=${Uri.encode(query)}")
            startActivity(Intent(Intent.ACTION_VIEW, webUri))
        }
        return mapOf("ok" to true, "message" to "Карты открыты")
    }

    private fun handleDraftEmail(args: Map<*, *>): Map<String, Any> {
        val to = (args["to"] as? String)?.trim().orEmpty()
        val subject = (args["subject"] as? String).orEmpty()
        val body = (args["body"] as? String).orEmpty()

        val intent = Intent(Intent.ACTION_SENDTO).apply {
            data = Uri.parse("mailto:")
            if (to.isNotEmpty()) putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
            if (subject.isNotEmpty()) putExtra(Intent.EXTRA_SUBJECT, subject)
            if (body.isNotEmpty()) putExtra(Intent.EXTRA_TEXT, body)
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Черновик письма открыт")
    }

    private fun handleDraftSms(args: Map<*, *>): Map<String, Any> {
        val phone = (args["phone"] as? String)?.trim().orEmpty()
        val body = (args["body"] as? String).orEmpty()

        val intent = Intent(Intent.ACTION_SENDTO).apply {
            data = Uri.parse("smsto:${Uri.encode(phone)}")
            if (body.isNotEmpty()) putExtra("sms_body", body)
        }
        startActivity(intent)
        return mapOf("ok" to true, "message" to "Черновик SMS открыт")
    }

    private fun handleOpenUrl(args: Map<*, *>): Map<String, Any> {
        val url = (args["url"] as? String)?.trim().orEmpty()
        if (url.isEmpty()) return mapOf("ok" to false, "message" to "Пустая ссылка")
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        return mapOf("ok" to true, "message" to "Ссылка открыта")
    }

    private fun handleToggleFlashlight(args: Map<*, *>): Map<String, Any> {
        val enabled = args["enabled"] as? Boolean ?: true
        val cameraManager = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val cameraId = cameraManager.cameraIdList.firstOrNull { id ->
            val chars = cameraManager.getCameraCharacteristics(id)
            chars.get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: return mapOf("ok" to false, "message" to "Фонарик не найден на устройстве")

        cameraManager.setTorchMode(cameraId, enabled)
        val msg = if (enabled) "Фонарик включён" else "Фонарик выключен"
        return mapOf("ok" to true, "message" to msg)
    }

    private fun handleSaveLocalFile(args: Map<*, *>): Map<String, Any> {
        val path = (args["path"] as? String)?.trim().orEmpty()
        if (path.isEmpty()) return mapOf("ok" to false, "message" to "Пустой путь к файлу")
        val srcFile = File(path)
        if (!srcFile.exists() || !srcFile.isFile) {
            return mapOf("ok" to false, "message" to "Файл не найден на устройстве")
        }

        val displayName = (args["fileName"] as? String)?.trim().orEmpty().ifEmpty { srcFile.name }
        val ext = srcFile.extension.lowercase(Locale.US)
        val mimeType = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: "application/octet-stream"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, displayName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/Pixelka")
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val resolver = contentResolver
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: return mapOf("ok" to false, "message" to "Не удалось создать файл в Загрузках")

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    srcFile.inputStream().use { input -> input.copyTo(out) }
                } ?: throw IllegalStateException("Не удалось открыть поток записи")

                val doneValues = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }
            return mapOf("ok" to true, "message" to "Сохранено в Загрузки/Pixelka/$displayName")
        } else {
            @Suppress("DEPRECATION")
            val downloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            val targetDir = File(downloadsDir, "Pixelka").apply { mkdirs() }
            val targetFile = File(targetDir, displayName)
            srcFile.copyTo(targetFile, overwrite = true)
            return mapOf("ok" to true, "message" to "Сохранено в Загрузки/Pixelka/$displayName")
        }
    }

    private fun parseIsoToMillis(iso: String): Long? {
        if (iso.isEmpty()) return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return runCatching { OffsetDateTime.parse(iso).toInstant().toEpochMilli() }.getOrNull()
                ?: runCatching { Instant.parse(iso).toEpochMilli() }.getOrNull()
                ?: runCatching {
                    LocalDateTime.parse(iso).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
                }.getOrNull()
                ?: runCatching {
                    LocalDate.parse(iso).atTime(9, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
                }.getOrNull()
        }
        val patterns = listOf("yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd")
        for (pattern in patterns) {
            val parsed = runCatching {
                SimpleDateFormat(pattern, Locale.US).parse(iso)?.time
            }.getOrNull()
            if (parsed != null) return parsed
        }
        return null
    }
}