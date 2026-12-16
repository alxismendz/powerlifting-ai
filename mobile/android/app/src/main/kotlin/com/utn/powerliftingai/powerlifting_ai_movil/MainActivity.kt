package com.utn.powerliftingai.powerlifting_ai_movil

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Actividad principal. Además de Flutter, expone el canal
 * "powerlifting_ai/imagen" para convertir fotogramas de la cámara
 * (NV21 o YUV_420_888 de 3 planos) a JPEG con el compresor nativo de
 * Android, en un hilo aparte para no bloquear la interfaz, y el canal
 * "powerlifting_ai/actualizacion" (ver ActualizadorApk) para actualizar la
 * app desde la propia app.
 */
class MainActivity : FlutterActivity() {
    private val canal = "powerlifting_ai/imagen"
    private val ejecutor = Executors.newSingleThreadExecutor()
    private val hiloPrincipal = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "powerlifting_ai/actualizacion")
            .setMethodCallHandler(ActualizadorApk(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, canal).setMethodCallHandler { call, result ->
            if (call.method != "aJpeg") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val width = call.argument<Int>("width") ?: 0
            val height = call.argument<Int>("height") ?: 0
            val planes = call.argument<List<ByteArray>>("planes") ?: emptyList()
            val rowStrides = call.argument<List<Int>>("rowStrides") ?: emptyList()
            val pixelStrides = call.argument<List<Int>>("pixelStrides") ?: emptyList()
            val quality = call.argument<Int>("quality") ?: 70
            ejecutor.execute {
                try {
                    val jpeg = aJpeg(width, height, planes, rowStrides, pixelStrides, quality)
                    hiloPrincipal.post { result.success(jpeg) }
                } catch (e: Exception) {
                    hiloPrincipal.post { result.error("JPEG", e.message, null) }
                }
            }
        }
    }

    private fun aJpeg(
        width: Int, height: Int, planes: List<ByteArray>,
        rowStrides: List<Int>, pixelStrides: List<Int>, quality: Int,
    ): ByteArray {
        require(width > 0 && height > 0 && planes.isNotEmpty()) { "Fotograma vacío" }
        val (nv21, strides) = if (planes.size == 1) {
            // NV21 contiguo (ImageFormatGroup.nv21): Y y VU intercalado con el mismo paso.
            Pair(planes[0], intArrayOf(rowStrides[0], rowStrides[0]))
        } else {
            Pair(yuv420ANv21(width, height, planes, rowStrides, pixelStrides), null)
        }
        val salida = ByteArrayOutputStream()
        YuvImage(nv21, ImageFormat.NV21, width, height, strides)
            .compressToJpeg(Rect(0, 0, width, height), quality.coerceIn(1, 100), salida)
        return salida.toByteArray()
    }

    /** Reempaqueta YUV_420_888 (3 planos con pasos arbitrarios) a NV21. */
    private fun yuv420ANv21(
        width: Int, height: Int, planes: List<ByteArray>,
        rowStrides: List<Int>, pixelStrides: List<Int>,
    ): ByteArray {
        val y = planes[0]
        val u = planes[1]
        val v = planes[2]
        val salida = ByteArray(width * height * 3 / 2)
        var pos = 0
        for (fila in 0 until height) {
            System.arraycopy(y, fila * rowStrides[0], salida, pos, width)
            pos += width
        }
        val uvRow = rowStrides[1]
        val uvPixel = pixelStrides.getOrElse(1) { 1 }
        for (fila in 0 until height / 2) {
            for (col in 0 until width / 2) {
                val i = fila * uvRow + col * uvPixel
                salida[pos++] = v[i]
                salida[pos++] = u[i]
            }
        }
        return salida
    }
}
