package com.github.yanai1005.allergy_guard

import ai.onnxruntime.*
import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlin.math.absoluteValue

class ONNXAllergenAnalyzer(private val context: Context) {
    private val TAG = "ONNXAllergenAnalyzer"
    private val ortEnvironment = OrtEnvironment.getEnvironment()
    private lateinit var session: OrtSession
    private var isModelLoaded = false
    
    // BERT vocabulary loaded from vocab.txt
    private val vocabulary = mutableMapOf<String, Long>()
    private var isVocabularyLoaded = false
    
    companion object {
        // ONNX model size limit (1GB)
        const val ONNX_MODEL_MAX_SIZE_MB = 1024
    }
    
    suspend fun loadModel(modelName: String = "allergen_classifier.onnx"): Boolean {
        return withContext(Dispatchers.IO) {
            try {
                Log.d(TAG, "Loading ONNX model: $modelName")
                
                // Load vocabulary first
                if (!loadVocabulary()) {
                    Log.w(TAG, "Failed to load vocabulary, using fallback")
                    return@withContext false
                }
                
                // Check model size first to avoid OOM
                val modelInputStream = try {
                    context.assets.open("models/$modelName")
                } catch (e: Exception) {
                    Log.w(TAG, "Model file not found: $modelName")
                    return@withContext false
                }
                
                val modelSizeMB = try {
                    val fd = context.assets.openFd("models/$modelName")
                    val sizeBytes = fd.length
                    fd.close()
                    sizeBytes / (1024 * 1024) // Convert to MB
                } catch (e: Exception) {
                    Log.w(TAG, "Could not determine model size")
                    880L // Assume known size
                }
                
                Log.d(TAG, "Model size: ${modelSizeMB}MB")
                
                if (modelSizeMB > ONNX_MODEL_MAX_SIZE_MB) {
                    Log.w(TAG, "Model too large (${modelSizeMB}MB) exceeds limit (${ONNX_MODEL_MAX_SIZE_MB}MB)")
                    modelInputStream.close()
                    return@withContext false
                }
                
                // If model is small enough, try to load it
                try {
                    Log.d(TAG, "Loading ${modelSizeMB}MB model...")
                    val modelBytes = modelInputStream.readBytes()
                    modelInputStream.close()
                    session = ortEnvironment.createSession(modelBytes)
                } catch (e: OutOfMemoryError) {
                    Log.e(TAG, "OutOfMemoryError loading model: ${e.message}")
                    modelInputStream.close()
                    return@withContext false
                } catch (e: Exception) {
                    Log.e(TAG, "Failed to create ONNX session: ${e.message}")
                    modelInputStream.close()
                    return@withContext false
                }
                isModelLoaded = true
                Log.d(TAG, "ONNX model loaded successfully with ${vocabulary.size} vocabulary tokens")
                true
            } catch (e: Exception) {
                Log.e(TAG, "Failed to load ONNX model", e)
                isModelLoaded = false
                false
            }
        }
    }
    
    private fun loadVocabulary(): Boolean {
        return try {
            Log.d(TAG, "Loading BERT vocabulary...")
            context.assets.open("models/vocab.txt").bufferedReader().use { reader ->
                var index = 0L
                reader.forEachLine { token ->
                    vocabulary[token.trim()] = index++
                }
            }
            isVocabularyLoaded = true
            Log.d(TAG, "Vocabulary loaded: ${vocabulary.size} tokens")
            true
        } catch (e: Exception) {
            Log.e(TAG, "Failed to load vocabulary", e)
            isVocabularyLoaded = false
            false
        }
    }
    
