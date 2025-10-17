import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/menu_scan_provider.dart';
import '../widgets/processing_progress_dialog.dart';
import 'allergy_settings_screen.dart';
import 'scan_result_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = ref.watch(menuScanProvider.notifier);
    final state = ref.watch(menuScanProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('AllergyGuard'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AllergySettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (state.isLoading) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: ProcessingProgressIndicator(
                  progress: state.progress,
                  message: state.progressMessage.isNotEmpty 
                    ? state.progressMessage 
                    : '処理中...',
                ),
              ),
            );
          }

          return SingleChildScrollView(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.restaurant_menu,
                      size: 100,
                      color: Colors.blue,
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'AllergyGuard',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '海外のレストランメニューを撮影して\nアレルギー情報をチェック',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 48),
                    if (state.userAllergies.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning, color: Colors.orange),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Text(
                                'アレルギー情報が未設定です',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        const AllergySettingsScreen(),
                                  ),
                                );
                              },
                              child: const Text('設定'),
                            ),
                          ],
                        ),
                      ),
                    if (state.userAllergies.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.check_circle, color: Colors.green),
                                SizedBox(width: 8),
                                Text(
                                  '登録済みアレルギー',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: state.userAllergies
                                  .map((allergy) => Chip(
                                        label: Text(allergy),
                                        backgroundColor: Colors.white,
                                      ))
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        onPressed: () async {
                          await provider.takePicture();
                          if (context.mounted) {
                            // スキャン後の状態を再取得
                            final newState = ref.read(menuScanProvider);
                            if (newState.menuItems.isNotEmpty || newState.textBlocks.isNotEmpty) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const ScanResultScreen(),
                                ),
                              );
                            } else if (newState.errorMessage == null) {
                              // エラーがない場合でも何かしらのデータがある場合は遷移
                              if (newState.scannedImage != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const ScanResultScreen(),
                                  ),
                                );
                              }
                            }
                          }
                        },
                        icon: const Icon(Icons.camera_alt, size: 28),
                        label: const Text(
                          'カメラで撮影',
                          style: TextStyle(fontSize: 18),
                        ),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                          backgroundColor: Colors.blue,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await provider.pickFromGallery();
                          if (context.mounted) {
                            // スキャン後の状態を再取得
                            final newState = ref.read(menuScanProvider);
                            if (newState.menuItems.isNotEmpty || newState.textBlocks.isNotEmpty) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const ScanResultScreen(),
                                ),
                              );
                            } else if (newState.errorMessage == null) {
                              // エラーがない場合でも何かしらのデータがある場合は遷移
                              if (newState.scannedImage != null) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => const ScanResultScreen(),
                                  ),
                                );
                              }
                            }
                          }
                        },
                        icon: const Icon(Icons.photo_library),
                        label: const Text('ギャラリーから選択'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                        ),
                      ),
                    ],
                    if (state.errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.errorMessage!,
                                style: const TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
