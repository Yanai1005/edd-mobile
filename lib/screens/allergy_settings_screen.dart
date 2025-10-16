import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/menu_scan_provider.dart';
import '../services/allergy_service.dart';

class AllergySettingsScreen extends ConsumerStatefulWidget {
  const AllergySettingsScreen({super.key});

  @override
  ConsumerState<AllergySettingsScreen> createState() =>
      _AllergySettingsScreenState();
}

class _AllergySettingsScreenState extends ConsumerState<AllergySettingsScreen> {
  final List<String> _selectedAllergies = [];
  bool _useLlm = false;
  bool _isLlmInitializing = false;
  bool _isModelDownloaded = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final state = ref.read(menuScanProvider);
    final allergyService = AllergyService();
    
    setState(() {
      _selectedAllergies.addAll(state.userAllergies);
    });
    
    // ローカルLLM設定を読み込み
    final useLlm = await allergyService.loadUseLlmSetting();
    
    // モデルのダウンロード状況を確認
    final isDownloaded = await allergyService.llmService.isModelDownloaded();
    
    if (mounted) {
      setState(() {
        _useLlm = useLlm;
        _isModelDownloaded = isDownloaded;
      });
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
              
              await provider.updateUserAllergies(_selectedAllergies);
              await allergyService.saveUseLlmSetting(_useLlm);
              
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
      body: Column(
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
          // ローカルLLM設定セクション
          Card(
            margin: const EdgeInsets.all(16),
            color: Colors.purple.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.psychology, color: Colors.purple.shade700),
                      const SizedBox(width: 8),
                      const Text(
                        'ローカルAI判定',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'スマートフォン上でAIを使用してアレルギー判定を行います。インターネット接続不要で、より正確な判定が可能です。',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('ローカルAI判定を使用'),
                    subtitle: Text(
                      _isModelDownloaded 
                          ? 'モデル: Qwen3 (約500MB)' 
                          : 'モデルをダウンロードしてください',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _useLlm,
                    onChanged: _isModelDownloaded
                        ? (value) {
                            setState(() {
                              _useLlm = value;
                            });
                          }
                        : null,
                    activeColor: Colors.purple,
                  ),
                  if (!_isModelDownloaded) ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: _isLlmInitializing
                          ? null
                          : () async {
                              setState(() {
                                _isLlmInitializing = true;
                              });
                              
                              final allergyService = AllergyService();
                              final success = await allergyService.llmService.downloadModel(
                                progressCallback: (progress) {
                                  // プログレス表示を更新
                                  print('Download progress: ${(progress * 100).toStringAsFixed(0)}%');
                                },
                              );
                              
                              if (mounted) {
                                setState(() {
                                  _isLlmInitializing = false;
                                  _isModelDownloaded = success;
                                });
                                
                                if (success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('モデルのダウンロードが完了しました'),
                                      backgroundColor: Colors.green,
                                    ),
                                  );
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('モデルのダウンロードに失敗しました'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }
                            },
                      icon: _isLlmInitializing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : const Icon(Icons.download),
                      label: Text(_isLlmInitializing ? 'ダウンロード中...' : 'モデルをダウンロード'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.purple,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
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
          ),
          if (_selectedAllergies.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.shade300,
                    blurRadius: 4,
                    offset: const Offset(0, -2),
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
    );
  }
}
