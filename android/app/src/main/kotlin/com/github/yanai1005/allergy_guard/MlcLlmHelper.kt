package com.github.yanai1005.allergy_guard

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import ai.mlc.mlcllm.MLCEngine
import ai.mlc.mlcllm.OpenAIProtocol.*
import java.io.File
import java.io.FileOutputStream

/**
 * MLC LLMを使用したローカルLLM推論ヘルパークラス（標準実装）
 * Qwen2.5-0.5Bモデルを使用してオンデバイスで推論を実行
 */
class MlcLlmHelper(
    private val context: Context,
    private val modelName: String
) {
    private var engine: MLCEngine? = null
    
    companion object {
        private const val TAG = "MlcLlmHelper"
        // 正しいMLC LLM命名規則: {architecture}_{quantization}
        private const val DEFAULT_MODEL_LIB = "qwen2_q4f16_1"
        
        // Note: Native library loading is handled by mlc4j module
    }
    
    /**
     * アセットからファイルシステムにモデルをコピー
     */
    private suspend fun copyAssetToFileSystem(assetPath: String, destPath: String) {
        val destFile = File(destPath)
        if (destFile.exists()) {
            Log.d(TAG, "File already exists: $destPath")
            return
        }
        
        destFile.parentFile?.mkdirs()
        context.assets.open(assetPath).use { input ->
            FileOutputStream(destFile).use { output ->
                input.copyTo(output)
            }
        }
        Log.d(TAG, "Copied $assetPath to $destPath")
    }
    
    /**
     * モデルディレクトリ全体をコピー
     */
    private suspend fun copyModelToFileSystem(modelId: String): String {
        val modelDir = File(context.filesDir, modelId)
        
        // すでにコピー済みかチェック
        val configFile = File(modelDir, "mlc-chat-config.json")
        if (configFile.exists()) {
            Log.d(TAG, "Model already copied to: ${modelDir.absolutePath}")
            return modelDir.absolutePath
        }
        
        Log.d(TAG, "Copying model from assets to: ${modelDir.absolutePath}")
        modelDir.mkdirs()
        
        // アセット内のファイル一覧を取得してコピー
        val assetManager = context.assets
        val files = assetManager.list(modelId) ?: emptyArray()
        
        for (file in files) {
            val assetPath = "$modelId/$file"
            val destPath = File(modelDir, file).absolutePath
            copyAssetToFileSystem(assetPath, destPath)
        }
        
        Log.d(TAG, "Model copy completed")
        return modelDir.absolutePath
    }
    
    /**
     * モデルをロード（MLC LLM標準方式）
     */
    suspend fun loadModel() = withContext(Dispatchers.IO) {
        try {
            Log.d(TAG, "Loading model: $modelName")
            
            // アセットディレクトリの存在確認とデバッグ
            try {
                val assetManager = context.assets
                val modelFiles = assetManager.list("qwen2.5-0.5b-instruct-q4f16_1-MLC")
                Log.d(TAG, "Found ${modelFiles?.size ?: 0} files in model directory (assets)")
            } catch (e: Exception) {
                Log.e(TAG, "Failed to list asset files: ${e.message}", e)
            }
            
            // モデルIDの設定
            val modelId = "qwen2.5-0.5b-instruct-q4f16_1-MLC"
            val modelLib = DEFAULT_MODEL_LIB
            
            // モデルをファイルシステムにコピー
            val modelPath = copyModelToFileSystem(modelId)
            Log.d(TAG, "Model path: $modelPath")
            Log.d(TAG, "Model lib: $modelLib")
            
            // MLC Engineの初期化
            engine = MLCEngine()
            
            // ファイルシステムパスを使用してモデルをロード
            engine?.reload(modelPath, modelLib)
            
            Log.d(TAG, "Model loaded successfully")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to load model: ${e.message}", e)
            throw e
        }
    }
    
    /**
     * テキストを生成
     */
    suspend fun generateText(
        prompt: String,
        maxTokens: Int = 200,
        temperature: Float = 0.3f
    ): String = withContext(Dispatchers.IO) {
        try {
            val engine = this@MlcLlmHelper.engine 
                ?: throw IllegalStateException("Model not loaded. Call loadModel() first.")
            
            Log.d(TAG, "Generating text for prompt: ${prompt.take(100)}...")
            
            // 推論実行（ストリーミング）
            val channel = engine.chat.completions.create(
                messages = listOf(
                    ChatCompletionMessage(
                        role = ChatCompletionRole.user,
                        content = prompt
                    )
                ),
                max_tokens = maxTokens,
                temperature = temperature,
                stream_options = StreamOptions(include_usage = true)
            )
            
            val result = StringBuilder()
            for (response in channel) {
                if (response.choices.size > 0) {
                    response.choices[0].delta.content?.asText()?.let { content ->
                        result.append(content)
                    }
                }
            }
            
            val finalResult = result.toString()
            Log.d(TAG, "Generated text: ${finalResult.take(100)}...")
            return@withContext finalResult
            
        } catch (e: Exception) {
            Log.e(TAG, "Failed to generate text: ${e.message}", e)
            throw e
        }
    }
    
    /**
     * モデルがロード済みかチェック
     */
    fun isModelLoaded(): Boolean {
        return engine != null
    }
    
    /**
     * リソースを解放
     */
    suspend fun dispose() = withContext(Dispatchers.IO) {
        try {
            engine?.unload()
            engine = null
            Log.d(TAG, "MLC LLM resources disposed")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to dispose resources", e)
        }
    }
}