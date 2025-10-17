import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/menu_item.dart';
import '../models/text_block.dart';
import '../services/camera_service.dart';
import '../services/ocr_service.dart';
import '../services/translation_service.dart';
import '../services/allergy_service.dart';

class MenuScanState {
  final File? scannedImage;
  final String recognizedText;
  final List<MenuItem> menuItems;
  final List<TextBlock> textBlocks;
  final List<String> userAllergies;
  final bool isLoading;
  final String? errorMessage;
  final double progress;
  final String progressMessage;

  const MenuScanState({
    this.scannedImage,
    this.recognizedText = '',
    this.menuItems = const [],
    this.textBlocks = const [],
    this.userAllergies = const [],
    this.isLoading = false,
    this.errorMessage,
    this.progress = 0.0,
    this.progressMessage = '',
  });

  MenuScanState copyWith({
    File? scannedImage,
    String? recognizedText,
    List<MenuItem>? menuItems,
    List<TextBlock>? textBlocks,
    List<String>? userAllergies,
    bool? isLoading,
    String? errorMessage,
    double? progress,
    String? progressMessage,
  }) {
    return MenuScanState(
      scannedImage: scannedImage ?? this.scannedImage,
      recognizedText: recognizedText ?? this.recognizedText,
      menuItems: menuItems ?? this.menuItems,
      textBlocks: textBlocks ?? this.textBlocks,
      userAllergies: userAllergies ?? this.userAllergies,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage ?? this.errorMessage,
      progress: progress ?? this.progress,
      progressMessage: progressMessage ?? this.progressMessage,
    );
  }
}

class MenuScanNotifier extends StateNotifier<MenuScanState> {
  final CameraService _cameraService = CameraService();
  final OcrService _ocrService = OcrService();
  final TranslationService _translationService = TranslationService();
  final AllergyService _allergyService = AllergyService();

  MenuScanNotifier() : super(const MenuScanState()) {
    _loadUserAllergies();
  }

  // プログレス更新用のヘルパーメソッド
  void _updateProgress(double progress, String message) {
    state = state.copyWith(
      progress: progress,
      progressMessage: message,
    );
  }

  // ユーザーのアレルギー情報を読み込み
  Future<void> _loadUserAllergies() async {
    final allergies = await _allergyService.loadUserAllergies();
    state = state.copyWith(userAllergies: allergies);
  }

  // ユーザーのアレルギー情報を更新
  Future<void> updateUserAllergies(List<String> allergies) async {
    state = state.copyWith(userAllergies: allergies);
    await _allergyService.saveUserAllergies(allergies);

    // 既存のメニューアイテムを再チェック
    if (state.menuItems.isNotEmpty) {
      _recheckMenuItems();
    }
  }

  // カメラで撮影
  Future<void> takePicture() async {
    try {
      state = state.copyWith(
        isLoading: true,
        errorMessage: null,
        progress: 0.0,
        progressMessage: 'カメラを起動中...',
      );

      final image = await _cameraService.takePicture();
      if (image != null) {
        state = state.copyWith(scannedImage: image);
        await _processImage();
      }
    } catch (e) {
      state = state.copyWith(errorMessage: '撮影に失敗しました: $e');
    } finally {
      state = state.copyWith(
        isLoading: false,
        progress: 0.0,
        progressMessage: '',
      );
    }
  }

  // ギャラリーから選択
  Future<void> pickFromGallery() async {
    try {
      state = state.copyWith(
        isLoading: true,
        errorMessage: null,
        progress: 0.0,
        progressMessage: 'ギャラリーを開いています...',
      );

      final image = await _cameraService.pickFromGallery();
      if (image != null) {
        state = state.copyWith(scannedImage: image);
        await _processImage();
      }
    } catch (e) {
      state = state.copyWith(errorMessage: '画像の選択に失敗しました: $e');
    } finally {
      state = state.copyWith(
        isLoading: false,
        progress: 0.0,
        progressMessage: '',
      );
    }
  }

