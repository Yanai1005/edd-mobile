import 'dart:async';
import 'package:flutter/services.dart';

/// ローカルLLMを使用したアレルギー判定サービス
/// Qwen3モデルとMLC LLMランタイムを使用してオンデバイスで推論を実行
class LocalLlmService {
  static const platform = MethodChannel('com.github.yanai1005.allergy_guard/mlc_llm');
  
  bool _isInitialized = false;
  bool _isModelLoaded = false;
  
  /// LLMエンジンの初期化状態
  bool get isInitialized => _isInitialized;
  
  /// モデルのロード状態
  bool get isModelLoaded => _isModelLoaded;
  
  /// MLC LLMエンジンを初期化
  /// 
  /// [modelPath] モデルファイルのパス（デフォルトはassets内のQwen3モデル）
  /// Returns: 初期化が成功した場合true
  Future<bool> initialize({String? modelPath}) async {
    if (_isInitialized) {
      return true;
    }
    
    try {
      final result = await platform.invokeMethod('initialize', {
        'modelPath': modelPath ?? 'qwen2.5-0.5b-instruct-q4f16_1-MLC',
      });
      
      _isInitialized = result == true;
      return _isInitialized;
    } on PlatformException catch (e) {
      print('Failed to initialize MLC LLM: ${e.message}');
      print('Error code: ${e.code}');
      print('Error details: ${e.details}');
      return false;
    } catch (e) {
      print('Unexpected error during MLC LLM initialization: $e');
      return false;
    }
  }
  
  /// モデルをロード
  /// 
  /// Returns: ロードが成功した場合true
  Future<bool> loadModel() async {
    if (!_isInitialized) {
      print('MLC LLM is not initialized. Call initialize() first.');
      return false;
    }
    
    if (_isModelLoaded) {
      return true;
    }
    
    try {
      final result = await platform.invokeMethod('loadModel');
      _isModelLoaded = result == true;
      return _isModelLoaded;
    } on PlatformException catch (e) {
      print('Failed to load model: ${e.message}');
      print('Error code: ${e.code}');
      print('Error details: ${e.details}');
      return false;
    } catch (e) {
      print('Unexpected error during model loading: $e');
      return false;
    }
  }
  
  /// 料理名と原材料リストからアレルギー物質を判定
  /// 
  /// [dishName] 料理名
  /// [ingredients] 原材料リスト（オプション）
  /// [userAllergies] ユーザーが登録しているアレルギーリスト
  /// Returns: 検出されたアレルギー物質のリスト
  Future<List<String>> detectAllergensWithLlm({
    required String dishName,
    String? ingredients,
    required List<String> userAllergies,
  }) async {
    if (!_isModelLoaded) {
      print('Model is not loaded. Call loadModel() first.');
      return [];
    }
    
    if (userAllergies.isEmpty) {
      return [];
    }
    
    try {
      // プロンプトを構築
      final prompt = _buildAllergyDetectionPrompt(
        dishName: dishName,
        ingredients: ingredients,
        userAllergies: userAllergies,
      );
      
      // LLMに推論を依頼
      final response = await platform.invokeMethod('generate', {
        'prompt': prompt,
        'maxTokens': 200,
        'temperature': 0.3, // 低めの温度で確実性を重視
      });
      
      if (response == null || response.isEmpty) {
        return [];
      }
      
      // レスポンスをパースしてアレルギー物質を抽出
      return _parseAllergyDetectionResponse(response, userAllergies);
    } on PlatformException catch (e) {
      print('Failed to detect allergens with LLM: ${e.message}');
      return [];
    }
  }
  
