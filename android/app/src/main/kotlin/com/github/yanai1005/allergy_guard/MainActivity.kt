package com.github.yanai1005.allergy_guard

import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.github.yanai1005.allergy_guard/mlc_llm"
    private var mlcLlmHelper: MlcLlmHelper? = null
    private val coroutineScope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    
    companion object {
        private const val TAG = "MainActivity"
        private var librariesLoaded = false
        
        init {
            // Load native libraries early
            try {
                Log.d(TAG, "═══════════════════════════════════════════════")
                Log.d(TAG, "Loading native libraries in MainActivity...")
                Log.d(TAG, "═══════════════════════════════════════════════")
                
                System.loadLibrary("c++_shared")
                Log.d(TAG, "✓ c++_shared loaded")
                
                System.loadLibrary("mlc_native_loader")
                Log.d(TAG, "✓ mlc_native_loader loaded")
                
                System.loadLibrary("tvm4j_runtime_packed")
                Log.d(TAG, "✓ tvm4j_runtime_packed loaded")
                
                // Initialize TVM Base class
                Class.forName("org.apache.tvm.Base")
                Log.d(TAG, "✓ TVM Base class initialized")
                
                System.loadLibrary("qwen2_q4f16_1")
                Log.d(TAG, "✓ qwen2_q4f16_1 loaded")
                
                librariesLoaded = true
                Log.d(TAG, "═══════════════════════════════════════════════")
                Log.d(TAG, "✓✓✓ All libraries loaded successfully ✓✓✓")
                Log.d(TAG, "═══════════════════════════════════════════════")
            } catch (e: Throwable) {
                Log.e(TAG, "✗ Failed to load libraries: ${e.message}", e)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "initialize" -> {
                    val modelPath = call.argument<String>("modelPath") ?: "qwen2.5-0.5b-instruct-q4f16_1-MLC"
                    coroutineScope.launch {
                        try {
                            mlcLlmHelper = MlcLlmHelper(applicationContext, modelPath)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INIT_ERROR", e.message, null)
                        }
                    }
                }
                "loadModel" -> {
                    coroutineScope.launch {
                        try {
                            mlcLlmHelper?.loadModel()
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
                            val response = mlcLlmHelper?.generateText(prompt, maxTokens, temperature.toFloat())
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
                            val response = mlcLlmHelper?.generateDishDescription(dishName, language)
                            result.success(response)
                        } catch (e: Exception) {
                            result.error("DESCRIPTION_ERROR", e.message, null)
                        }
                    }
                }
                "isModelDownloaded" -> {
                    coroutineScope.launch {
                        try {
                            // Rule-based system is always available
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("CHECK_ERROR", e.message, null)
                        }
                    }
                }
                "downloadModel" -> {
                    coroutineScope.launch {
                        try {
                            // No download needed for rule-based system
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("DOWNLOAD_ERROR", e.message, null)
                        }
                    }
                }
                "dispose" -> {
                    coroutineScope.launch {
                        try {
                            mlcLlmHelper?.cleanup()
                            mlcLlmHelper = null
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
            mlcLlmHelper?.cleanup()
        }
        super.onDestroy()
    }
}