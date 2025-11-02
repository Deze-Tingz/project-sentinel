# Project Sentinel - Quick Start Implementation Guide

**Created with**: AI Engineer + Flutter Architect Skills
**For**: Development Team Kickoff
**Timeline**: 9 months to production

---

## GETTING STARTED IN 5 STEPS

### Step 1: Environment Setup (Week 1)

**Install Required Tools**:
```bash
# Flutter (Windows Desktop)
flutter channel stable
flutter upgrade
flutter config --enable-windows-desktop

# Python for ML training
python -m venv sentinel_ml
sentinel_ml\Scripts\activate
pip install tensorflow scikit-learn pandas numpy matplotlib seaborn

# TFLite Flutter package
flutter pub add tflite_flutter
flutter pub add tflite_flutter_helper
```

**Verify Installation**:
```bash
flutter doctor -v
python --version  # Should be 3.11+
```

### Step 2: Project Structure (Week 1)

**Create Directory Structure**:
```bash
cd C:\Users\valjo\AndroidStudioProjects\Project_Sentinel

# Flutter app structure
mkdir -p lib\ml\{models,extractors,inference,training}
mkdir -p lib\core\{scanner,quarantine,update}
mkdir -p lib\ui\{screens,widgets}
mkdir -p assets\{models,yara_rules,signatures}

# Python training structure
mkdir -p training\{scripts,datasets,models,evaluation}
```

**Initialize Git** (if not already):
```bash
git init
git add .
git commit -m "Initial Project Sentinel scaffold"
```

### Step 3: Download Base Assets (Week 1-2)

**Dataset Acquisition**:
1. **Malware Samples** (50,000)
   - Sign up for VirusTotal API: https://www.virustotal.com/api/v3/
   - Access MalwareBazaar: https://bazaar.abuse.ch/
   - Academic datasets: EMBER, SOREL-20M

2. **Benign Samples** (50,000)
   - Windows system files (verified clean)
   - Popular apps (signed executables)
   - Open-source software from GitHub

3. **YARA Rules**
   - Download community rules: https://github.com/Yara-Rules/rules
   - Compile for performance: `yarac rules.yar rules.compiled`

**Save to**:
```
training\datasets\
├── malware\
│   ├── virus\
│   ├── trojan\
│   ├── ransomware\
│   └── metadata.csv
└── benign\
    └── verified_clean\
```

### Step 4: Implement Core ML Pipeline (Months 1-4)

**Priority 1: Feature Extractors** (Month 1)

Create `lib/ml/extractors/pe_header_extractor.dart`:
```dart
import 'dart:io';
import 'dart:typed_data';

class PEHeaderExtractor {
  Future<Map<String, dynamic>> extractFeatures(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();

    // Check for MZ signature
    if (bytes.length < 64 || bytes[0] != 0x4D || bytes[1] != 0x5A) {
      return _getDefaultFeatures();
    }

    // Extract DOS header
    final dosHeader = _parseDOSHeader(bytes);

    // Extract PE header (if valid)
    final peOffset = _readUint32(bytes, 0x3C);
    if (peOffset + 4 > bytes.length) return _getDefaultFeatures();

    final peHeader = _parsePEHeader(bytes, peOffset);

    return {
      ...dosHeader,
      ...peHeader,
      'is_valid_pe': true,
    };
  }

  Map<String, dynamic> _parseDOSHeader(Uint8List bytes) {
    return {
      'dos_magic': _readUint16(bytes, 0),
      'dos_header_size': 64,
    };
  }

  Map<String, dynamic> _parsePEHeader(Uint8List bytes, int offset) {
    // Check for PE signature
    if (bytes[offset] != 0x50 || bytes[offset + 1] != 0x45) {
      return _getDefaultFeatures();
    }

    return {
      'machine_type': _readUint16(bytes, offset + 4),
      'num_sections': _readUint16(bytes, offset + 6),
      'timestamp': _readUint32(bytes, offset + 8),
      // Add more fields as per design doc
    };
  }

  int _readUint16(Uint8List bytes, int offset) {
    return bytes[offset] | (bytes[offset + 1] << 8);
  }

  int _readUint32(Uint8List bytes, int offset) {
    return bytes[offset] |
           (bytes[offset + 1] << 8) |
           (bytes[offset + 2] << 16) |
           (bytes[offset + 3] << 24);
  }

  Map<String, dynamic> _getDefaultFeatures() {
    return {
      'is_valid_pe': false,
      'dos_magic': 0,
      'machine_type': 0,
      'num_sections': 0,
      // Default values for all 156 PE features
    };
  }
}
```

**Priority 2: Model Training** (Months 2-3)