  /// アレルギー検出用のプロンプトを構築
  String _buildAllergyDetectionPrompt({
    required String dishName,
    String? ingredients,
    required List<String> userAllergies,
  }) {
    final allergyList = userAllergies.join(', ');
    
    final prompt = StringBuffer();
    prompt.writeln('あなたは食品アレルギーの専門家です。以下の料理について、指定されたアレルギー物質が含まれている可能性を判定してください。');
    prompt.writeln('');
    prompt.writeln('【料理名】');
    prompt.writeln(dishName);
    
    if (ingredients != null && ingredients.isNotEmpty) {
      prompt.writeln('');
      prompt.writeln('【原材料】');
      prompt.writeln(ingredients);
    }
    
    prompt.writeln('');
    prompt.writeln('【確認するアレルギー物質】');
    prompt.writeln(allergyList);
    prompt.writeln('');
    prompt.writeln('上記のアレルギー物質の中で、この料理に含まれている可能性が高いものをカンマ区切りで列挙してください。');
    prompt.writeln('含まれている可能性が低い場合は「なし」と回答してください。');
    prompt.writeln('');
    prompt.writeln('回答:');
    
    return prompt.toString();
  }
  
  /// LLMのレスポンスをパースしてアレルギー物質を抽出
  List<String> _parseAllergyDetectionResponse(
    String response,
    List<String> userAllergies,
  ) {
    final detected = <String>[];
    final lowerResponse = response.toLowerCase();
    
    // 「なし」や「含まれていない」などの否定的な回答をチェック
    if (lowerResponse.contains('なし') ||
        lowerResponse.contains('含まれていない') ||
        lowerResponse.contains('該当なし') ||
        lowerResponse.contains('none')) {
      return [];
    }
    
    // ユーザーのアレルギーリストの中で、レスポンスに含まれているものを抽出
    for (final allergy in userAllergies) {
      if (response.contains(allergy)) {
        detected.add(allergy);
      }
    }
    
    return detected;
  }
  
  /// 料理の詳細説明を生成（オプション機能）
  /// 
  /// [dishName] 料理名
  /// [language] 説明する言語（デフォルト: 日本語）
  /// Returns: 料理の説明文
  Future<String> generateDishDescription({
    required String dishName,
    String language = '日本語',
  }) async {
    if (!_isModelLoaded) {
      return '';
    }
    
    try {
      final prompt = '''
料理名: $dishName

この料理について、一般的な材料や調理方法を$languageで簡潔に説明してください。
''';
      
      final response = await platform.invokeMethod('generate', {
        'prompt': prompt,
        'maxTokens': 300,
        'temperature': 0.7,
      });
      
      return response ?? '';
    } on PlatformException catch (e) {
      print('Failed to generate description: ${e.message}');
      return '';
    }
  }
  
  /// リソースを解放
  Future<void> dispose() async {
    if (!_isInitialized) {
      return;
    }
    
    try {
      await platform.invokeMethod('dispose');
      _isInitialized = false;
      _isModelLoaded = false;
    } on PlatformException catch (e) {
      print('Failed to dispose MLC LLM: ${e.message}');
    }
  }
  
  /// モデルのダウンロード状況を確認
  /// 
  /// Returns: ダウンロード済みの場合true
  Future<bool> isModelDownloaded() async {
    try {
      final result = await platform.invokeMethod('isModelDownloaded');
      return result == true;
    } on PlatformException catch (e) {
      print('Failed to check model status: ${e.message}');
      return false;
    }
  }
  
  /// モデルをダウンロード
  /// 
  /// [progressCallback] ダウンロード進捗のコールバック（0.0-1.0）
  /// Returns: ダウンロードが成功した場合true
  Future<bool> downloadModel({
    Function(double progress)? progressCallback,
  }) async {
    try {
      // プログレスコールバックを設定
      if (progressCallback != null) {
        platform.setMethodCallHandler((call) async {
          if (call.method == 'onDownloadProgress') {
            final progress = call.arguments as double;
            progressCallback(progress);
          }
        });
      }
      
      final result = await platform.invokeMethod('downloadModel');
      return result == true;
    } on PlatformException catch (e) {
      print('Failed to download model: ${e.message}');
      return false;
    } finally {
      platform.setMethodCallHandler(null);
    }
  }
}
