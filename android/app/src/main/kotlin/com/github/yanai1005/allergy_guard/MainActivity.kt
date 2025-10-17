package com.github.yanai1005.allergy_guard

import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.github.yanai1005.allergy_guard/onnx_ai"
    private var onnxHelper: ONNXAllergenHelper? = null
    private val coroutineScope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    
    companion object {
        private const val TAG = "MainActivity"
        private var librariesLoaded = false
        
        init {
            Log.d(TAG, "MainActivity initialized - using ONNX Runtime for AI analysis")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> {
                    val modelPath = call.argument<String>("modelPath") ?: "allergen_classifier.onnx"
                    coroutineScope.launch {
                        try {
                            onnxHelper = ONNXAllergenHelper(applicationContext, modelPath)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INIT_ERROR", e.message, null)
                        }
                    }
                }
                "loadModel" -> {
                    coroutineScope.launch {
                        try {
                            onnxHelper?.loadModel()
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("LOAD_ERROR", e.message, null)
                        }
                    }
                }
                "generate" -> {
                    val prompt = call.argument<String>("prompt")
                    val maxTokens = call.argument<Int>("maxTokens") ?: 200
                    val temperature = call.argument<Double>("temperature") ?: 0.7
                    
                    if (prompt == null) {
                        result.error("INVALID_ARGUMENT", "Prompt is required", null)
                        return@setMethodCallHandler
                    }
                    
                    coroutineScope.launch {
                        try {
                            val response = onnxHelper?.generateText(prompt, maxTokens, temperature.toFloat())
                            result.success(response)
                        } catch (e: Exception) {
                            result.error("GENERATE_ERROR", e.message, null)
                        }
                    }
                }
                "generateDishDescription" -> {
                    val dishName = call.argument<String>("dishName")
                    val language = call.argument<String>("language") ?: "japanese"
                    
                    if (dishName == null) {
                        result.error("INVALID_ARGUMENT", "Dish name is required", null)
                        return@setMethodCallHandler
                    }
                    
                    coroutineScope.launch {
                        try {
                            val response = onnxHelper?.generateDishDescription(dishName, language)
                            result.success(response)
                        } catch (e: Exception) {
                            result.error("DESCRIPTION_ERROR", e.message, null)
                        }
                    }
                }
                "isModelDownloaded" -> {
                    coroutineScope.launch {
                        try {
                            // ONNX models are bundled with the app
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CHECK_ERROR", e.message, null)
                        }
                    }
                }
                "downloadModel" -> {
                    coroutineScope.launch {
                        try {
                            // ONNX models are bundled, no download needed
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("DOWNLOAD_ERROR", e.message, null)
                        }
                    }
                }
                "dispose" -> {
                    coroutineScope.launch {
                        try {
                            onnxHelper?.cleanup()
                            onnxHelper = null
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("DISPOSE_ERROR", e.message, null)
                        }
                    }
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onDestroy() {
        coroutineScope.cancel()
        coroutineScope.launch {
            onnxHelper?.cleanup()
        }
        super.onDestroy()
    }
}