package com.github.yanai1005.allergy_guard

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class ONNXAllergenHelper(
    private val context: Context,
    private val modelPath: String
) {
    private val TAG = "ONNXAllergenHelper"
    private val onnxAnalyzer = ONNXAllergenAnalyzer(context)
    private var isInitialized = false

    suspend fun loadModel() {
        withContext(Dispatchers.IO) {
            try {
                Log.d(TAG, "Loading ONNX allergen model...")
                val loaded = onnxAnalyzer.loadModel("allergen_classifier.onnx")
                isInitialized = loaded
                if (loaded) {
                    Log.d(TAG, "ONNX model loaded successfully")
                } else {
                    Log.w(TAG, "ONNX model not loaded, will use rule-based fallback")
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to load ONNX model", e)
                isInitialized = false
            }
        }
    }

    suspend fun generateText(
        prompt: String,
        maxTokens: Int = 200,
        temperature: Float = 0.7f
    ): String = withContext(Dispatchers.Default) {
        try {
            Log.d(TAG, "Analyzing allergen risk with ONNX AI model...")
            Log.d(TAG, "Prompt received: ${prompt.take(200)}...")
            
            // Parse Japanese format prompt
            // Expected format:
            // 【料理名】
            // dishName
            // 【原材料】
            // ingredients
            // 【確認するアレルギー物質】
            // allergen
            
            val dishName = extractJapaneseField(prompt, "【料理名】", "【")
            val ingredients = extractJapaneseField(prompt, "【原材料】", "【")
            val targetAllergen = extractJapaneseField(prompt, "【確認するアレルギー物質】", null)
            
            Log.d(TAG, "Dish: $dishName, Ingredients: $ingredients, Target: $targetAllergen")
            
            if (dishName.isEmpty() && ingredients.isEmpty() && targetAllergen.isEmpty()) {
                Log.w(TAG, "Failed to parse prompt, returning low confidence result")
                return@withContext """
                {
                    "contains_allergen": false,
                    "confidence": "low",
                    "reasoning": "Unable to parse input properly",
                    "recommendation": "Please check ingredients manually",
                    "analysis_method": "parse_error"
                }
                """.trimIndent()
            }
            
            val result = onnxAnalyzer.analyzeAllergenRisk(
                dishName = dishName,
                ingredients = ingredients,
                targetAllergen = targetAllergen
            )
            
            Log.d(TAG, "Analysis result: $result")
            result
        } catch (e: Exception) {
            Log.e(TAG, "Error during text generation", e)
            """
            {
                "contains_allergen": false,
                "confidence": "error",
                "reasoning": "Error during analysis: ${e.message}",
                "recommendation": "Unable to analyze, please check ingredients manually",
                "analysis_method": "error"
            }
            """.trimIndent()
        }
    }

    private fun extractJapaneseField(text: String, startMarker: String, endMarker: String?): String {
        val startIndex = text.indexOf(startMarker)
        if (startIndex == -1) return ""
        
        val contentStart = startIndex + startMarker.length
        val contentEnd = if (endMarker != null) {
            // Find the next section marker
            val endIndex = text.indexOf(endMarker, contentStart)
            if (endIndex == -1) text.length else endIndex
        } else {
            // For the last field, find the first line break followed by empty line or "上記"
            val afterMarker = text.substring(contentStart)
            val lines = afterMarker.lines()
            var endPos = 0
            var foundContent = false
            
            for ((index, line) in lines.withIndex()) {
                val trimmed = line.trim()
                if (trimmed.isNotEmpty() && !foundContent) {
                    // First non-empty line is our content
                    foundContent = true
                    endPos = contentStart + afterMarker.indexOf(line) + line.length
                    break
                }
            }
            
            if (endPos == 0) text.length else endPos
        }
        
        return text.substring(contentStart, contentEnd)
            .trim()
            .lines()
            .firstOrNull { it.isNotBlank() }
            ?.trim() ?: ""
    }

    suspend fun generateDishDescription(
        dishName: String,
        language: String = "japanese"
    ): String = withContext(Dispatchers.Default) {
        try {
            Log.d(TAG, "Generating dish description for: $dishName in $language")
            
            val description = onnxAnalyzer.generateDishDescription(dishName, language)
            
            Log.d(TAG, "Generated description: $description")
            description
        } catch (e: Exception) {
            Log.e(TAG, "Error during dish description generation", e)
            val fallbackDescription = when (language.lowercase()) {
                "english" -> "$dishName is a delicious dish with carefully selected ingredients."
                else -> "$dishName は厳選された食材を使った美味しい料理です。"
            }
            """
            {
                "description": "$fallbackDescription",
                "category": "unknown",
                "confidence": "error",
                "similarity_score": 0.0,
                "language": "$language",
                "generation_method": "error_fallback"
            }
            """.trimIndent()
        }
    }

    fun cleanup() {
        try {
            onnxAnalyzer.cleanup()
            isInitialized = false
            Log.d(TAG, "Cleanup completed")
        } catch (e: Exception) {
            Log.w(TAG, "Error during cleanup", e)
        }
    }
}
