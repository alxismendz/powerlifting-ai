package com.utn.powerliftingai.powerlifting_ai_movil

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.Presentation
import androidx.media3.effect.TextureOverlay
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import java.io.File

/**
 * Historia con video para redes sociales: recorta el video a [maxMs]
 * milisegundos, lo lleva a 1080 x 1920 (9:16, recortando lo que sobra) y le
 * pega encima la imagen PNG transparente del resumen de progreso.
 *
 * Todo ocurre en el teléfono con Media3 Transformer (códec de hardware); no
 * se envía nada al servidor. Debe llamarse desde el hilo principal.
 */
@UnstableApi
class ComponedorVideoHistoria(private val contexto: Context) {

    fun componer(
        video: String,
        superposicion: String,
        salida: String,
        maxMs: Long,
        alTerminar: (String) -> Unit,
        alFallar: (String) -> Unit,
    ) {
        val imagen = BitmapFactory.decodeFile(superposicion)
        if (imagen == null) {
            alFallar("No se pudo leer la imagen del resumen")
            return
        }
        File(salida).delete()
        val item = MediaItem.Builder()
            .setUri(Uri.fromFile(File(video)))
            .setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setEndPositionMs(maxMs).build()
            )
            .build()
        val efectos: List<Effect> = listOf(
            Presentation.createForWidthAndHeight(
                ANCHO, ALTO, Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
            ),
            OverlayEffect(listOf<TextureOverlay>(BitmapOverlay.createStaticBitmapOverlay(imagen))),
        )
        val editado = EditedMediaItem.Builder(item)
            .setEffects(Effects(listOf(), efectos))
            .build()
        val transformador = Transformer.Builder(contexto)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    imagen.recycle()
                    alTerminar(salida)
                }

                override fun onError(
                    composition: Composition,
                    exportResult: ExportResult,
                    exportException: ExportException,
                ) {
                    imagen.recycle()
                    alFallar(exportException.message ?: "Error al procesar el video")
                }
            })
            .build()
        transformador.start(editado, salida)
    }

    companion object {
        const val ANCHO = 1080
        const val ALTO = 1920
    }
}