  // 画像を処理（OCR → 翻訳 → アレルギーチェック）
  Future<void> _processImage() async {
    if (state.scannedImage == null) return;

    try {
      state = state.copyWith(isLoading: true, errorMessage: null);

      // 0. 初期化処理 (10%)
      _updateProgress(0.1, '処理を開始しています...');

      // ローカルLLM設定を読み込み
      final useLlm = await _allergyService.loadUseLlmSetting();

      // LLMを使用する場合は初期化
      if (useLlm && !_allergyService.llmService.isModelLoaded) {
        _updateProgress(0.15, 'AI モデルを初期化中...');
        await _allergyService.initializeLlm();
      }

      // オフライン翻訳の初期化チェック
      final useOfflineTranslation = await _translationService.loadUseOfflineSetting();
      if (useOfflineTranslation) {
        final isModelDownloaded = await _translationService.isOfflineModelDownloaded();
        if (isModelDownloaded) {
          _updateProgress(0.2, 'オフライン翻訳を初期化中...');
          await _translationService.initializeOfflineTranslation();
        }
      }

      // 1. OCRでテキストと位置情報を認識 (30%)
      _updateProgress(0.3, '文字を認識中...');
      final textBlocks =
          await _ocrService.recognizeTextWithPosition(state.scannedImage!);

      if (textBlocks.isEmpty) {
        state = state.copyWith(errorMessage: 'テキストを認識できませんでした');
        return;
      }

      // 認識されたテキストを結合
      final recognizedText = textBlocks.map((block) => block.text).join('\n');

      // 2. 各テキストブロックを翻訳してアレルギーチェック
      _updateProgress(0.4, '翻訳とアレルギーチェックを実行中...');
      final updatedBlocks = <TextBlock>[];
      final menuItems = <MenuItem>[];

      final totalBlocks = textBlocks.length;
      final progressStep = 0.5 / totalBlocks; // 40% - 90% の範囲を分割

      for (int i = 0; i < textBlocks.length; i++) {
        final block = textBlocks[i];
        final currentProgress = 0.4 + (i * progressStep);

        _updateProgress(
          currentProgress,
          '解析中... (${i + 1}/$totalBlocks)',
        );

        // 翻訳（失敗時は元のテキストを使用）
        String translated;
        try {
          translated = await _translationService.translate(block.text);
          // 翻訳結果が空の場合は元のテキストを使用
          if (translated.trim().isEmpty) {
            translated = block.text;
          }
        } catch (e) {
          // 翻訳失敗時は元のテキストを使用
          translated = block.text;
          debugPrint('翻訳エラー: $e');
        }

        // アレルギーチェックの進捗更新
        _updateProgress(
          currentProgress + (progressStep * 0.5),
          '解析中... (${i + 1}/$totalBlocks)',
        );

        // アレルギーチェック（総合的な検出、LLMを使用）
        final detectedAllergens =
            await _allergyService.detectAllergensComprehensive(
          block.text,
          translated,
          state.userAllergies,
          useLlm: useLlm,
        );

        // TextBlockを更新
        final updatedBlock = block.copyWith(
          translatedText: translated,
          detectedAllergens: detectedAllergens,
          isWarning: detectedAllergens.isNotEmpty,
        );
        updatedBlocks.add(updatedBlock);

        // MenuItemも作成（料理名と思われるもののみ）
        if (_isLikelyMenuItem(block.text, translated)) {
          menuItems.add(
            MenuItem(
              originalText: block.text,
              translatedText: translated,
              detectedAllergens: detectedAllergens,
              isWarning: detectedAllergens.isNotEmpty,
            ),
          );
        }
      }

      // 最終処理 (100%)
      _updateProgress(0.95, '結果をまとめています...');

      state = state.copyWith(
        textBlocks: updatedBlocks,
        menuItems: menuItems,
        recognizedText: recognizedText,
      );

      _updateProgress(1.0, '完了しました！');
    } catch (e) {
      state = state.copyWith(errorMessage: '画像の処理に失敗しました: $e');
    } finally {
      state = state.copyWith(isLoading: false);
    }
  }

