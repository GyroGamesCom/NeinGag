package dev.neingag.app

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import okhttp3.Call
import okhttp3.Callback
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

class ApiBridge {
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .protocols(listOf(Protocol.HTTP_1_1))
        .build()

    // Uploads stream the selected photo/video from disk and may wait for the
    // server to finish processing, so they get much more generous timeouts.
    private val uploadClient = client.newBuilder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(5, TimeUnit.MINUTES)
        .writeTimeout(5, TimeUnit.MINUTES)
        .build()

    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "request" -> request(call, result)
            "upload" -> upload(call, result)
            else -> result.notImplemented()
        }
    }

    private fun request(call: MethodCall, result: MethodChannel.Result) {
        val method = call.argument<String>("method") ?: "GET"
        val url = call.argument<String>("url") ?: ""
        val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
        val body = call.argument<String>("body")
        val contentType = call.argument<String>("contentType")

        val requestBody = body?.toRequestBody(contentType?.toMediaTypeOrNull())
        val builder = Request.Builder().url(url)
        headers.forEach { (key, value) -> builder.header(key, value) }
        builder.method(method, requestBody)

        enqueue(client, builder.build(), result)
    }

    private fun upload(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url") ?: ""
        val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
        val fields = call.argument<Map<String, String>>("fields") ?: emptyMap()
        val fileField = call.argument<String>("fileField") ?: "imageData"
        val filePath = call.argument<String>("filePath") ?: ""
        val fileName = call.argument<String>("fileName") ?: "upload.jpg"
        val contentType =
            call.argument<String>("contentType")?.toMediaTypeOrNull()
                ?: "application/octet-stream".toMediaTypeOrNull()

        val file = File(filePath)
        if (!file.exists()) {
            result.error("file", "Selected file no longer exists", null)
            return
        }

        val bodyBuilder = MultipartBody.Builder().setType(MultipartBody.FORM)
        fields.forEach { (key, value) -> bodyBuilder.addFormDataPart(key, value) }
        bodyBuilder.addFormDataPart(
            fileField,
            fileName,
            file.asRequestBody(contentType),
        )

        val builder = Request.Builder().url(url)
        headers.forEach { (key, value) -> builder.header(key, value) }
        builder.post(bodyBuilder.build())

        enqueue(uploadClient, builder.build(), result)
    }

    private fun enqueue(
        httpClient: OkHttpClient,
        request: Request,
        result: MethodChannel.Result,
    ) {
        httpClient.newCall(request).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                main.post { result.error("network", e.message ?: "Network error", null) }
            }

            override fun onResponse(call: Call, response: Response) {
                val text = response.body?.string() ?: ""
                val payload = mapOf("status" to response.code, "body" to text)
                main.post { result.success(payload) }
            }
        })
    }
}
