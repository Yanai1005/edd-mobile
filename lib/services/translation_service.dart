import 'package:translator/translator.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

class TranslationService {
  final GoogleTranslator _translator = GoogleTranslator();
  static OnDeviceTranslator? _onDeviceTranslator;
  
  static const String _useOfflineKey = 'use_offline_translation';
  static const String _isModelDownloadedKey = 'translation_model_downloaded';
  
  // オフライン翻訳設定を保存
  Future<void> saveUseOfflineSetting(bool useOffline) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useOfflineKey, useOffline);
  }
  
  // オフライン翻訳設定を読み込み
  Future<bool> loadUseOfflineSetting() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useOfflineKey) ?? false;
  }
  
  // モデルダウンロード状況を保存
  Future<void> _saveModelDownloadStatus(bool isDownloaded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isModelDownloadedKey, isDownloaded);
  }
  
  // モデルダウンロード状況を確認
  Future<bool> isOfflineModelDownloaded() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_isModelDownloadedKey) ?? false;
  }
  
  // オフライン翻訳を初期化
  Future<bool> initializeOfflineTranslation() async {
    try {
      debugPrint('Initializing offline translation...');
      
      if (_onDeviceTranslator != null) {
        debugPrint('Translator already initialized');
        return true;
      }
      
      debugPrint('Creating OnDeviceTranslator...');
      
      // 複数の言語から日本語への翻訳をサポート
      _onDeviceTranslator = OnDeviceTranslator(
        sourceLanguage: TranslateLanguage.english, // デフォルトは英語
        targetLanguage: TranslateLanguage.japanese,
      );
      
      debugPrint('OnDeviceTranslator created successfully');
      return true;
    } catch (e) {
      debugPrint('Failed to initialize offline translation: $e');
      debugPrint('Error type: ${e.runtimeType}');
      debugPrint('Stack trace: ${StackTrace.current}');
      return false;
    }
  }
  
  // 翻訳モデルをダウンロード
  Future<bool> downloadTranslationModel({
    Function(double progress)? progressCallback,
  }) async {
    try {
      debugPrint('Starting translation model download...');
      
      // 既にダウンロード済みかチェック
      final isAlreadyDownloaded = await isOfflineModelDownloaded();
      if (isAlreadyDownloaded) {
        debugPrint('Model already downloaded');
        return true;
      }
      
      final modelManager = OnDeviceTranslatorModelManager();
      
      // 利用可能なモデルを確認
      debugPrint('Checking if model is already downloaded...');
      final isModelAvailable = await modelManager.isModelDownloaded(TranslateLanguage.english.bcpCode);
      
      if (isModelAvailable) {
        debugPrint('Model is already available on device');
        await _saveModelDownloadStatus(true);
        await initializeOfflineTranslation();
        return true;
      }
      
      // 英語→日本語モデルをダウンロード
      debugPrint('Downloading English to Japanese model...');
      
      // タイムアウト付きでダウンロード実行
      final isDownloaded = await Future.any([
        modelManager.downloadModel(TranslateLanguage.english.bcpCode),
        Future.delayed(const Duration(seconds: 30), () => false), // 30秒タイムアウト
      ]);
      
      debugPrint('Download result: $isDownloaded');
      
      if (isDownloaded) {
        await _saveModelDownloadStatus(true);
        debugPrint('Model download status saved');
        
        // 初期化を試行
        final initSuccess = await initializeOfflineTranslation();
        debugPrint('Initialization result: $initSuccess');
        return initSuccess;
      }
      
      return false;
    } catch (e) {
      debugPrint('Failed to download translation model: $e');
      debugPrint('Error type: ${e.runtimeType}');
      debugPrint('Stack trace: ${StackTrace.current}');
      return false;
    }
  }
  
  // オフライン翻訳で言語を自動検出して翻訳
  Future<String> _translateWithOffline(String text) async {
    if (_onDeviceTranslator == null) {
      await initializeOfflineTranslation();
    }
    
    if (_onDeviceTranslator == null) {
      throw Exception('Offline translator not initialized');
    }
    
    try {
      return await _onDeviceTranslator!.translateText(text);
    } catch (e) {
      debugPrint('Offline translation failed: $e');
      rethrow;
    }
  }

  // テキストを日本語に翻訳
  Future<String> translateToJapanese(String text) async {
    if (text.isEmpty) return '';

    // 空白のみの場合もスキップ
    if (text.trim().isEmpty) return text;

    // オフライン翻訳設定を確認
    final useOffline = await loadUseOfflineSetting();
    
    if (useOffline) {
      try {
        final offlineResult = await _translateWithOffline(text);
        if (offlineResult.isNotEmpty && offlineResult != text) {
          return offlineResult;
        }
      } catch (e) {
        debugPrint('Offline translation failed, falling back to online: $e');
        // オフライン翻訳が失敗した場合はオンライン翻訳にフォールバック
      }
    }

    // オンライン翻訳（Google Translate API）
    try {
      final translation = await _translator.translate(
        text,
        to: 'ja',
      );

      // 翻訳結果が空でないことを確認
      final result = translation.text.trim();
      return result.isEmpty ? text : result;
    } catch (e) {
      debugPrint('Translation error: $e');
      // 翻訳失敗時は元のテキストを返す
      return text;
    }
  }

  // 複数行のテキストを翻訳
  Future<Map<String, String>> translateLines(String text) async {
    final lines = text.split('\n').where((line) => line.trim().isNotEmpty);
    final translations = <String, String>{};

    for (final line in lines) {
      try {
        final translated = await translateToJapanese(line);
        translations[line] = translated;
      } catch (e) {
        translations[line] = line; // 翻訳失敗時は元のテキストを使用
      }
    }

    return translations;
  }

  // 単一のテキストを翻訳（エイリアス）
  Future<String> translate(String text) => translateToJapanese(text);
  
  // リソースを解放
  Future<void> dispose() async {
    try {
      await _onDeviceTranslator?.close();
      _onDeviceTranslator = null;
    } catch (e) {
      debugPrint('Failed to dispose translator: $e');
    }
  }
  
  // 翻訳モデルを削除
  Future<bool> deleteTranslationModel() async {
    try {
      debugPrint('Deleting translation model...');
      
      final modelManager = OnDeviceTranslatorModelManager();
      final isDeleted = await modelManager.deleteModel(TranslateLanguage.english.bcpCode);
      
      debugPrint('Model deletion result: $isDeleted');
      
      if (isDeleted) {
        await _saveModelDownloadStatus(false);
        await dispose();
        debugPrint('Model deletion completed');
      }
      
      return isDeleted;
    } catch (e) {
      debugPrint('Failed to delete translation model: $e');
      debugPrint('Error type: ${e.runtimeType}');
      return false;
    }
  }
  
  // 利用可能な翻訳言語を取得
  List<String> getSupportedLanguages() {
    return [
      'English',
      'Spanish', 
      'French',
      'German',
      'Italian',
      'Portuguese',
      'Chinese',
      'Korean',
    ];
  }
}