    suspend fun analyzeAllergenRisk(
        dishName: String,
        ingredients: String,
        targetAllergen: String
    ): String = withContext(Dispatchers.Default) {
        
        if (!isModelLoaded) {
            Log.w(TAG, "ONNX model not loaded, using fallback analysis")
            return@withContext analyzeFallback(dishName, ingredients, targetAllergen)
        }
        
        try {
            Log.d(TAG, "Analyzing: dish='$dishName', ingredients='$ingredients', allergen='$targetAllergen'")
            
            // Get embedding for the dish
            val dishEmbedding = getEmbedding("$dishName $ingredients")
            
            // Get reference embeddings for allergen-containing and safe items
            val allergenPositiveEmbedding = getEmbedding(getAllergenPositiveReference(targetAllergen))
            val allergenNegativeEmbedding = getEmbedding(getAllergenNegativeReference(targetAllergen))
            
            // Calculate cosine similarity
            val similarityToPositive = cosineSimilarity(dishEmbedding, allergenPositiveEmbedding)
            val similarityToNegative = cosineSimilarity(dishEmbedding, allergenNegativeEmbedding)
            
            Log.d(TAG, "Similarity to positive: $similarityToPositive, to negative: $similarityToNegative")
            
            // Decision based on similarity scores
            val score = similarityToPositive - similarityToNegative
            
            // Also check rule-based keywords
            val ruleBasedResult = analyzeFallback(dishName, ingredients, targetAllergen)
            val ruleBasedContains = ruleBasedResult.contains("\"contains_allergen\": true")
            
            // Combine embedding similarity with rule-based check
            val containsAllergen = score > 0.1f || (ruleBasedContains && score > -0.2f)
            
            val confidence = when {
                score.absoluteValue > 0.3f -> "high"
                score.absoluteValue > 0.15f -> "medium"
                else -> "low"
            }
            
            val reasoning = when {
                containsAllergen && score > 0.3f -> 
                    "High semantic similarity to $targetAllergen-containing dishes (score: %.3f)".format(score)
                containsAllergen && ruleBasedContains -> 
                    "Contains allergen keywords and moderate semantic similarity (score: %.3f)".format(score)
                containsAllergen -> 
                    "Moderate similarity to $targetAllergen-containing dishes (score: %.3f)".format(score)
                else -> 
                    "Low similarity to $targetAllergen-containing dishes (score: %.3f)".format(score)
            }
            
            val recommendation = when {
                containsAllergen && score > 0.3f -> 
                    "This dish likely contains $targetAllergen. Avoid if allergic."
                containsAllergen -> 
                    "This dish may contain $targetAllergen. Check with restaurant to confirm."
                else -> 
                    "This dish appears safe regarding $targetAllergen, but always verify ingredients."
            }
            
            """
            {
                "contains_allergen": $containsAllergen,
                "confidence": "$confidence",
                "score": $score,
                "similarity_positive": $similarityToPositive,
                "similarity_negative": $similarityToNegative,
                "reasoning": "$reasoning",
                "recommendation": "$recommendation",
                "analysis_method": "embedding_similarity"
            }
            """.trimIndent()
            
        } catch (e: Exception) {
            Log.e(TAG, "ONNX inference failed, using fallback", e)
            analyzeFallback(dishName, ingredients, targetAllergen)
        }
    }
    
    private suspend fun getEmbedding(text: String): FloatArray = withContext(Dispatchers.Default) {
        try {
            val tokenizedResult = tokenizeTextWithMask(text)
            val inputIdsTensor = OnnxTensor.createTensor(ortEnvironment, tokenizedResult.first)
            val attentionMaskTensor = OnnxTensor.createTensor(ortEnvironment, tokenizedResult.second)
            
            val sequenceLength = tokenizedResult.first[0].size
            val tokenTypeIds = Array(1) { LongArray(sequenceLength) { 0L } }
            val tokenTypeIdsTensor = OnnxTensor.createTensor(ortEnvironment, tokenTypeIds)
            
            val inputs = mapOf(
                "input_ids" to inputIdsTensor,
                "attention_mask" to attentionMaskTensor,
                "token_type_ids" to tokenTypeIdsTensor
            )
            
            val results = session.run(inputs)
            val embedding = extractEmbedding(results)
            
            results.close()
            inputIdsTensor.close()
            attentionMaskTensor.close()
            tokenTypeIdsTensor.close()
            
            embedding
        } catch (e: Exception) {
            Log.e(TAG, "Failed to get embedding for: $text", e)
            FloatArray(384) { 0f } // Return zero vector on error
        }
    }
    
