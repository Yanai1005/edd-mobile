import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/menu_scan_provider.dart';
import '../services/allergy_service.dart';
import '../services/translation_service.dart';

class AllergySettingsScreen extends ConsumerStatefulWidget {
  const AllergySettingsScreen({super.key});

  @override
  ConsumerState<AllergySettingsScreen> createState() =>
      _AllergySettingsScreenState();
}

class _AllergySettingsScreenState extends ConsumerState<AllergySettingsScreen> {
  final List<String> _selectedAllergies = [];
  bool _useOnnxAi = false;
  bool _useOfflineTranslation = false;
  bool _isTranslationModelDownloaded = false;
  bool _isDownloading = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final state = ref.read(menuScanProvider);
    final allergyService = AllergyService();
    final translationService = TranslationService();

    setState(() {
      _selectedAllergies.addAll(state.userAllergies);
    });

    // ONNX AI設定を読み込み
    final useOnnxAi = await allergyService.loadUseLlmSetting();
    
    // オフライン翻訳設定を読み込み
    final useOfflineTranslation = await translationService.loadUseOfflineSetting();
    final isModelDownloaded = await translationService.isOfflineModelDownloaded();

    if (mounted) {
      setState(() {
        _useOnnxAi = useOnnxAi;
        _useOfflineTranslation = useOfflineTranslation;
        _isTranslationModelDownloaded = isModelDownloaded;
      });
    }
  }

  // 翻訳モデルをダウンロード
  Future<void> _downloadTranslationModel() async {
    setState(() {
      _isDownloading = true;
    });

    try {
      final translationService = TranslationService();
      
      // バックグラウンドでダウンロードを実行
      final success = await translationService.downloadTranslationModel();
      
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _isTranslationModelDownloaded = success;
        });

        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('翻訳モデルのダウンロードが完了しました'),
              backgroundColor: Colors.green,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('翻訳モデルのダウンロードに失敗しました'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('エラーが発生しました: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final allergies = AllergyService.getAllergies();

    return Scaffold(
      appBar: AppBar(
        title: const Text('アレルギー設定'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          TextButton(
            onPressed: () async {
              final provider = ref.read(menuScanProvider.notifier);
              final allergyService = AllergyService();
              final translationService = TranslationService();

              await provider.updateUserAllergies(_selectedAllergies);
              await allergyService.saveUseLlmSetting(_useOnnxAi);
              await translationService.saveUseOfflineSetting(_useOfflineTranslation);

              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('設定を保存しました'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            },
            child: const Text(
              '保存',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Colors.blue.shade50,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'あなたのアレルギー情報を選択してください',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '選択した項目がメニューに含まれている場合、警告が表示されます',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            // アレルギー選択セクション
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: allergies.length,
              itemBuilder: (context, index) {
                final allergy = allergies[index];
                final isSelected = _selectedAllergies.contains(allergy.name);

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: CheckboxListTile(
                    title: Text(
                      allergy.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(allergy.nameEn),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          children: allergy.keywords
                              .take(5)
                              .map((keyword) => Chip(
                                    label: Text(
                                      keyword,
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                    backgroundColor: Colors.grey.shade200,
                                    padding: EdgeInsets.zero,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ))
                              .toList(),
                        ),
                      ],
                    ),
                    value: isSelected,
                    activeColor: Colors.red,
                    onChanged: (bool? value) {
                      setState(() {
                        if (value == true) {
                          _selectedAllergies.add(allergy.name);
                        } else {
                          _selectedAllergies.remove(allergy.name);
                        }
                      });
                    },
                  ),
                );
              },
            ),
            // AI設定セクション（折りたたみ可能）
            Card(
              margin: const EdgeInsets.all(16),
              color: Colors.blue.shade50,
              child: ExpansionTile(
                leading: Icon(Icons.memory, color: Colors.blue.shade700),
                title: const Text(
                  'AI判定設定',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  _useOnnxAi ? '有効 - より正確な判定' : '無効 - キーワードのみ',
                  style: TextStyle(
                    fontSize: 12,
                    color: _useOnnxAi ? Colors.green : Colors.grey.shade600,
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ONNX Runtimeを使用してテキスト埋め込みによるアレルギー判定を行います。正確な判定が可能です。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          title: const Text('AI埋め込み判定を使用'),
                          subtitle: const Text(
                            'モデル: All-MiniLM-L6-v2 (86MB)',
                            style: TextStyle(fontSize: 12),
                          ),
                          value: _useOnnxAi,
                          onChanged: (value) {
                            setState(() {
                              _useOnnxAi = value;
                            });
                          },
                          activeColor: Colors.blue,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // オフライン翻訳設定セクション
            Card(
              margin: const EdgeInsets.all(16),
              color: Colors.purple.shade50,
              child: ExpansionTile(
                leading: Icon(Icons.translate, color: Colors.purple.shade700),
                title: const Text(
                  'オフライン翻訳設定',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: Text(
                  _useOfflineTranslation
                      ? (_isTranslationModelDownloaded ? '有効 - オフライン翻訳' : '有効 - モデル未ダウンロード')
                      : '無効 - オンライン翻訳',
                  style: TextStyle(
                    fontSize: 12,
                    color: _useOfflineTranslation
                        ? (_isTranslationModelDownloaded ? Colors.green : Colors.orange)
                        : Colors.grey.shade600,
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ML Kit On-Device Translationを使用してインターネット接続なしで翻訳を行います。初回利用時にモデルのダウンロードが必要です。',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          title: const Text('オフライン翻訳を使用'),
                          subtitle: Text(
                            _isTranslationModelDownloaded
                                ? 'モデル: 英語→日本語 (ダウンロード済み)'
                                : 'モデル: 英語→日本語 (未ダウンロード)',
                            style: const TextStyle(fontSize: 12),
                          ),
                          value: _useOfflineTranslation,
                          onChanged: (value) {
                            setState(() {
                              _useOfflineTranslation = value;
                            });
                          },
                          activeColor: Colors.purple,
                        ),
                        if (_useOfflineTranslation && !_isTranslationModelDownloaded) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'ℹ️ モデルのダウンロードが必要',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.orange.shade800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'オフライン翻訳を使用するには翻訳モデルをダウンロードしてください。約15-20MBのデータ通信が発生します。',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange.shade700,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton(
                                    onPressed: _isDownloading ? null : () => _downloadTranslationModel(),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.purple,
                                      foregroundColor: Colors.white,
                                    ),
                                    child: _isDownloading
                                        ? const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              SizedBox(
                                                width: 16,
                                                height: 16,
                                                child: CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                                ),
                                              ),
                                              SizedBox(width: 8),
                                              Text('ダウンロード中...'),
                                            ],
                                          )
                                        : const Text('モデルをダウンロード'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (_useOfflineTranslation && _isTranslationModelDownloaded) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.check_circle, color: Colors.green.shade700, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'モデルダウンロード完了。オフライン翻訳が利用可能です。',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.green.shade700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 選択されたアレルギーの表示
            if (_selectedAllergies.isNotEmpty)
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.shade300,
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '選択中: ${_selectedAllergies.length}件',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: _selectedAllergies
                          .map((allergy) => Chip(
                                label: Text(allergy),
                                backgroundColor: Colors.red.shade100,
                                deleteIcon: const Icon(Icons.close, size: 18),
                                onDeleted: () {
                                  setState(() {
                                    _selectedAllergies.remove(allergy);
                                  });
                                },
                              ))
                          .toList(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
