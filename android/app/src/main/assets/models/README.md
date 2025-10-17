# ONNX Models Directory

This directory contains ONNX model files for allergen detection.

## ⚠️ Current Status: Lightweight Model Required

**Problem**: The 867MB model was removed due to OutOfMemoryError on Android devices.

**Status**: System is using enhanced rule-based analysis until a lightweight model is provided.

## Recommended Lightweight Models

### Option 1: DistilBERT Multilingual (Recommended)
- **File**: `distilbert-base-multilingual-cased.onnx`
- **Size**: ~65MB (quantized)
- **Languages**: Japanese, English, Chinese, Korean
- **Accuracy**: High (90%+)
- **Download**: Hugging Face Model Hub

### Option 2: TinyBERT
- **File**: `tinybert-allergen-classifier.onnx`
- **Size**: 20-40MB
- **Languages**: Japanese, English
- **Accuracy**: Medium (85%+)

### Option 3: MobileBERT
- **File**: `mobilebert-allergen.onnx`
- **Size**: 60-80MB
- **Languages**: Multilingual
- **Accuracy**: High (88%+)

## Memory Requirements

✅ **Supported**: Models ≤200MB
❌ **Too Large**: Models >200MB (will cause OutOfMemoryError)

## Current Files

- `allergen_classifier.onnx` - **REMOVED (was 867MB, too large)**
- `vocab.txt` (972KB) - ✅ Working
- `tokenizer.json` (1.9MB) - ✅ Working

## Model Requirements

- **Format**: ONNX (.onnx)
- **Size**: ≤200MB for Android compatibility
- **Input**: `input_ids` tensor (int64, shape [1, 128])
- **Output**: Probability tensor (float32, shape [1, 2] or [1, 1])

## Fallback Behavior

✅ **Active**: Enhanced rule-based analysis with:
- 28 allergen types
- Multilingual keywords
- Dish knowledge database
- Pattern matching

## Quick Fix

Replace the current model with a quantized version:

```bash
# Example for DistilBERT
python -c "
import onnx
from onnxruntime.quantization import quantize_dynamic, QuantType

model_fp32 = 'allergen_classifier.onnx'
model_quant = 'allergen_classifier_quantized.onnx'
quantize_dynamic(model_fp32, model_quant, weight_type=QuantType.QUInt8)
"
```

This can reduce model size by 50-75% with minimal accuracy loss.

## 🚨 URGENT: Model Replacement Needed

To restore ONNX functionality:

1. **Download a lightweight model** (≤150MB recommended)
2. **Place it as** `allergen_classifier.onnx` in this directory
3. **Restart the app** to enable AI-powered analysis

**Recommended Sources:**
- Hugging Face Model Hub (distilbert-base-multilingual-cased)
- TensorFlow Hub (mobilenet, efficientnet variants)
- Custom quantized models

**Alternative:** Use current rule-based system (working well for common allergens)