    private fun extractEmbedding(results: OrtSession.Result): FloatArray {
        return try {
            val output = results[0].value
            
            when (output) {
                is Array<*> -> {
                    if (output.isNotEmpty()) {
                        val firstElement = output[0]
                        when (firstElement) {
                            is FloatArray -> firstElement
                            is Array<*> -> {
                                val innerArray = firstElement[0]
                                when (innerArray) {
                                    is FloatArray -> innerArray
                                    else -> FloatArray(384) { 0f }
                                }
                            }
                            else -> FloatArray(384) { 0f }
                        }
                    } else {
                        FloatArray(384) { 0f }
                    }
                }
                is FloatArray -> output
                else -> FloatArray(384) { 0f }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to extract embedding", e)
            FloatArray(384) { 0f }
        }
    }
    
    private fun cosineSimilarity(vec1: FloatArray, vec2: FloatArray): Float {
        if (vec1.size != vec2.size) {
            Log.w(TAG, "Vector size mismatch: ${vec1.size} vs ${vec2.size}")
            return 0f
        }
        
        var dotProduct = 0f
        var norm1 = 0f
        var norm2 = 0f
        
        for (i in vec1.indices) {
            dotProduct += vec1[i] * vec2[i]
            norm1 += vec1[i] * vec1[i]
            norm2 += vec2[i] * vec2[i]
        }
        
        val denominator = kotlin.math.sqrt(norm1) * kotlin.math.sqrt(norm2)
        return if (denominator > 0) dotProduct / denominator else 0f
    }
    
    private fun getAllergenPositiveReference(allergen: String): String {
        // Reference texts for dishes that contain the allergen
        return when {
            allergen.contains("卵") || allergen.contains("egg") -> 
                "オムライス 卵焼き エッグサンド カルボナーラ プリン カスタード 茶碗蒸し"
            allergen.contains("小麦") || allergen.contains("wheat") -> 
                "パン ラーメン パスタ うどん そば ピザ 餃子 天ぷら お好み焼き"
            allergen.contains("乳") || allergen.contains("milk") || allergen.contains("dairy") -> 
                "チーズケーキ ヨーグルト バター クリームパスタ グラタン ラテ アイスクリーム"
            allergen.contains("えび") || allergen.contains("shrimp") -> 
                "エビフライ エビチリ エビマヨ シュリンプカクテル 海老天ぷら"
            allergen.contains("かに") || allergen.contains("crab") -> 
                "カニクリームコロッケ カニ玉 カニ鍋 カニチャーハン"
            allergen.contains("そば") || allergen.contains("buckwheat") -> 
                "蕎麦 ざるそば かけそば 天ぷらそば"
            allergen.contains("落花生") || allergen.contains("peanut") -> 
                "ピーナッツバター 担々麺 ガオパオ サテー ピーナッツクッキー"
            else -> "contains $allergen allergen ingredient"
        }
    }
    
    private fun getAllergenNegativeReference(allergen: String): String {
        // Reference texts for dishes that don't contain the allergen
        return when {
            allergen.contains("卵") || allergen.contains("egg") -> 
                "サラダ ステーキ 焼き魚 刺身 野菜炒め フルーツ 味噌汁"
            allergen.contains("小麦") || allergen.contains("wheat") -> 
                "ご飯 刺身 焼き魚 サラダ ステーキ フルーツ 味噌汁"
            allergen.contains("乳") || allergen.contains("milk") || allergen.contains("dairy") -> 
                "刺身 焼き魚 ステーキ サラダ ご飯 味噌汁 フルーツジュース"
            allergen.contains("えび") || allergen.contains("shrimp") -> 
                "サーモン マグロ 鶏肉 豚肉 牛肉 野菜 豆腐"
            allergen.contains("かに") || allergen.contains("crab") -> 
                "サーモン マグロ 鶏肉 豚肉 牛肉 野菜 豆腐"
            allergen.contains("そば") || allergen.contains("buckwheat") -> 
                "うどん ラーメン パスタ ご飯 パン サラダ"
            allergen.contains("落花生") || allergen.contains("peanut") -> 
                "アーモンド カシューナッツ クルミ サラダ ステーキ"
            else -> "safe dish without $allergen"
        }
    }
    
    private fun tokenizeTextWithMask(text: String): Pair<Array<LongArray>, Array<LongArray>> {
        if (!isVocabularyLoaded) {
            Log.w(TAG, "Vocabulary not loaded, using simple tokenization")
            return simpleTokenizeWithMask(text)
        }
        
        val normalizedText = text.lowercase().trim()
        val tokens = mutableListOf<Long>()
        val attentionMask = mutableListOf<Long>()
        
        // Add CLS token
        tokens.add(vocabulary["[CLS]"] ?: 101L)
        attentionMask.add(1L)
        
        // Perform WordPiece-like tokenization
        val words = normalizedText.split(Regex("[\\s　.,、。!?！？]+")).filter { it.isNotBlank() }
        
        for (word in words) {
            if (tokens.size >= 126) break // Leave space for SEP token
            
            // Try exact match first
            val tokenId = vocabulary[word]
            if (tokenId != null) {
                tokens.add(tokenId)
                attentionMask.add(1L)
                continue
            }
            
            // Try subword tokenization (simplified)
            val subTokens = tokenizeWord(word)
            for (subToken in subTokens) {
                if (tokens.size >= 126) break
                tokens.add(subToken)
                attentionMask.add(1L)
            }
        }
        
        // Add SEP token
        tokens.add(vocabulary["[SEP]"] ?: 102L)
        attentionMask.add(1L)
        
        // Pad to fixed length (128)
        while (tokens.size < 128) {
            tokens.add(vocabulary["[PAD]"] ?: 0L)
            attentionMask.add(0L) // 0 for padding tokens
        }
        
        return Pair(arrayOf(tokens.toLongArray()), arrayOf(attentionMask.toLongArray()))
    }
    
    private fun tokenizeWord(word: String): List<Long> {
        val unkId = vocabulary["[UNK]"] ?: 100L
        
        // Try character-level tokenization for unknown words
        val tokens = mutableListOf<Long>()
        var i = 0
        
        while (i < word.length) {
            var found = false
            
            // Try longest possible subword first
            for (length in minOf(word.length - i, 10) downTo 1) {
                val subword = if (i == 0) {
                    word.substring(i, i + length)
                } else {
                    "##" + word.substring(i, i + length)
                }
                
                val tokenId = vocabulary[subword]
                if (tokenId != null) {
                    tokens.add(tokenId)
                    i += length
                    found = true
                    break
                }
            }
            
            if (!found) {
                tokens.add(unkId)
                i++
            }
        }
        
        return tokens
    }
    
    private fun simpleTokenizeWithMask(text: String): Pair<Array<LongArray>, Array<LongArray>> {
        // Fallback simple tokenization with attention mask
        Log.d(TAG, "Using simple tokenization for: $text")
        
        val tokens = mutableListOf<Long>()
        val attentionMask = mutableListOf<Long>()
        
        tokens.add(101L) // [CLS]
        attentionMask.add(1L)
        
        val words = text.lowercase().split(Regex("[\\s　.,、。!?！？]+"))
            .filter { it.isNotBlank() }
            .take(126)
        
        Log.d(TAG, "Split into ${words.size} words: $words")
        
        for (word in words) {
            val tokenId = word.hashCode().toLong().absoluteValue % 30000 + 1000
            tokens.add(tokenId)
            attentionMask.add(1L)
            Log.d(TAG, "Word '$word' -> token $tokenId")
        }
        
        tokens.add(102L) // [SEP]
        attentionMask.add(1L)
        
        Log.d(TAG, "Generated ${tokens.size} tokens before padding")
        
        while (tokens.size < 128) {
            tokens.add(0L) // [PAD]
            attentionMask.add(0L) // 0 for padding tokens
        }
        
        Log.d(TAG, "Final token count: ${tokens.size}, first 10: ${tokens.take(10)}")
        
        return Pair(arrayOf(tokens.toLongArray()), arrayOf(attentionMask.toLongArray()))
    }
    
    private fun extractProbability(results: OrtSession.Result): Float {
        return try {
            // Get the first output tensor
            val output = results[0].value
            
            Log.d(TAG, "ONNX Output type: ${output?.javaClass?.name}")
            
            when (output) {
                is Array<*> -> {
                    if (output.isNotEmpty()) {
                        val firstElement = output[0]
                        
                        when (firstElement) {
                            is FloatArray -> {
                                // This is an embedding vector, not classification logits
                                // We need to use rule-based analysis instead
                                Log.w(TAG, "Model outputs embedding (${firstElement.size} dims), not classification scores")
                                return -1.0f // Signal to use fallback
                            }
                            is Array<*> -> {
                                val innerArray = firstElement[0]
                                when (innerArray) {
                                    is FloatArray -> {
                                        // This is an embedding vector
                                        Log.w(TAG, "Model outputs embedding (${innerArray.size} dims), not classification scores")
                                        return -1.0f // Signal to use fallback
                                    }
                                    else -> {
                                        Log.w(TAG, "Unknown inner array type: ${innerArray?.javaClass?.name}")
                                        return -1.0f
                                    }
                                }
                            }
                            is Float -> {
                                Log.d(TAG, "Single float value: $firstElement")
                                firstElement
                            }
                            else -> {
                                Log.w(TAG, "Unknown first element type: ${firstElement?.javaClass?.name}")
                                return -1.0f
                            }
                        }
                    } else {
                        Log.w(TAG, "Empty array output")
                        return -1.0f
                    }
                }
                is FloatArray -> {
                    // Embedding vector
                    Log.w(TAG, "Model outputs embedding (${output.size} dims), not classification scores")
                    return -1.0f
                }
                else -> {
                    Log.w(TAG, "Unknown output type: ${output?.javaClass?.name}")
                    return -1.0f
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to extract probability from ONNX output", e)
            return -1.0f
        }
    }
    
    private fun analyzeFallback(
        dishName: String,
        ingredients: String,
        targetAllergen: String
    ): String {
        // Enhanced rule-based fallback with better keyword matching
        val allergenKeywords = mapOf(
            "卵" to listOf("卵", "egg", "eggs", "たまご", "玉子", "鶏卵", "エッグ", "yolk", "omelet", "オムライス"),
            "乳" to listOf("乳", "milk", "牛乳", "ミルク", "チーズ", "cheese", "バター", "butter", "ヨーグルト", "cream"),
            "小麦" to listOf("小麦", "wheat", "flour", "パン", "bread", "麺", "noodle", "pasta", "うどん"),
            "そば" to listOf("そば", "蕎麦", "soba", "buckwheat"),
            "落花生" to listOf("落花生", "peanut", "peanuts", "ピーナッツ"),
            "えび" to listOf("えび", "海老", "エビ", "shrimp", "prawn"),
            "かに" to listOf("かに", "蟹", "カニ", "crab")
        )
        
        val keywords = allergenKeywords[targetAllergen] ?: emptyList()
        val normalizedDish = dishName.lowercase()
        val normalizedIngredients = ingredients.lowercase()
        
        val matchedKeywords = keywords.filter { keyword ->
            normalizedDish.contains(keyword.lowercase()) || 
            normalizedIngredients.contains(keyword.lowercase())
        }
        
        val containsAllergen = matchedKeywords.isNotEmpty()
        val confidence = when {
            matchedKeywords.size >= 2 -> "high"
            matchedKeywords.size == 1 -> "medium"
            else -> "low"
        }
        
        val reasoning = if (containsAllergen) {
            "Rule-based analysis found keywords: ${matchedKeywords.joinToString(", ")}"
        } else {
            "No allergen-related keywords detected in dish name or ingredients"
        }
        
        return """
        {
            "contains_allergen": $containsAllergen,
            "confidence": "$confidence",
            "matched_keywords": [${matchedKeywords.joinToString(",") { "\"$it\"" }}],
            "reasoning": "$reasoning",
            "recommendation": "${if (containsAllergen) "May contain $targetAllergen" else "Appears safe for $targetAllergen"}",
            "analysis_method": "rule_based_fallback"
        }
        """.trimIndent()
    }
    
    suspend fun generateDishDescription(
        dishName: String,
        language: String = "japanese"
    ): String = withContext(Dispatchers.Default) {
        
        if (!isModelLoaded) {
            Log.w(TAG, "ONNX model not loaded, using fallback description generation")
            return@withContext generateFallbackDescription(dishName, language)
        }
        
        try {
            Log.d(TAG, "Generating description for: '$dishName' in $language")
            
            // Get embedding for the dish
            val dishEmbedding = getEmbedding(dishName)
            
            // Get similarity to known dish categories
            val categories = getDishCategories()
            var bestCategory = "料理"
            var bestSimilarity = 0f
            
            for ((category, examples) in categories) {
                val categoryEmbedding = getEmbedding(examples)
                val similarity = cosineSimilarity(dishEmbedding, categoryEmbedding)
                if (similarity > bestSimilarity) {
                    bestSimilarity = similarity
                    bestCategory = category
                }
            }
            
            Log.d(TAG, "Best category: $bestCategory (similarity: $bestSimilarity)")
            
            // Generate description based on category and similarity
            val description = generateDescriptionByCategory(dishName, bestCategory, language)
            
            """
            {
                "description": "$description",
                "category": "$bestCategory",
                "confidence": "${if (bestSimilarity > 0.5) "high" else if (bestSimilarity > 0.3) "medium" else "low"}",
                "similarity_score": $bestSimilarity,
                "language": "$language",
                "generation_method": "embedding_based"
            }
            """.trimIndent()
            
        } catch (e: Exception) {
            Log.e(TAG, "ONNX description generation failed, using fallback", e)
            val fallbackDescription = generateFallbackDescription(dishName, language)
            """
            {
                "description": "$fallbackDescription",
                "category": "unknown",
                "confidence": "fallback",
                "similarity_score": 0.0,
                "language": "$language",
                "generation_method": "fallback"
            }
            """.trimIndent()
        }
    }
    
    private fun getDishCategories(): Map<String, String> {
        return mapOf(
            "パスタ・麺類" to "スパゲッティ ラーメン うどん そば パスタ 焼きそば",
            "肉料理" to "ステーキ ハンバーグ 焼き肉 唐揚げ とんかつ 鶏肉 豚肉 牛肉",
            "魚料理" to "刺身 焼き魚 寿司 サーモン マグロ 天ぷら 魚フライ",
            "ご飯・丼物" to "チャーハン 親子丼 牛丼 カツ丼 オムライス 寿司 おにぎり",
            "スープ・汁物" to "味噌汁 スープ ラーメン うどん カレー シチュー",
            "揚げ物" to "天ぷら とんかつ 唐揚げ フライ コロッケ 春巻き",
            "サラダ・野菜" to "サラダ 野菜炒め 煮物 漬物 おひたし",
            "デザート" to "ケーキ プリン アイスクリーム 和菓子 フルーツ",
            "洋食" to "ハンバーグ オムライス グラタン ピザ パン サンドイッチ",
            "和食" to "刺身 寿司 天ぷら 煮物 焼き魚 味噌汁",
            "中華" to "チャーハン 餃子 麻婆豆腐 酢豚 春巻き ラーメン"
        )
    }
    
    private fun generateDescriptionByCategory(
        dishName: String,
        category: String,
        language: String
    ): String {
        return when (language.lowercase()) {
            "english" -> generateEnglishDescription(dishName, category)
            else -> generateJapaneseDescription(dishName, category)
        }
    }
    
    private fun generateJapaneseDescription(dishName: String, category: String): String {
        val baseDescriptions = mapOf(
            "パスタ・麺類" to "小麦粉を主原料とした麺料理で、様々なソースと組み合わせて楽しまれます。",
            "肉料理" to "タンパク質豊富な肉を使用した料理で、焼く、煮る、揚げるなど様々な調理法があります。",
            "魚料理" to "新鮮な魚を使用した料理で、刺身、焼き魚、煮魚など多様な調理法で提供されます。",
            "ご飯・丼物" to "日本人の主食である米を使った料理で、様々な具材と組み合わせて一品料理として楽しまれます。",
            "スープ・汁物" to "野菜や肉、魚介などの旨味を抽出した温かい料理で、栄養価が高く体を温めます。",
            "揚げ物" to "油で揚げることで外はサクサク、中はジューシーに仕上げた料理です。",
            "サラダ・野菜" to "新鮮な野菜を使用した料理で、ビタミンや食物繊維が豊富に含まれています。",
            "デザート" to "食事の最後に楽しむ甘い料理で、様々な食材を使って作られます。",
            "洋食" to "西洋風の調理法で作られた料理で、日本でも親しまれている家庭的な味わいです。",
            "和食" to "日本の伝統的な調理法で作られた料理で、季節の食材を活かした繊細な味わいが特徴です。",
            "中華" to "中国の調理法をベースとした料理で、香辛料や調味料を効かせた濃厚な味わいが特徴です。"
        )
        
        val baseDescription = baseDescriptions[category] ?: "様々な食材を使用して作られた料理です。"
        
        // Add dish-specific details
        val specificDetails = when {
            dishName.contains("カレー") -> "スパイスの効いた香り豊かな煮込み料理です。"
            dishName.contains("ラーメン") -> "麺とスープの組み合わせが絶妙な日本の国民食です。"
            dishName.contains("寿司") || dishName.contains("刺身") -> "新鮮な魚介類の旨味を生で味わう日本料理の代表です。"
            dishName.contains("天ぷら") -> "軽やかな衣で包んで揚げた、日本の代表的な料理です。"
            dishName.contains("ステーキ") -> "肉の旨味を存分に楽しめる焼き料理です。"
            dishName.contains("パスタ") -> "イタリア発祥の麺料理で、様々なソースとの組み合わせが楽しめます。"
            else -> ""
        }
        
        return if (specificDetails.isNotEmpty()) {
            "$specificDetails $baseDescription"
        } else {
            "$dishName は$baseDescription"
        }
    }
    
    private fun generateEnglishDescription(dishName: String, category: String): String {
        val baseDescriptions = mapOf(
            "パスタ・麺類" to "A noodle dish made primarily from wheat flour, enjoyed with various sauces.",
            "肉料理" to "A protein-rich meat dish prepared using various cooking methods such as grilling, boiling, or frying.",
            "魚料理" to "A dish made with fresh fish, prepared in various ways including raw, grilled, or boiled.",
            "ご飯・丼物" to "A rice-based dish that serves as a staple food, combined with various ingredients.",
            "スープ・汁物" to "A warm dish that extracts umami from vegetables, meat, or seafood, highly nutritious and warming.",
            "揚げ物" to "A dish prepared by deep-frying, creating a crispy exterior and juicy interior.",
            "サラダ・野菜" to "A dish made with fresh vegetables, rich in vitamins and dietary fiber.",
            "デザート" to "A sweet dish enjoyed at the end of a meal, made with various ingredients.",
            "洋食" to "A Western-style dish that has become popular in Japan with homely flavors.",
            "和食" to "A traditional Japanese dish characterized by delicate flavors using seasonal ingredients.",
            "中華" to "A dish based on Chinese cooking methods, characterized by rich flavors with spices and seasonings."
        )
        
        val baseDescription = baseDescriptions[category] ?: "A dish made with various ingredients."
        
        return "$dishName is $baseDescription"
    }
    
    private fun generateFallbackDescription(dishName: String, language: String): String {
        return when (language.lowercase()) {
            "english" -> "$dishName is a popular dish enjoyed in various settings. It combines fresh ingredients with traditional cooking methods to create a flavorful and satisfying meal."
            else -> "$dishName は人気の料理で、新鮮な食材と伝統的な調理法を組み合わせて作られる美味しい一品です。栄養バランスも考慮された、多くの人に愛される料理です。"
        }
    }

    fun cleanup() {
        try {
            if (isModelLoaded && ::session.isInitialized) {
                session.close()
            }
        } catch (e: Exception) {
            Log.w(TAG, "Error during cleanup", e)
        }
    }
}