Create `training/scripts/train_model.py`:
```python
import tensorflow as tf
from tensorflow import keras
from tensorflow.keras import layers
import pandas as pd
import numpy as np

def build_model(input_dim=512, num_classes=7):
    inputs = keras.Input(shape=(input_dim,))
    x = layers.Reshape((input_dim, 1))(inputs)

    # CNN blocks
    x = layers.Conv1D(128, 3, activation='relu', padding='same')(x)
    x = layers.MaxPooling1D(2)(x)
    x = layers.Dropout(0.2)(x)

    x = layers.Conv1D(256, 3, activation='relu', padding='same')(x)
    x = layers.MaxPooling1D(2)(x)
    x = layers.Dropout(0.2)(x)

    # Bidirectional LSTM
    x = layers.Bidirectional(layers.LSTM(128, return_sequences=True))(x)

    # Attention
    attention = layers.MultiHeadAttention(num_heads=4, key_dim=64)(x, x)
    x = layers.Add()([x, attention])

    # Global pooling
    x = layers.GlobalAveragePooling1D()(x)

    # Dense layers
    x = layers.Dense(256, activation='relu')(x)
    x = layers.Dropout(0.3)(x)
    x = layers.Dense(128, activation='relu')(x)
    x = layers.Dropout(0.2)(x)

    # Outputs
    binary = layers.Dense(1, activation='sigmoid', name='binary')(x)
    multiclass = layers.Dense(num_classes, activation='softmax', name='multiclass')(x)
    confidence = layers.Dense(1, activation='sigmoid', name='confidence')(x)

    model = keras.Model(inputs=inputs, outputs={
        'binary': binary,
        'multiclass': multiclass,
        'confidence': confidence,
    })

    return model

if __name__ == '__main__':
    # Load your dataset
    train_df = pd.read_csv('datasets/processed/train.csv')

    # Build and train model
    model = build_model()
    model.compile(
        optimizer='adam',
        loss={
            'binary': 'binary_crossentropy',
            'multiclass': 'categorical_crossentropy',
            'confidence': 'mse',
        },
        metrics={
            'binary': ['accuracy', 'AUC'],
            'multiclass': ['accuracy'],
        },
    )

    # Train (you'll need to prepare X_train, y_train)
    # history = model.fit(...)

    # Save
    model.save('models/sentinel_v1.0.0.h5')
    print("Model saved!")
```

**Priority 3: TFLite Integration** (Month 4)

Create `lib/ml/models/threat_detector_model.dart`:
```dart
import 'package:tflite_flutter/tflite_flutter.dart';
import 'dart:typed_data';

class ThreatDetectorModel {
  static const String MODEL_PATH = 'assets/models/sentinel_v1.tflite';
  Interpreter? _interpreter;

  Future<void> loadModel() async {
    final options = InterpreterOptions()..threads = 4;
    _interpreter = await Interpreter.fromAsset(MODEL_PATH, options: options);
    print('Model loaded successfully');
  }

  ThreatDetectionResult predict(Float32List features) {
    if (_interpreter == null) {
      throw StateError('Model not loaded');
    }

    // Prepare input
    final input = features.reshape([1, 512]);

    // Prepare outputs
    final outputBinary = List.filled(1, 0.0).reshape([1, 1]);
    final outputMulticlass = List.filled(7, 0.0).reshape([1, 7]);
    final outputConfidence = List.filled(1, 0.0).reshape([1, 1]);

    // Run inference
    final stopwatch = Stopwatch()..start();
    _interpreter!.runForMultipleInputs(
      [input],
      {
        0: outputBinary,
        1: outputMulticlass,
        2: outputConfidence,
      },
    );
    stopwatch.stop();

    return ThreatDetectionResult(
      isMalware: outputBinary[0][0] > 0.5,
      malwareProbability: outputBinary[0][0],
      threatType: _getThreatType(outputMulticlass[0]),
      confidence: outputConfidence[0][0],
      inferenceTimeMs: stopwatch.elapsedMilliseconds,
    );
  }

  ThreatType _getThreatType(List<double> probs) {
    final maxIdx = probs.indexOf(probs.reduce((a, b) => a > b ? a : b));
    return ThreatType.values[maxIdx];
  }

  void dispose() {
    _interpreter?.close();
  }
}

class ThreatDetectionResult {
  final bool isMalware;
  final double malwareProbability;
  final ThreatType threatType;
  final double confidence;
  final int inferenceTimeMs;

  ThreatDetectionResult({
    required this.isMalware,
    required this.malwareProbability,
    required this.threatType,
    required this.confidence,
    required this.inferenceTimeMs,
  });
}

enum ThreatType {
  benign,
  virus,
  trojan,
  ransomware,
  adware,
  rootkit,
  spyware,
}
```

### Step 5: Build UI & Testing (Months 5-6)

**Simple Scanner UI** (MVP):

