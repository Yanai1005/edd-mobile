import 'dart:async';
import 'local_llm_service.dart';

/// ローカルLLMサービスのモック実装
/// 実際のMLC LLM統合前にUIとフローをテストするために使用
class LocalLlmServiceMock extends LocalLlmService {
  bool _mockInitialized = false;
  bool _mockModelLoaded = false;
  bool _mockModelDownloaded = false;

  @override
  bool get isInitialized => _mockInitialized;

  @override
  bool get isModelLoaded => _mockModelLoaded;

  @override
  Future<bool> initialize({String? modelPath}) async {
    print('[Mock] Initializing MLC LLM with model: ${modelPath ?? "default"}');
    await Future.delayed(const Duration(seconds: 1));
    _mockInitialized = true;
    return true;
  }

  @override
  Future<bool> loadModel() async {
    if (!_mockInitialized) {
      print('[Mock] Not initialized');
      return false;
    }

    print('[Mock] Loading model...');
    await Future.delayed(const Duration(seconds: 2));
    _mockModelLoaded = true;
    print('[Mock] Model loaded successfully');
    return true;
  }

  @override
  Future<List<String>> detectAllergensWithLlm({
    required String dishName,
    String? ingredients,
    required List<String> userAllergies,
  }) async {
    if (!_mockModelLoaded) {
      print('[Mock] Model not loaded');
      return [];
    }

    print('[Mock] Detecting allergens for: $dishName');
    print('[Mock] User allergies: ${userAllergies.join(", ")}');
    
    // シミュレートされた推論時間
    await Future.delayed(const Duration(milliseconds: 800));

    final detected = <String>[];
    final lowerDish = dishName.toLowerCase();
    final lowerIngredients = ingredients?.toLowerCase() ?? '';

    // シンプルなキーワードマッチング（デモ用）
    final allergyPatterns = {
      '小麦': [
        'pasta',
        'spaghetti',
        'pizza',
        'bread',
        'noodle',
        'ramen',
        'udon',
        'tempura',
        'fried',
        'breaded',
        'wheat',
        'flour',
      ],
      '卵': [
        'egg',
        'omelette',
        'omelet',
        'carbonara',
        'tamago',
        'mayonnaise',
        'custard',
      ],
      '乳製品': [
        'cheese',
        'cream',
        'milk',
        'butter',
        'yogurt',
        'ice cream',
        'gelato',
        'latte',
        'alfredo',
        'gratin',
      ],
      'ピーナッツ': [
        'peanut',
        'groundnut',
      ],
      'ナッツ類': [
        'almond',
        'cashew',
        'walnut',
        'pecan',
        'pistachio',
        'hazelnut',
        'nuts',
      ],
      '甲殻類': [
        'shrimp',
        'prawn',
        'crab',
        'lobster',
        'shellfish',
        'seafood',
      ],
      '魚': [
        'fish',
        'salmon',
        'tuna',
        'sushi',
        'sashimi',
      ],
      '大豆': [
        'soy',
        'tofu',
        'edamame',
        'miso',
        'teriyaki',
      ],
      'ゴマ': [
        'sesame',
        'tahini',
      ],
    };

    // ユーザーのアレルギーに対してチェック
    for (final allergy in userAllergies) {
      if (allergyPatterns.containsKey(allergy)) {
        final patterns = allergyPatterns[allergy]!;
        for (final pattern in patterns) {
          if (lowerDish.contains(pattern) || lowerIngredients.contains(pattern)) {
            detected.add(allergy);
            print('[Mock] Detected allergen: $allergy (matched: $pattern)');
            break;
          }
        }
      }
    }

    // さらに、料理名から推測される高度な判定（モック）
    if (userAllergies.contains('小麦') && !detected.contains('小麦')) {
      if (lowerDish.contains('sandwich') ||
          lowerDish.contains('burger') ||
          lowerDish.contains('wrap')) {
        detected.add('小麦');
        print('[Mock] Detected allergen: 小麦 (AI inference)');
      }
    }

    if (userAllergies.contains('乳製品') && !detected.contains('乳製品')) {
      if (lowerDish.contains('creamy') ||
          lowerDish.contains('rich') ||
          lowerDish.contains('cappuccino')) {
        detected.add('乳製品');
        print('[Mock] Detected allergen: 乳製品 (AI inference)');
      }
    }

    print('[Mock] Detection complete: ${detected.isEmpty ? "None" : detected.join(", ")}');
    return detected;
  }

  @override
  Future<String> generateDishDescription({
    required String dishName,
    String language = '日本語',
  }) async {
    if (!_mockModelLoaded) {
      return '';
    }

    print('[Mock] Generating description for: $dishName');
    await Future.delayed(const Duration(seconds: 1));

    // モックの説明を生成
    final descriptions = {
      'pasta': 'パスタは小麦粉を主原料とするイタリア料理です。様々な形状があり、ソースと組み合わせて楽しまれます。',
      'pizza': 'ピザは小麦粉の生地にトマトソース、チーズ、様々なトッピングを載せて焼いたイタリア料理です。',
      'sushi': '寿司は酢飯と新鮮な魚介類を組み合わせた日本料理です。醤油やわさびと一緒に食べられます。',
    };

    for (final key in descriptions.keys) {
      if (dishName.toLowerCase().contains(key)) {
        return descriptions[key]!;
      }
    }

    return '$dishNameは様々な材料を使用した料理です。アレルギーをお持ちの方は、店員に詳細を確認することをお勧めします。';
  }

  @override
  Future<void> dispose() async {
    print('[Mock] Disposing LLM service');
    _mockInitialized = false;
    _mockModelLoaded = false;
    await Future.delayed(const Duration(milliseconds: 100));
  }

  @override
  Future<bool> isModelDownloaded() async {
    await Future.delayed(const Duration(milliseconds: 200));
    return _mockModelDownloaded;
  }

  @override
  Future<bool> downloadModel({
    Function(double progress)? progressCallback,
  }) async {
    print('[Mock] Starting model download...');
    
    // ダウンロードプログレスをシミュレート
    for (var i = 0; i <= 10; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      final progress = i / 10;
      progressCallback?.call(progress);
      print('[Mock] Download progress: ${(progress * 100).toStringAsFixed(0)}%');
    }

    _mockModelDownloaded = true;
    print('[Mock] Model download completed');
    return true;
  }
}