  // メニューアイテムを再チェック
  void _recheckMenuItems() {
    final updatedItems = <MenuItem>[];
    final updatedBlocks = <TextBlock>[];

    for (final item in state.menuItems) {
      final detectedAllergens = _allergyService.detectAllergens(
        item.originalText,
        state.userAllergies,
      );

      updatedItems.add(
        MenuItem(
          originalText: item.originalText,
          translatedText: item.translatedText,
          detectedAllergens: detectedAllergens,
          isWarning: detectedAllergens.isNotEmpty,
        ),
      );
    }

    // TextBlocksも更新
    for (final block in state.textBlocks) {
      final detectedAllergens = _allergyService.detectAllergens(
        block.text,
        state.userAllergies,
      );

      updatedBlocks.add(
        block.copyWith(
          detectedAllergens: detectedAllergens,
          isWarning: detectedAllergens.isNotEmpty,
        ),
      );
    }

    state = state.copyWith(
      menuItems: updatedItems,
      textBlocks: updatedBlocks,
    );
  }

  // テキストが料理名らしいかどうかを判定
  bool _isLikelyMenuItem(String original, String translated) {
    final text = original.toLowerCase();
    final translatedLower = translated.toLowerCase();

    // 除外パターン1: 価格を示すもの
    final pricePatterns = [
      r'\$', // ドル記号
      r'¥', // 円記号
      r'円',
      r'￥',
      r'\d+\s*yen',
      r'\d+\s*dollar',
      r'\d+\s*usd',
      r'^\d+$', // 数字のみ
      r'^\d+\.\d+$', // 小数点付き数字のみ
      r'%', // パーセント記号
      r'％', // 全角パーセント
    ];

    for (final pattern in pricePatterns) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(text)) {
        return false;
      }
    }

    // 除外パターン2: サイズや単位を示すもの
    final sizePatterns = [
      r'\d+\s*g\b', // グラム
      r'\d+\s*ml\b', // ミリリットル
      r'\d+\s*l\b', // リットル
      r'\d+\s*kg\b', // キログラム
      r'\d+\s*oz\b', // オンス
      r'\d+\s*lb\b', // ポンド
      r'\d+\s*cm\b', // センチメートル
      r'\d+\s*個\b', // 個数
      r'\d+\s*人前\b', // 人前
      // サイズ表記は除外しない（料理名に含まれる可能性があるため）
    ];

    for (final pattern in sizePatterns) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(text)) {
        return false;
      }
    }

    // 除外パターン3: 1文字のみのテキストは除外（2文字以上はOK）
    if (original.trim().length <= 1) {
      return false;
    }

    // 除外パターン3.5: 装飾的な記号のみ（ドット、ダッシュ、アスタリスクなど）
    if (RegExp(r'^[\.\-_=\*~]+$').hasMatch(original.trim())) {
      return false;
    }

    // 除外パターン4: 数字のみで構成されているもの
    if (RegExp(r'^[\d\s\.\,\-\/]+$').hasMatch(text)) {
      return false;
    }

    // 除外パターン5: 特殊文字のみ
    if (RegExp(r'^[\W_]+$').hasMatch(text)) {
      return false;
    }

    // 除外パターン6: 一般的なメニュー用語（ヘッダーなど）- より限定的に
    final headerPatterns = [
      r'^menu$',
      r'^メニュー$',
      r'^category$',
      r'^カテゴリー?$',
    ];

    for (final pattern in headerPatterns) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(translatedLower)) {
        return false;
      }
    }

    // 通過したものは料理名として扱う
    return true;
  }

  // スキャン結果をクリア
  void clearScan() {
    state = state.copyWith(
      scannedImage: null,
      recognizedText: '',
      menuItems: [],
      textBlocks: [],
      errorMessage: null,
      progress: 0.0,
      progressMessage: '',
    );
  }

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }
}

// Provider定義
final menuScanProvider =
    StateNotifierProvider<MenuScanNotifier, MenuScanState>((ref) {
  return MenuScanNotifier();
});
