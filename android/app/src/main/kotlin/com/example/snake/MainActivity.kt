package com.example.snake

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Единственная задача натива в этом приложении — сказать Dart, рисует ли
 * Impeller через OpenGLES.
 *
 * Зачем: на GL начало кадрового буфера в левом НИЖНЕМ углу, а аппаратный путь
 * движка (tiny3d) написан под конвенцию Metal/Vulkan с левым верхним. На GLES
 * кадр выходит зеркальным по вертикали, при этом flutter_gpu там поднимается
 * и об ошибке не сообщает. Из Dart бэкенд не спросить: GpuContext отдаёт
 * только форматы и выравнивания, имени бэкенда в API нет.
 *
 * ПОЧЕМУ НЕ ОДНОЙ ПРОВЕРКОЙ VULKAN. Наличие Vulkan само по себе ничего не
 * решает: Android-эмулятор рапортует vulkan.version = 1.3.0, а живой телефон
 * (Galaxy A73) — 1.1.0, и при этом на GLES уходит именно ЭМУЛЯТОР. Движок
 * Flutter не берёт Vulkan на эмуляторах по собственному чёрному списку. Поэтому
 * условий два, и они закрывают оба известных случая GLES: эмулятор и железо без
 * Vulkan 1.1.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "snake/platform",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "impellerUsesGles" -> result.success(impellerUsesGles())
                else -> result.notImplemented()
            }
        }
    }

    private fun impellerUsesGles(): Boolean = isEmulator() || !hasVulkan11()

    /** Vulkan 1.1 — минимум, на котором Impeller вообще берёт Vulkan. */
    private fun hasVulkan11(): Boolean {
        // 0x00401000 — Vulkan 1.1.0 в кодировке VK_MAKE_VERSION.
        val vulkan11 = 0x00401000
        return packageManager.hasSystemFeature(
            PackageManager.FEATURE_VULKAN_HARDWARE_VERSION,
            vulkan11,
        )
    }

    /**
     * Эмулятор. Проверяем несколько признаков сразу: у образов Google APIs,
     * AOSP и сторонних эмуляторов совпадает не всё, а промахнуться здесь —
     * значит оставить зеркальную картинку.
     */
    private fun isEmulator(): Boolean {
        val fp = Build.FINGERPRINT ?: ""
        return fp.startsWith("generic") ||
            fp.startsWith("unknown") ||
            fp.contains("emulator", ignoreCase = true) ||
            Build.HARDWARE in setOf("goldfish", "ranchu", "cutf_cvm", "cutf") ||
            (Build.MODEL ?: "").contains("sdk_gphone", ignoreCase = true) ||
            (Build.PRODUCT ?: "").contains("sdk", ignoreCase = true) ||
            (Build.MANUFACTURER ?: "") == "Genymotion"
    }
}
