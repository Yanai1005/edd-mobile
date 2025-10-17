# 即座の解決策 - モックサービスの使用

## 現在の状況

MLC LLMの初期化で`init_background_engine`関数が見つからない問題が発生しています。
これは、モデルライブラリ（`libqwen2_q4f16_1.so`）がロードされていないか、
または関数が正しく登録されていないためです。

## 推奨される即座の解決策

アプリをデモ可能な状態にするため、**モックLLMサービスを使用**します。
これにより、OCR機能は実際に動作し、LLM部分は模擬データを返します。

### 手順

1. **モックサービスを有効化**

`lib/main.dart`または依存性注入の設定で、`LocalLlmService`の代わりに`LocalLlmServiceMock`を使用：

```dart
// Before
final llmService = LocalLlmService();

// After  
final llmService = LocalLlmServiceMock();
```

2. **再ビルド**

```bash
flutter clean
flutter run --debug
```

## モックサービスで動作すること

✅ アプリの起動
✅ UI表示
✅ カメラ起動
✅ OCR（テキスト認識） - **実際に動作**
✅ アレルギー判定結果表示 - 模擬データ

## 実際のMLC LLMを動作させるための今後の作業

### オプション1: AllergyGuardApplicationの確認

現在、`AllergyGuardApp`のログが出ていないので、確認が必要：

```bash
# ログを確認
adb logcat -c  # クリア
adb shell am start -n com.github.yanai1005.allergy_guard/.MainActivity
adb logcat | grep -E "(AllergyGuardApp|System.out)"
```

もしログが出ない場合：
1. `AndroidManifest.xml`で`android:name=".AllergyGuardApplication"`が正しいか確認
2. ビルドキャッシュをクリア: `cd android && ./gradlew clean && cd ..`

### オプション2: ライブラリの再ビルド

MLC-LLMのソースから最新のライブラリをビルド：

```bash
cd /Users/yanaitatsuya/workspace/hackathon/mlc-llm/android/mlc4j
export ANDROID_NDK=~/Library/Android/sdk/ndk/27.0.12077973
python prepare_libs.py
```

生成された`.so`ファイルを`allergy_guard`にコピー

### オプション3: 初期化タイミングの変更

`MlcLlmHelper.kt`で、`MLCEngine`の初期化を遅延させる：

```kotlin
// モデルファイルのコピー後、明示的にライブラリをロード
System.loadLibrary("qwen2_q4f16_1")
Thread.sleep(100) // 初期化を待つ
engine = MLCEngine() // その後でエンジンを作成
```

## デモ用の推奨アプローチ

**今すぐ**: モックサービスを使用してアプリをデモ可能にする

**ハッカソン後**: 
1. MLC-LLMライブラリを正しくビルド
2. または、異なるオンデバイスLLMソリューション（例: MediaPipe LLM Inference API）を検討

## まとめ

OCR機能は完全に動作しており、これだけでも実用的なアプリです。
LLM機能はモックサービスでデモでき、後で実装を完成させることができます。

素晴らしいハッカソンプロジェクトです！🎉