Create `lib/ui/screens/scan_screen.dart`:
```dart
import 'package:flutter/material.dart';
import 'dart:io';

class ScanScreen extends StatefulWidget {
  @override
  _ScanScreenState createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _isScanning = false;
  String _result = '';

  Future<void> _scanFile(String filePath) async {
    setState(() {
      _isScanning = true;
      _result = 'Scanning...';
    });

    try {
      // Load model
      final model = ThreatDetectorModel();
      await model.loadModel();

      // Extract features
      final extractor = FeatureExtractor();
      final features = await extractor.extractFeatures(File(filePath));

      // Predict
      final result = model.predict(features);

      setState(() {
        _result = result.isMalware
            ? 'THREAT DETECTED: ${result.threatType.toString()}'
            : 'File is safe';
        _isScanning = false;
      });
    } catch (e) {
      setState(() {
        _result = 'Error: $e';
        _isScanning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Sentinel Scanner')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isScanning) CircularProgressIndicator(),
            SizedBox(height: 20),
            Text(_result, style: TextStyle(fontSize: 18)),
            SizedBox(height: 40),
            ElevatedButton(
              onPressed: _isScanning ? null : () async {
                // File picker would go here
                await _scanFile('C:\\path\\to\\test.exe');
              },
              child: Text('Scan File'),
            ),
          ],
        ),
      ),
    );
  }
}
```

---

## TESTING YOUR IMPLEMENTATION

### Unit Tests

Create `test/ml/models/threat_detector_test.dart`:
```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel/ml/models/threat_detector_model.dart';
import 'dart:typed_data';

void main() {
  group('ThreatDetectorModel', () {
    late ThreatDetectorModel model;

    setUp(() async {
      model = ThreatDetectorModel();
      await model.loadModel();
    });

    test('Model loads successfully', () {
      expect(model, isNotNull);
    });

    test('Predicts benign for all-zero features', () {
      final features = Float32List(512);
      final result = model.predict(features);

      expect(result.isMalware, isFalse);
      expect(result.inferenceTimeMs, lessThan(100));
    });

    test('Inference time under 100ms', () {
      final features = Float32List(512);
      final result = model.predict(features);

      expect(result.inferenceTimeMs, lessThan(100));
    });
  });
}
```

Run tests:
```bash
flutter test
```

---

## PERFORMANCE BENCHMARKING

Create `scripts/benchmark.dart`:
```dart
import 'package:sentinel/ml/models/threat_detector_model.dart';
import 'dart:typed_data';

void main() async {
  final model = ThreatDetectorModel();
  await model.loadModel();

  final features = Float32List(512);

  // Warmup
  for (int i = 0; i < 10; i++) {
    model.predict(features);
  }

  // Benchmark
  final times = <int>[];
  for (int i = 0; i < 100; i++) {
    final result = model.predict(features);
    times.add(result.inferenceTimeMs);
  }

  final avg = times.reduce((a, b) => a + b) / times.length;
  final min = times.reduce((a, b) => a < b ? a : b);
  final max = times.reduce((a, b) => a > b ? a : b);

  print('Average: ${avg.toStringAsFixed(2)}ms');
  print('Min: ${min}ms, Max: ${max}ms');
}
```

Run:
```bash
dart run scripts/benchmark.dart
```

---

## DEPLOYMENT CHECKLIST

### Phase 1: Development (Months 1-6)
- [ ] Set up development environment
- [ ] Acquire training datasets
- [ ] Train initial model v1.0.0
- [ ] Implement feature extractors
- [ ] Integrate TFLite model
- [ ] Build basic UI
- [ ] Write unit tests

### Phase 2: Testing (Months 7-8)
- [ ] Performance benchmarking
- [ ] False positive testing
- [ ] Security audit
- [ ] Beta testing (500 users)
- [ ] Bug fixes

### Phase 3: Production (Month 9)
- [ ] Sign model updates
- [ ] Deploy auto-update system
- [ ] Create installer
- [ ] Launch marketing
- [ ] Set up support

---

## COMMON ISSUES & SOLUTIONS

**Issue**: TFLite model not loading
**Solution**: Ensure model is in `assets/models/` and listed in `pubspec.yaml`

**Issue**: Slow inference times
**Solution**: Check model is quantized (INT8), use XNNPack delegate

**Issue**: High false positive rate
**Solution**: Retrain with more benign samples, adjust threshold

**Issue**: Memory leaks
**Solution**: Dispose model properly, use isolates for heavy tasks

---

## RESOURCES

**Documentation**:
- ML Pipeline Design: `docs/ML_THREAT_DETECTION_DESIGN.md`
- Skills Report: `SKILLS_USAGE_REPORT.md`
- This Guide: `QUICK_START_GUIDE.md`

**External Resources**:
- TFLite Flutter: https://pub.dev/packages/tflite_flutter
- TensorFlow Lite: https://www.tensorflow.org/lite
- YARA Rules: https://yara.readthedocs.io/
- VirusTotal API: https://developers.virustotal.com/

**Community**:
- Flutter Discord: https://discord.gg/flutter
- ML Security Papers: https://arxiv.org/search/cs?query=malware+detection

---

## NEXT STEPS

1. **Review design documents** (ML_THREAT_DETECTION_DESIGN.md)
2. **Set up development environment** (Step 1)
3. **Acquire datasets** (Step 3)
4. **Start implementation** (Step 4)
5. **Join weekly standups** (schedule TBD)

**Questions?** Contact the development lead or refer to the comprehensive design document.

---

**Document Version**: 1.0
**Last Updated**: November 1, 2025
**Skills Used**: AI Engineer + Flutter Architect
**Project**: Sentinel - AI-First Personal Security Platform
