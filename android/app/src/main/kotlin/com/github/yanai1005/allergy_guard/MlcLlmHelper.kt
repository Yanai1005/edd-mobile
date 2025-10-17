package com.github.yanai1005.allergy_guard

import android.content.Context
import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/**
 * ルールベースアレルギー判定ヘルパークラス
 * MLC LLMの代わりにシンプルなキーワードマッチングを使用
 */
class MlcLlmHelper(
    private val context: Context,
    private val modelName: String
) {
    
    companion object {
        private const val TAG = "MlcLlmHelper"
        
        // アレルギー物質とその一般的な別名・関連キーワードのマッピング
        private val ALLERGEN_KEYWORDS = mapOf(
            "小麦" to listOf("wheat", "flour", "コムギ", "麦", "小麦粉", "グルテン", "gluten", "bread", "パン"),
            "卵" to listOf("egg", "たまご", "玉子", "エッグ", "卵白", "卵黄", "マヨネーズ", "mayonnaise"),
            "乳" to listOf("milk", "dairy", "ミルク", "牛乳", "乳製品", "チーズ", "バター", "ヨーグルト", "cheese", "butter", "yogurt", "cream", "クリーム"),
            "そば" to listOf("buckwheat", "そば粉", "蕎麦", "ソバ"),
            "落花生" to listOf("peanut", "ピーナッツ", "らっかせい", "ピーナッツバター"),
            "えび" to listOf("shrimp", "prawn", "エビ", "海老", "シュリンプ"),
            "かに" to listOf("crab", "カニ", "蟹", "クラブ"),
            "大豆" to listOf("soy", "soybean", "ソイ", "だいず", "豆乳", "tofu", "豆腐", "味噌", "miso", "醤油", "soy sauce")
        )
        
        // 料理名から推定されるアレルギー物質
        private val DISH_ALLERGEN_PATTERNS = mapOf(
            "パスタ" to listOf("小麦"),
            "ラーメン" to listOf("小麦"),
            "うどん" to listOf("小麦"),
            "そば" to listOf("そば", "小麦"),
            "パン" to listOf("小麦", "卵", "乳"),
            "ケーキ" to listOf("小麦", "卵", "乳"),
            "ピザ" to listOf("小麦", "乳"),
            "オムレツ" to listOf("卵", "乳"),
            "チーズ" to listOf("乳"),
            "エビフライ" to listOf("えび", "小麦", "卵"),
            "天ぷら" to listOf("小麦", "卵"),
            "カレー" to listOf("小麦"),
            "味噌汁" to listOf("大豆"),
            "豆腐" to listOf("大豆")
        )
    }
    
    /**
     * モデルをロード（ダミー実装）
     */
    suspend fun loadModel() = withContext(Dispatchers.IO) {
        try {
            Log.d(TAG, "Initializing rule-based allergen detection system...")
            // 初期化の遅延をシミュレート
            delay(500)
            Log.d(TAG, "Rule-based system initialized successfully")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to initialize: ${e.message}", e)
            throw e
        }
    }
    
    /**
     * アレルギー判定を実行
     */
    suspend fun generateText(
        prompt: String,
        maxTokens: Int = 200,
        temperature: Float = 0.3f
    ): String = withContext(Dispatchers.IO) {
        try {
            Log.d(TAG, "Analyzing allergen risk...")
            
            // プロンプトから料理名、原材料、アレルギー物質を抽出
            val dishName = extractDishName(prompt)
            val ingredients = extractIngredients(prompt)
            val targetAllergen = extractTargetAllergen(prompt)
            
            Log.d(TAG, "Dish: $dishName, Ingredients: $ingredients, Target: $targetAllergen")
            
            // アレルギー判定を実行
            val result = analyzeAllergenRisk(dishName, ingredients, targetAllergen)
            
            // 処理時間をシミュレート
            delay(300)
            
            Log.d(TAG, "Analysis result: $result")
            return@withContext result
            
        } catch (e: Exception) {
            Log.e(TAG, "Failed to analyze: ${e.message}", e)
            return@withContext """
                {
                    "contains_allergen": false,
                    "confidence": "low",
                    "reasoning": "解析中にエラーが発生しました",
                    "recommendation": "原材料表示を直接ご確認いただくことをお勧めします"
                }
            """.trimIndent()
        }
    }
    
    /**
     * プロンプトから料理名を抽出
     */
    private fun extractDishName(prompt: String): String {
        val regex = "【料理名】\\s*(.+?)\\s*【".toRegex()
        return regex.find(prompt)?.groupValues?.get(1)?.trim() ?: ""
    }
    
    /**
     * プロンプトから原材料を抽出
     */
    private fun extractIngredients(prompt: String): String {
        val regex = "【原材料】\\s*(.+?)\\s*【".toRegex()
        return regex.find(prompt)?.groupValues?.get(1)?.trim() ?: ""
    }
    
    /**
     * プロンプトから確認対象のアレルギー物質を抽出
     */
    private fun extractTargetAllergen(prompt: String): String {
        val regex = "【確認するアレルギー物質】\\s*(.+?)".toRegex()
        return regex.find(prompt)?.groupValues?.get(1)?.trim() ?: ""
    }
    
    /**
     * アレルギーリスクを分析
     */
    private fun analyzeAllergenRisk(
        dishName: String,
        ingredients: String,
        targetAllergen: String
    ): String {
        // 入力テキストを小文字に変換して検索
        val searchText = "$dishName $ingredients".lowercase()
        
        // ターゲットアレルギー物質のキーワードリストを取得
        val keywords = ALLERGEN_KEYWORDS[targetAllergen] ?: emptyList()
        
        // キーワードマッチング
        var containsAllergen = false
        var confidence = "low"
        val foundKeywords = mutableListOf<String>()
        
        // 原材料からの直接マッチング
        for (keyword in keywords) {
            if (searchText.contains(keyword.lowercase())) {
                containsAllergen = true
                confidence = "high"
                foundKeywords.add(keyword)
            }
        }
        
        // 料理名からの推定
        if (!containsAllergen) {
            for ((pattern, allergens) in DISH_ALLERGEN_PATTERNS) {
                if (dishName.contains(pattern, ignoreCase = true) && allergens.contains(targetAllergen)) {
                    containsAllergen = true
                    confidence = "medium"
                    foundKeywords.add("料理パターン: $pattern")
                }
            }
        }
        
        // 結果の生成
        val reasoning = if (containsAllergen) {
            if (foundKeywords.isNotEmpty()) {
                "以下のキーワードが検出されました: ${foundKeywords.joinToString(", ")}"
            } else {
                "料理の種類から${targetAllergen}が含まれる可能性があります"
            }
        } else {
            "原材料表示および料理名から${targetAllergen}に関連するキーワードは検出されませんでした"
        }
        
        val recommendation = if (containsAllergen) {
            when (confidence) {
                "high" -> "この料理には${targetAllergen}が含まれている可能性が高いです。摂取をお控えください。"
                "medium" -> "この料理には${targetAllergen}が含まれている可能性があります。原材料表示を詳しく確認することをお勧めします。"
                else -> "アレルギー物質が含まれている可能性があります。専門家にご相談ください。"
            }
        } else {
            "原材料表示からは${targetAllergen}は検出されませんでしたが、製造工程での混入の可能性もあります。気になる場合は製造元に確認することをお勧めします。"
        }
        
        return """
            {
                "contains_allergen": $containsAllergen,
                "confidence": "$confidence",
                "reasoning": "$reasoning",
                "recommendation": "$recommendation"
            }
        """.trimIndent()
    }
    
    /**
     * リソースのクリーンアップ
     */
    fun cleanup() {
        Log.d(TAG, "Cleaning up rule-based system...")
        // ルールベースシステムはクリーンアップ不要
    }
}
