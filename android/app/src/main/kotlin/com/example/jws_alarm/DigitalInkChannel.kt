package com.example.jws_alarm

import android.content.Context
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognition
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognitionModel
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognitionModelIdentifier
import com.google.mlkit.vision.digitalink.recognition.DigitalInkRecognizerOptions
import com.google.mlkit.vision.digitalink.recognition.Ink
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

internal class DigitalInkChannel(
  private val appContext: Context,
) {
  private val modelManager: RemoteModelManager = RemoteModelManager.getInstance()

  fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
    try {
      return when (call.method) {
        "hasModel" -> {
          val languageTag = call.argument<String>("languageTag")
          val model = buildModel(languageTag, result) ?: return true
          modelManager.isModelDownloaded(model)
            .addOnSuccessListener { ok -> result.success(ok) }
            .addOnFailureListener { e -> result.error("MODEL_CHECK_FAILED", e.message, null) }
            .addOnCanceledListener { result.error("MODEL_CHECK_CANCELED", "Canceled", null) }
          true
        }

        "downloadModel" -> {
          val languageTag = call.argument<String>("languageTag")
          val model = buildModel(languageTag, result) ?: return true
          val conditions = DownloadConditions.Builder().build()
          modelManager.download(model, conditions)
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { e -> result.error("MODEL_DOWNLOAD_FAILED", e.message, null) }
            .addOnCanceledListener { result.error("MODEL_DOWNLOAD_CANCELED", "Canceled", null) }
          true
        }

        "deleteModel" -> {
          val languageTag = call.argument<String>("languageTag")
          val model = buildModel(languageTag, result) ?: return true
          modelManager.deleteDownloadedModel(model)
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { e -> result.error("MODEL_DELETE_FAILED", e.message, null) }
            .addOnCanceledListener { result.error("MODEL_DELETE_CANCELED", "Canceled", null) }
          true
        }

        "recognize" -> {
          val languageTag = call.argument<String>("languageTag")
          val model = buildModel(languageTag, result) ?: return true
          val ink = buildInk(call.argument<Any>("strokes"), result) ?: return true

          val recognizer = DigitalInkRecognition.getClient(
            DigitalInkRecognizerOptions.builder(model).build()
          )

          recognizer.recognize(ink)
            .addOnSuccessListener { res ->
              val candidates = res.candidates
              val top = candidates.firstOrNull()?.text ?: ""
              val top10 = candidates.take(10).map { it.text }
              val payload: Map<String, Any?> = mapOf(
                "text" to top,
                "candidates" to top10,
              )
              result.success(payload)
              try {
                recognizer.close()
              } catch (_: Throwable) {}
            }
            .addOnFailureListener { e ->
              try {
                recognizer.close()
              } catch (_: Throwable) {}
              result.error("RECOGNIZE_FAILED", e.message, null)
            }
            .addOnCanceledListener {
              try {
                recognizer.close()
              } catch (_: Throwable) {}
              result.error("RECOGNIZE_CANCELED", "Canceled", null)
            }
          true
        }

        else -> false
      }
    } catch (t: Throwable) {
      // 예외가 발생해도 Flutter가 무한 대기하지 않게 항상 응답한다.
      result.error("INK_CHANNEL_CRASH", t.message, null)
      return true
    }
  }

  private fun buildModel(languageTag: String?, result: MethodChannel.Result): DigitalInkRecognitionModel? {
    val tag = (languageTag ?: "").trim()
    if (tag.isEmpty()) {
      result.error("BAD_ARGS", "languageTag is required", null)
      return null
    }
    val id = try {
      DigitalInkRecognitionModelIdentifier.fromLanguageTag(tag)
    } catch (t: Throwable) {
      result.error("BAD_LANGUAGE_TAG", "Invalid languageTag=$tag (${t.message})", null)
      return null
    }
    if (id == null) {
      result.error("UNSUPPORTED_LANGUAGE", "Unsupported languageTag=$tag", null)
      return null
    }
    return DigitalInkRecognitionModel.builder(id).build()
  }

  @Suppress("UNCHECKED_CAST")
  private fun buildInk(strokesAny: Any?, result: MethodChannel.Result): Ink? {
    // Flutter에서 넘어오는 구조:
    // strokes: List<List<Map<String, num>>> (각 포인트는 {x,y,t})
    val strokes = strokesAny as? List<*>
    if (strokes == null) {
      result.error("BAD_ARGS", "strokes must be a List", null)
      return null
    }

    val inkBuilder = Ink.builder()
    for (strokeAny in strokes) {
      val points = strokeAny as? List<*>
      if (points == null || points.isEmpty()) continue

      val strokeBuilder = Ink.Stroke.builder()
      for (ptAny in points) {
        val m = ptAny as? Map<*, *> ?: continue
        val x = (m["x"] as? Number)?.toFloat() ?: continue
        val y = (m["y"] as? Number)?.toFloat() ?: continue
        val t = (m["t"] as? Number)?.toLong() ?: 0L
        strokeBuilder.addPoint(Ink.Point.create(x, y, t))
      }
      inkBuilder.addStroke(strokeBuilder.build())
    }
    val ink = inkBuilder.build()
    if (ink.strokes.isEmpty()) {
      result.error("BAD_ARGS", "No strokes provided", null)
      return null
    }
    return ink
  }
}

