# Project Sentinel - Performance Architecture Design
**System Optimizer Skill Analysis Report**

Generated: 2025-11-01
Skill Used: System Optimizer (/Professional Optimizer)
Target: Flutter Desktop Antivirus (Windows-first)
Budget: $10M | Timeline: 0-24 months

---

## EXECUTIVE SUMMARY

This document presents a comprehensive performance architecture for Project Sentinel, designed to achieve enterprise-grade antivirus performance in Flutter while maintaining the luxury user experience (60fps UI, <3s startup, <500MB memory).

**Key Performance Targets:**
- **Scan Throughput:** 40+ files/second (batch), 1000+ files/minute
- **UI Responsiveness:** Locked 60fps (16.67ms frame budget)
- **Memory Footprint:** <100MB idle, <500MB peak during intensive scans
- **ML Inference:** <67ms per file (target: <50ms with optimization)
- **Startup Time:** <3 seconds cold start, <1.5s warm start
- **System Impact:** <5% CPU idle, <25% CPU during active scan
- **False Positive Rate:** <0.1% with confidence scoring

---

## 1. FLUTTER DESKTOP PERFORMANCE OPTIMIZATION

### 1.1 Dart Isolates Architecture

**Design Pattern: Multi-Isolate Worker Pool**

```dart
// lib/core/performance/isolate_pool.dart

class IsolatePool {
  static const int DEFAULT_POOL_SIZE = 4; // CPU cores - 1 for UI
  final List<SendPort> _workers = [];
  final Queue<ScanTask> _taskQueue = Queue();

  Future<void> initialize() async {
    final cpuCount = Platform.numberOfProcessors;
    final poolSize = max(2, cpuCount - 1); // Reserve 1 core for UI

    for (int i = 0; i < poolSize; i++) {
      final receivePort = ReceivePort();
      await Isolate.spawn(_isolateWorker, receivePort.sendPort);
      _workers.add(await receivePort.first);
    }
  }

  static void _isolateWorker(SendPort mainSendPort) async {
    final workerReceivePort = ReceivePort();
    mainSendPort.send(workerReceivePort.sendPort);

    await for (final task in workerReceivePort) {
      final result = await _processScanTask(task);
      task.resultPort.send(result);
    }
  }
}
```

**Isolate Responsibilities:**
- **UI Isolate:** Render loop, user input, animations (dedicated)
- **Scanner Isolates (3-7):** File scanning, heuristics, signature matching
- **ML Isolate (1):** TensorFlow Lite inference (GPU-accelerated)
- **Monitor Isolate (1):** File system watching, event filtering
- **Network Isolate (1):** Update checks, telemetry (async)

**Inter-Isolate Communication Strategy:**
- Use `SendPort`/`ReceivePort` for task distribution
- Serialize with efficient binary format (MessagePack or Protocol Buffers)
- Avoid JSON for high-frequency messages (3x faster with binary)
- Implement message pooling to reduce GC pressure

### 1.2 UI Thread Optimization (60fps Lock)

**Frame Budget Analysis:**
- Target: 16.67ms per frame (60fps)
- Reserve: 3ms for platform overhead
- Available: 13.67ms for app logic + rendering

**Critical Path Optimization:**
```dart
// lib/ui/performance/frame_scheduler.dart

class FrameScheduler {
  static const Duration FRAME_BUDGET = Duration(microseconds: 13670);
  final Stopwatch _frameTimer = Stopwatch();

  bool shouldYieldFrame() {
    return _frameTimer.elapsedMicroseconds > FRAME_BUDGET.inMicroseconds;
  }

  Future<void> scheduleWork(WorkUnit work) async {
    _frameTimer.start();

    if (work.estimatedDuration > FRAME_BUDGET) {
      // Defer to isolate
      return IsolatePool.instance.submit(work);
    }

    if (shouldYieldFrame()) {
      // Defer to next frame
      await Future.delayed(Duration.zero);
      _frameTimer.reset();
    }

    await work.execute();
  }
}
```

**UI Rendering Optimizations:**
- Use `RepaintBoundary` around Sentinel Orb (WebGL isolation)
- Implement `CustomPainter` caching for static UI elements
- Lazy-load dashboard widgets with `AutomaticKeepAliveClientMixin`
- Debounce scroll events (16ms throttle)
- Use `AnimatedBuilder` instead of `setState` for frequent updates

### 1.3 Memory Management Strategy

**Heap Allocation Targets:**
- Idle State: <100MB (UI + monitoring)
- Active Scan: <500MB peak (includes file buffers)
- Quarantine Operations: +50MB temporary

**Memory Pool Design:**
```dart
// lib/core/memory/buffer_pool.dart

class BufferPool {
  static const int BUFFER_SIZE = 1024 * 1024; // 1MB chunks
  static const int MAX_POOL_SIZE = 50; // 50MB pool

  final Queue<Uint8List> _availableBuffers = Queue();
  int _allocatedBuffers = 0;

  Uint8List acquire() {
    if (_availableBuffers.isNotEmpty) {
      return _availableBuffers.removeFirst();
    }

    if (_allocatedBuffers < MAX_POOL_SIZE) {
      _allocatedBuffers++;
      return Uint8List(BUFFER_SIZE);
    }

    // Pool exhausted - wait for release
    throw MemoryPoolExhaustedException();
  }

  void release(Uint8List buffer) {
    buffer.fillRange(0, buffer.length, 0); // Zero for security
    _availableBuffers.add(buffer);
  }
}
```

**Large File Handling (>100MB):**
- Use memory-mapped files via FFI (`mmap` on Windows)
- Stream-based processing: read 1MB chunks, analyze, discard
- Implement backpressure in scan pipeline
- Monitor heap size with `dart:developer` metrics

**GC Optimization:**
- Force minor GC between scans: `RawReceivePort` trick
- Avoid allocations in hot paths (scanner loops)
- Use object pools for frequent allocations (ScanResult, FileMetadata)
- Pre-allocate collections with `List.filled()` where size is known

### 1.4 Platform-Specific Windows Optimizations

**Windows API Integration (via FFI):**
```dart
// lib/platform/windows/win32_optimizer.dart

class Win32Optimizer {
  late final DynamicLibrary kernel32;

  // High-performance file reading
  late final Pointer<NativeFunction<ReadFileFunc>> _ReadFile;
  late final Pointer<NativeFunction<CreateFileFunc>> _CreateFile;

  // Process priority boosting for scans
  void setHighPriorityMode(bool enabled) {
    final handle = GetCurrentProcess();
    SetPriorityClass(handle, enabled
      ? ABOVE_NORMAL_PRIORITY_CLASS
      : NORMAL_PRIORITY_CLASS);
  }

  // Prefetch files for sequential scanning
  void prefetchFile(String path) {
    final handle = CreateFile(path, GENERIC_READ, FILE_SHARE_READ);
    // Use Windows ReadFile with FILE_FLAG_SEQUENTIAL_SCAN
  }
}
```

**Windows-Specific Optimizations:**
- Use `FILE_FLAG_SEQUENTIAL_SCAN` for scan operations
- Leverage NTFS streams for metadata caching
- Implement `SetFileCompletionNotificationModes` for async I/O
- Use Windows thread pool API for native parallelism
- Enable Large Pages for ML model buffers (requires privilege)

---

## 2. HIGH-THROUGHPUT FILE SCANNING ARCHITECTURE

### 2.1 Batch Processing Pipeline

**Target: 40 files/second sustained, 100 files/second burst**

```dart
// lib/scanner/pipeline/scan_pipeline.dart

class ScanPipeline {
  static const int BATCH_SIZE = 20;
  static const Duration BATCH_TIMEOUT = Duration(milliseconds: 500);

  final StreamController<FileEntry> _inputQueue;
  final StreamController<ScanResult> _outputQueue;

  Stream<ScanResult> processBatch(Stream<FileEntry> files) {
    return files
      .bufferTime(BATCH_TIMEOUT, maxEvents: BATCH_SIZE)
      .asyncMap((batch) => _processBatchParallel(batch))
      .expand((results) => results);
  }

  Future<List<ScanResult>> _processBatchParallel(List<FileEntry> batch) async {
    // Step 1: Pre-filter (fast path)
    final filtered = batch.where(_shouldScan).toList();

    // Step 2: Parallel signature scan
    final sigResults = await Future.wait(
      filtered.map((f) => _signatureScan(f))
    );

    // Step 3: Heuristic scan (only unknowns)
    final unknowns = sigResults.where((r) => r.isUnknown).toList();
    final heuristicResults = await _heuristicBatchScan(unknowns);

    // Step 4: ML scoring (only suspicious)
    final suspicious = heuristicResults.where((r) => r.score > 0.3).toList();
    final mlResults = await _mlBatchInference(suspicious);

    return _mergeResults(sigResults, heuristicResults, mlResults);
  }
}
```

**Pipeline Stages:**

1. **Pre-Filter (0.1ms/file):**
   - Extension whitelist (`.dll`, `.exe`, `.ps1` priority)
   - Size filter (skip <1KB, flag >100MB)
   - Signature cache lookup (SHA256)
   - Recent scan cache (24h TTL)

2. **Signature Scan (0.5-2ms/file):**
   - YARA rules engine (native)
   - ClamAV signature database
   - Custom threat signatures
   - Bloom filter for fast negative matches

3. **Heuristic Analysis (5-10ms/file):**
   - PE header analysis (packed executables, entropy)
   - Import table inspection (suspicious APIs)
   - String extraction (URLs, IPs, crypto)
   - Behavioral flags (auto-run, registry access)

4. **ML Inference (30-50ms/file):**
   - Feature extraction (2000-dim vector)
   - TensorFlow Lite model (quantized INT8)
   - Batch inference (10 files at once)
   - Confidence scoring (0-1 scale)

### 2.2 Concurrent Scanning with Optimal Thread Pool

**Worker Pool Sizing:**
```dart
// lib/scanner/concurrency/worker_pool.dart

class WorkerPool {
  static int calculateOptimalPoolSize() {
    final cpuCount = Platform.numberOfProcessors;
    final memoryGB = _getSystemMemoryGB();

    // Formula: min(CPU-1, Memory/0.5GB, 8)
    // Leave 1 core for UI, assume 500MB per worker
    final cpuBound = cpuCount - 1;
    final memBound = (memoryGB / 0.5).floor();
    final poolSize = min(min(cpuBound, memBound), 8);

    return max(poolSize, 2); // Minimum 2 workers
  }
}
```

**Concurrency Model:**
- I/O-bound operations: Use async/await (file reading)
- CPU-bound operations: Use isolates (signature matching, ML)
- Mixed workloads: Hybrid approach with work-stealing queue

**Work-Stealing Queue Implementation:**
```dart
class WorkStealingQueue {
  final List<Queue<ScanTask>> _workerQueues;
  final Random _random = Random();

  void submitTask(ScanTask task) {
    // Try to submit to least-busy worker
    final minQueueIndex = _findMinQueue();
    _workerQueues[minQueueIndex].add(task);
  }

  ScanTask? stealWork(int workerIndex) {
    // If own queue is empty, steal from random worker
    if (_workerQueues[workerIndex].isEmpty) {
      final targetWorker = _random.nextInt(_workerQueues.length);
      if (_workerQueues[targetWorker].isNotEmpty) {
        return _workerQueues[targetWorker].removeLast();
      }
    }
    return null;
  }
}
```

### 2.3 Memory-Mapped File Access

**Large File Scanner (>10MB):**
```dart
// lib/scanner/io/mmap_reader.dart

import 'dart:ffi';
import 'package:ffi/ffi.dart';

class MMapFileReader {
  Pointer<Uint8>? _mappedRegion;
  int _fileSize = 0;

  Future<void> open(String path) async {
    final file = File(path);
    _fileSize = await file.length();

    // Windows: CreateFileMapping + MapViewOfFile
    final hFile = CreateFile(path, GENERIC_READ, FILE_SHARE_READ);
    final hMapFile = CreateFileMapping(hFile, NULL, PAGE_READONLY, 0, 0);
    _mappedRegion = MapViewOfFile(hMapFile, FILE_MAP_READ, 0, 0, _fileSize);
  }

  Uint8List readChunk(int offset, int size) {
    // Zero-copy read from mapped region
    return _mappedRegion!.asTypedList(size, offset: offset);
  }

  void close() {
    if (_mappedRegion != null) {
      UnmapViewOfFile(_mappedRegion!);
      _mappedRegion = null;
    }
  }
}
```

**Benefits:**
- Zero-copy I/O (OS manages paging)
- 3-5x faster for large files
- Reduced memory pressure
- Automatic caching by OS

### 2.4 Streaming File Analysis

**Chunked Processing Pattern:**
```dart
// lib/scanner/streaming/chunk_scanner.dart

class ChunkScanner {
  static const int CHUNK_SIZE = 1024 * 1024; // 1MB

  Stream<ScanEvent> scanFileStream(File file) async* {
    final stream = file.openRead();
    final hasher = SHA256();
    final signatureMatcher = SignatureMatcher();

    await for (final chunk in stream) {
      // Update hash
      hasher.add(chunk);

      // Search for signatures in chunk
      final matches = signatureMatcher.findInChunk(chunk);
      if (matches.isNotEmpty) {
        yield ScanEvent.threatFound(matches);
        return; // Early exit on detection
      }

      // Yield progress
      yield ScanEvent.progress(hasher.bytesProcessed, file.lengthSync());
    }

    yield ScanEvent.complete(hasher.close());
  }
}
```

### 2.5 Queue Management for Scan Requests

**Priority Queue with Backpressure:**
```dart
// lib/scanner/queue/priority_queue.dart

enum ScanPriority { CRITICAL, HIGH, NORMAL, LOW }

class ScanQueue {
  final Map<ScanPriority, Queue<ScanRequest>> _queues = {
    ScanPriority.CRITICAL: Queue(),
    ScanPriority.HIGH: Queue(),
    ScanPriority.NORMAL: Queue(),
    ScanPriority.LOW: Queue(),
  };

  int _queueSize = 0;
  static const int MAX_QUEUE_SIZE = 10000;

  Future<void> enqueue(ScanRequest request) async {
    if (_queueSize >= MAX_QUEUE_SIZE) {
      // Backpressure: pause file discovery
      await _applyBackpressure();
    }

    _queues[request.priority]!.add(request);
    _queueSize++;
  }

  ScanRequest? dequeue() {
    // Dequeue highest priority first
    for (final priority in ScanPriority.values) {
      if (_queues[priority]!.isNotEmpty) {
        _queueSize--;
        return _queues[priority]!.removeFirst();
      }
    }
    return null;
  }
}
```

---

## 3. ML INFERENCE PERFORMANCE OPTIMIZATION

### 3.1 TensorFlow Lite Optimization (<67ms target)

**Model Optimization Pipeline:**

```dart
// lib/ml/inference/optimized_model.dart

class OptimizedMLModel {
  late Interpreter _interpreter;
  late List<List<double>> _inputBuffer;
  late List<List<double>> _outputBuffer;

  Future<void> initialize() async {
    // Load quantized INT8 model (4x smaller, 2-3x faster)
    final modelData = await _loadQuantizedModel();

    _interpreter = Interpreter.fromBuffer(modelData,
      options: InterpreterOptions()
        ..threads = 2  // Dedicate 2 threads for inference
        ..useNnApiDelegate = true  // Android NNAPI
        ..useGpuDelegate = true    // GPU acceleration
    );

    // Pre-allocate buffers to avoid GC
    _inputBuffer = List.generate(BATCH_SIZE,
      (_) => List<double>.filled(FEATURE_DIM, 0.0));
    _outputBuffer = List.generate(BATCH_SIZE,
      (_) => List<double>.filled(NUM_CLASSES, 0.0));
  }

  Future<List<MLResult>> inferBatch(List<FeatureVector> features) async {
    final batchSize = features.length;

    // Copy features to input buffer (zero-copy if possible)
    for (int i = 0; i < batchSize; i++) {
      _inputBuffer[i].setAll(0, features[i].values);
    }

    // Run inference
    final stopwatch = Stopwatch()..start();
    _interpreter.run(_inputBuffer.sublist(0, batchSize),
                     _outputBuffer.sublist(0, batchSize));
    final inferenceTime = stopwatch.elapsedMilliseconds;

    // Log slow inferences
    if (inferenceTime > 67) {
      _logger.warning('Slow inference: ${inferenceTime}ms for $batchSize files');
    }

    return _parseResults(_outputBuffer, batchSize);
  }
}
```

**Optimization Techniques:**

1. **Model Quantization:**
   - INT8 quantization: 4x size reduction, 2-3x speedup
   - Dynamic range quantization for weights
   - Full integer quantization for activations
   - Post-training quantization workflow

2. **Model Architecture:**
   - Efficient architecture: MobileNetV3 or EfficientNet-Lite
   - Pruning: Remove 30-40% of weights with <1% accuracy loss
   - Knowledge distillation: Teacher (large) → Student (small)
   - Target: <2MB model size, <10M parameters

3. **Hardware Acceleration:**
   - GPU delegate for NVIDIA/AMD GPUs (5-10x speedup)
   - NNAPI delegate for Android (when ported)
   - AVX2/AVX-512 SIMD instructions on CPU
   - Fallback to CPU for compatibility

### 3.2 Model Caching Strategies

**Three-Tier Cache Architecture:**

```dart
// lib/ml/cache/model_cache.dart

class ModelCache {
  // L1: In-memory result cache (recent inferences)
  final LRUCache<String, MLResult> _resultCache =
    LRUCache(maxSize: 10000); // ~1MB

  // L2: Feature vector cache (expensive to extract)
  final LRUCache<String, FeatureVector> _featureCache =
    LRUCache(maxSize: 50000); // ~400MB

  // L3: Disk-based cache (persistent across restarts)
  late final HiveBox<CachedResult> _persistentCache;

  Future<MLResult?> get(String fileHash) async {
    // L1 lookup
    final l1Result = _resultCache.get(fileHash);
    if (l1Result != null) return l1Result;

    // L3 lookup (skip L2 for result)
    final l3Result = await _persistentCache.get(fileHash);
    if (l3Result != null && !l3Result.isExpired()) {
      _resultCache.put(fileHash, l3Result.result);
      return l3Result.result;
    }

    return null;
  }

  void put(String fileHash, MLResult result, FeatureVector features) {
    _resultCache.put(fileHash, result);
    _featureCache.put(fileHash, features);
    _persistentCache.put(fileHash, CachedResult(result, DateTime.now()));
  }
}
```

**Cache Invalidation Strategy:**
- Result cache TTL: 7 days (signature updates)
- Feature cache: Invalidate on file modification
- Persistent cache: 30 day TTL, max 100K entries (~500MB)
- LRU eviction with size-aware policy

### 3.3 Feature Extraction Pipeline Optimization

**Parallel Feature Extraction:**

```dart
// lib/ml/features/feature_extractor.dart

class FeatureExtractor {
  static const int FEATURE_DIM = 2000;

  Future<FeatureVector> extract(File file) async {
    final features = Float32List(FEATURE_DIM);

    // Run extractors in parallel
    final results = await Future.wait([
      _extractPEFeatures(file),      // 500 features
      _extractStringFeatures(file),  // 800 features
      _extractByteHistogram(file),   // 256 features
      _extractEntropyFeatures(file), // 200 features
      _extractHeaderFeatures(file),  // 244 features
    ]);

    // Concatenate feature vectors
    int offset = 0;
    for (final result in results) {
      features.setRange(offset, offset + result.length, result);
      offset += result.length;
    }

    return FeatureVector(features);
  }

  // Optimized PE feature extraction
  Future<Float32List> _extractPEFeatures(File file) async {
    final bytes = await file.readAsBytes();
    final pe = PEParser(bytes);

    return Float32List.fromList([
      pe.numberOfSections.toDouble(),
      pe.sizeOfCode.toDouble(),
      pe.addressOfEntryPoint.toDouble(),
      // ... 497 more features
    ]);
  }
}
```

**Feature Extraction Optimizations:**
- Parse file once, extract all features in single pass
- Use SIMD for byte histogram (AVX2: 8x speedup)
- Cache parsed PE headers (expensive to parse)
- Stream-based string extraction (avoid loading entire file)
- Normalize features during extraction (avoid second pass)

### 3.4 Batch Inference Strategy

**Adaptive Batch Sizing:**

```dart
// lib/ml/inference/batch_strategy.dart

class AdaptiveBatcher {
  int _currentBatchSize = 10;
  final List<double> _latencyHistory = [];

  int getOptimalBatchSize() {
    if (_latencyHistory.length < 10) {
      return _currentBatchSize; // Warmup phase
    }

    final avgLatency = _latencyHistory.average();
    final targetLatency = 67.0; // ms per file

    if (avgLatency < targetLatency * 0.8) {
      // We have headroom - increase batch size
      _currentBatchSize = min(_currentBatchSize + 2, 20);
    } else if (avgLatency > targetLatency * 1.2) {
      // Too slow - decrease batch size
      _currentBatchSize = max(_currentBatchSize - 2, 5);
    }

    return _currentBatchSize;
  }

  void recordLatency(int batchSize, int latencyMs) {
    final perFileLatency = latencyMs / batchSize;
    _latencyHistory.add(perFileLatency);

    // Keep last 100 measurements
    if (_latencyHistory.length > 100) {
      _latencyHistory.removeAt(0);
    }
  }
}
```

**Batch Processing Benefits:**
- Amortize model loading overhead
- Better GPU utilization (parallelism)
- Reduce overhead from isolate communication
- 3-5x throughput improvement vs. single inference

### 3.5 GPU Acceleration Implementation

**GPU Delegate Configuration:**

```dart
// lib/ml/gpu/gpu_accelerator.dart

class GPUAccelerator {
  static Future<bool> isGPUAvailable() async {
    // Check for CUDA, DirectML, or OpenCL support
    final gpuInfo = await _queryGPUInfo();
    return gpuInfo.hasSupportedGPU;
  }

  static GpuDelegateV2? createGPUDelegate() {
    return GpuDelegateV2(
      options: GpuDelegateOptionsV2(
        inferencePreference: TfLiteGpuInferenceUsage.fastSingleAnswer,
        inferencePriority1: TfLiteGpuInferencePriority.minLatency,
        inferencePriority2: TfLiteGpuInferencePriority.maxPrecision,
        isPrecisionLossAllowed: true, // Allow FP16 for 2x speedup
      ),
    );
  }
}
```

**Expected Speedups:**
- CPU (AVX2): ~100ms per file
- GPU (integrated): ~30-40ms per file (2.5x)
- GPU (discrete): ~15-20ms per file (5-7x)
- Fallback: CPU with multi-threading

---

## 4. REAL-TIME MONITORING PERFORMANCE

### 4.1 Windows File System Watchers Optimization

**Efficient FileSystemWatcher Implementation:**

```dart
// lib/monitor/fs/optimized_watcher.dart

import 'dart:io';
import 'package:path/path.dart' as path;

class OptimizedFileSystemWatcher {
  final Map<String, FileSystemWatcher> _watchers = {};
  final StreamController<FileSystemEvent> _eventController;

  void watchDirectory(String dir) {
    final watcher = Directory(dir).watch(
      events: FileSystemEvent.create | FileSystemEvent.modify,
      recursive: false, // Non-recursive for performance
    );

    _watchers[dir] = watcher;

    // Apply filtering and debouncing
    watcher
      .where(_shouldMonitorFile)
      .transform(DebouncingTransformer(Duration(milliseconds: 100)))
      .listen(_eventController.add);
  }

  bool _shouldMonitorFile(FileSystemEvent event) {
    final filePath = event.path;

    // Filter by extension
    final ext = path.extension(filePath).toLowerCase();
    if (!_MONITORED_EXTENSIONS.contains(ext)) {
      return false;
    }

    // Filter temporary files
    if (path.basename(filePath).startsWith('.') ||
        filePath.contains('\\Temp\\')) {
      return false;
    }

    return true;
  }
}
```

**Optimization Techniques:**

1. **Selective Monitoring:**
   - Monitor high-risk directories only (Downloads, AppData, Startup)
   - Exclude system directories (Windows, ProgramData)
   - Filter by extension whitelist (`.exe`, `.dll`, `.ps1`, `.bat`)
   - Ignore temporary files and build artifacts

2. **Event Coalescing:**
   - Batch rapid file changes (100ms window)
   - Deduplicate events (same file, same operation)
   - Delay scan trigger (wait for write completion)
   - Aggregate multiple modifications into single scan

3. **Priority-Based Processing:**
   - CRITICAL: Startup folders, registry run keys
   - HIGH: Downloads folder, browser extensions
   - NORMAL: Documents, Desktop
   - LOW: Archive folders, backups

### 4.2 Event Filtering and Debouncing

**Smart Event Filtering:**

```dart
// lib/monitor/filtering/event_filter.dart

class SmartEventFilter {
  final Map<String, DateTime> _lastEventTime = {};
  final Map<String, int> _eventCounter = {};

  static const Duration DEBOUNCE_WINDOW = Duration(milliseconds: 500);
  static const int BURST_THRESHOLD = 10;

  bool shouldProcess(FileSystemEvent event) {
    final path = event.path;
    final now = DateTime.now();

    // Check debounce window
    final lastTime = _lastEventTime[path];
    if (lastTime != null && now.difference(lastTime) < DEBOUNCE_WINDOW) {
      _eventCounter[path] = (_eventCounter[path] ?? 0) + 1;

      // Burst detection (possible compilation/unpacking)
      if (_eventCounter[path]! > BURST_THRESHOLD) {
        // Defer scan until activity settles
        return false;
      }
    } else {
      _eventCounter[path] = 0;
    }

    _lastEventTime[path] = now;
    return true;
  }
}
```

**Debouncing Strategy:**
- File creation: Immediate scan (after write completion)
- File modification: Debounce 500ms (wait for final save)
- Burst activity: Aggregate and scan once
- Write completion detection: Monitor file handle closure

### 4.3 Background Monitoring Efficiency

**Low-Overhead Monitoring Architecture:**

```dart
// lib/monitor/background/efficient_monitor.dart

class EfficientBackgroundMonitor {
  late final Isolate _monitorIsolate;
  final StreamController<MonitorEvent> _events = StreamController.broadcast();

  Future<void> start() async {
    final receivePort = ReceivePort();

    _monitorIsolate = await Isolate.spawn(
      _monitorWorker,
      receivePort.sendPort,
      debugName: 'FileSystemMonitor',
    );

    receivePort.listen((event) {
      _events.add(event as MonitorEvent);
    });
  }

  static void _monitorWorker(SendPort mainSendPort) async {
    // Run at below-normal priority to avoid impacting system
    Process.setThreadPriority(ThreadPriority.LOW);

    final watcher = OptimizedFileSystemWatcher();

    // Monitor critical directories
    for (final dir in MONITORED_DIRECTORIES) {
      watcher.watchDirectory(dir);
    }

    // Event loop with adaptive polling
    await for (final event in watcher.events) {
      // Yield to other processes periodically
      await Future.delayed(Duration.zero);
      mainSendPort.send(MonitorEvent.fromFileSystemEvent(event));
    }
  }
}
```

**Resource Usage Targets:**
- CPU: <2% average, <5% burst
- Memory: <20MB for monitoring isolate
- Disk I/O: <1 MB/s (event metadata only)
- Network: 0 (local only)

### 4.4 Startup Scan Optimization

**Intelligent Startup Scan:**

```dart
// lib/scanner/startup/optimized_startup.dart

class OptimizedStartupScanner {
  Future<void> performStartupScan() async {
    // Phase 1: Quick critical scan (0-5 seconds)
    await _scanCriticalLocations();

    // Phase 2: Background full scan (deferred, low priority)
    Future.delayed(Duration(seconds: 30), () {
      _scheduleBackgroundFullScan();
    });
  }

  Future<void> _scanCriticalLocations() async {
    final criticalPaths = [
      // Startup folders
      r'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Startup',
      r'%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup',

      // Recently modified executables (last 24h)
      ...await _findRecentExecutables(Duration(hours: 24)),

      // Registry run keys
      ...await _scanRegistryAutorun(),
    ];

    await ScanPipeline.instance.scanPaths(
      criticalPaths,
      priority: ScanPriority.CRITICAL,
    );
  }

  Future<List<String>> _findRecentExecutables(Duration window) async {
    final now = DateTime.now();
    final cutoff = now.subtract(window);

    // Use Windows Search index for fast lookup
    return WindowsSearchIndex.query(
      fileType: ['.exe', '.dll', '.sys'],
      modifiedAfter: cutoff,
      maxResults: 500,
    );
  }
}
```

**Startup Optimization Techniques:**
- Lazy initialization: Defer non-critical components
- Parallel initialization: Start UI and scanner concurrently
- Progressive enhancement: Show UI before scan completes
- Cache warmup: Preload ML model in background
- Startup telemetry: Track and optimize slow code paths

### 4.5 Registry Monitoring without Performance Impact

**Efficient Registry Watching:**

```dart
// lib/monitor/registry/registry_monitor.dart

import 'dart:ffi';
import 'package:win32/win32.dart';

class RegistryMonitor {
  final List<int> _monitoredKeys = [];

  Future<void> startMonitoring() async {
    final keysToWatch = [
      r'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run',
      r'HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Run',
      r'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\RunOnce',
      // ... other autorun keys
    ];

    for (final keyPath in keysToWatch) {
      _monitorKey(keyPath);
    }
  }

  void _monitorKey(String keyPath) {
    final hKey = _openRegistryKey(keyPath);

    // Use RegNotifyChangeKeyValue for efficient monitoring
    final hEvent = CreateEvent(nullptr, TRUE, FALSE, nullptr);

    RegNotifyChangeKeyValue(
      hKey,
      FALSE, // Don't watch subtree
      REG_NOTIFY_CHANGE_LAST_SET, // Only value changes
      hEvent,
      TRUE, // Async notification
    );

    // Monitor event in separate isolate
    _monitorEventHandle(hEvent, keyPath);
  }

  Future<void> _monitorEventHandle(int hEvent, String keyPath) async {
    while (true) {
      final result = WaitForSingleObject(hEvent, INFINITE);

      if (result == WAIT_OBJECT_0) {
        // Registry key changed - scan affected executables
        await _scanRegistryValue(keyPath);

        // Re-arm notification
        ResetEvent(hEvent);
      }
    }
  }
}
```

**Registry Monitoring Optimization:**
- Monitor only autorun keys (10-15 keys total)
- Use event-driven API (no polling)
- Scan only changed values (not entire registry)
- Debounce rapid changes (installer activity)
- Background isolate (zero UI impact)

---

## 5. SYSTEM INTEGRATION OPTIMIZATION

### 5.1 Windows API Call Optimization

**FFI Bridge Performance:**

```dart
// lib/platform/windows/ffi_bridge.dart

import 'dart:ffi';
import 'package:ffi/ffi.dart';

class OptimizedWin32Bridge {
  late final DynamicLibrary kernel32;
  late final DynamicLibrary advapi32;

  // Cache frequently-used function pointers
  late final Pointer<NativeFunction<GetFileAttributesFunc>> _GetFileAttributes;
  late final Pointer<NativeFunction<ReadFileFunc>> _ReadFile;
  late final Pointer<NativeFunction<GetFileSizeFunc>> _GetFileSize;

  OptimizedWin32Bridge() {
    kernel32 = DynamicLibrary.open('kernel32.dll');
    advapi32 = DynamicLibrary.open('advapi32.dll');

    // Lookup and cache function pointers at initialization
    _GetFileAttributes = kernel32.lookup('GetFileAttributesW');
    _ReadFile = kernel32.lookup('ReadFile');
    _GetFileSize = kernel32.lookup('GetFileSizeEx');
  }

  // Use cached function pointers (avoid repeated lookups)
  int getFileAttributes(String path) {
    final pathPtr = path.toNativeUtf16();
    try {
      return _GetFileAttributes.asFunction<int Function(Pointer<Utf16>)>()(pathPtr);
    } finally {
      malloc.free(pathPtr);
    }
  }

  // Batch API calls to reduce FFI overhead
  Future<List<FileInfo>> getFileInfoBatch(List<String> paths) async {
    final results = <FileInfo>[];

    // Allocate buffers once for entire batch
    final buffer = malloc<WIN32_FILE_ATTRIBUTE_DATA>();

    try {
      for (final path in paths) {
        final pathPtr = path.toNativeUtf16();

        if (GetFileAttributesEx(pathPtr, buffer) != 0) {
          results.add(FileInfo.fromNative(buffer));
        }

        malloc.free(pathPtr);
      }
    } finally {
      malloc.free(buffer);
    }

    return results;
  }
}
```

**FFI Optimization Techniques:**
- Cache DynamicLibrary handles (one-time lookup)
- Cache function pointers (avoid repeated lookups)
- Batch API calls (reduce FFI boundary crossings)
- Reuse allocated buffers (reduce malloc/free calls)
- Use native types (avoid conversion overhead)
- Minimize string conversions (UTF-8 ↔ UTF-16)

### 5.2 Platform Channel Performance

**Efficient Method Channel:**

```dart
// lib/platform/channels/optimized_channel.dart

class OptimizedPlatformChannel {
  static const MethodChannel _channel = MethodChannel('sentinel/native');

  // Cache for frequent queries
  final Map<String, dynamic> _resultCache = {};
  final Set<String> _pendingCalls = {};

  Future<T?> invokeMethodCached<T>(String method, [dynamic args]) async {
    final cacheKey = '$method:${args.toString()}';

    // Check cache
    if (_resultCache.containsKey(cacheKey)) {
      return _resultCache[cacheKey] as T?;
    }

    // Deduplicate concurrent calls
    if (_pendingCalls.contains(cacheKey)) {
      return _waitForPendingCall<T>(cacheKey);
    }

    _pendingCalls.add(cacheKey);

    try {
      final result = await _channel.invokeMethod<T>(method, args);
      _resultCache[cacheKey] = result;
      return result;
    } finally {
      _pendingCalls.remove(cacheKey);
    }
  }

  // Batch method calls to reduce overhead
  Future<List<T>> invokeBatch<T>(String method, List<dynamic> argsList) async {
    final batchArgs = {'batch': argsList};
    final results = await _channel.invokeMethod<List>('${method}Batch', batchArgs);
    return results?.cast<T>() ?? [];
  }
}
```

**Platform Channel Optimization:**
- Batch calls: Combine multiple requests into single call
- Cache results: Store frequently-accessed data
- Async calls: Use background isolates for heavy operations
- Binary serialization: Use MessageCodec instead of JSON
- Call deduplication: Avoid redundant concurrent calls

### 5.3 System Tray Performance

**Lightweight Tray Implementation:**

```dart
// lib/ui/tray/efficient_tray.dart

import 'package:tray_manager/tray_manager.dart';

class EfficientSystemTray {
  Timer? _updateTimer;
  ThreatLevel _lastThreatLevel = ThreatLevel.SAFE;

  Future<void> initialize() async {
    await trayManager.setIcon('assets/icons/tray_idle.ico');
    await trayManager.setToolTip('Sentinel - Protected');

    // Update tray icon every 5 seconds (not every frame)
    _updateTimer = Timer.periodic(Duration(seconds: 5), (_) {
      _updateTrayStatus();
    });
  }

  void _updateTrayStatus() async {
    final currentLevel = SecurityStatus.instance.threatLevel;

    // Only update icon if status changed
    if (currentLevel != _lastThreatLevel) {
      final icon = _getIconForThreatLevel(currentLevel);
      await trayManager.setIcon(icon);
      _lastThreatLevel = currentLevel;
    }
  }

  String _getIconForThreatLevel(ThreatLevel level) {
    switch (level) {
      case ThreatLevel.SAFE:
        return 'assets/icons/tray_safe.ico';
      case ThreatLevel.WARNING:
        return 'assets/icons/tray_warning.ico';
      case ThreatLevel.CRITICAL:
        return 'assets/icons/tray_critical.ico';
    }
  }

  void dispose() {
    _updateTimer?.cancel();
  }
}
```

**Tray Optimization:**
- Update only on state change (not periodic)
- Use low-resolution icons (<64x64)
- Lazy menu construction (on-demand)
- Minimize tray notifications (avoid spam)
- Resource cleanup on app exit

### 5.4 Background Service Efficiency

**Windows Service Implementation:**

```dart
// lib/service/background_service.dart

class SentinelBackgroundService {
  static const String SERVICE_NAME = 'SentinelProtection';

  Future<void> startService() async {
    if (Platform.isWindows) {
      await _startWindowsService();
    }
  }

  Future<void> _startWindowsService() async {
    // Register service with Windows Service Control Manager
    final serviceConfig = WindowsServiceConfig(
      serviceName: SERVICE_NAME,
      displayName: 'Sentinel Protection Service',
      description: 'Real-time threat protection',
      startType: ServiceStartType.AUTOMATIC,
      serviceType: ServiceType.WIN32_OWN_PROCESS,
    );

    await WindowsServiceManager.install(serviceConfig);
    await WindowsServiceManager.start(SERVICE_NAME);
  }

  // Service main loop (runs in background)
  static void serviceMain(List<String> args) {
    final service = SentinelBackgroundService._internal();

    // Configure for low resource usage
    Process.setThreadPriority(ThreadPriority.BELOW_NORMAL);

    // Run monitoring loop
    service._runMonitoringLoop();
  }

  void _runMonitoringLoop() async {
    while (true) {
      // Check for threats
      await _performQuickScan();

      // Sleep to avoid CPU hogging
      await Future.delayed(Duration(minutes: 5));
    }
  }
}
```

**Service Optimization:**
- Run at below-normal priority
- Use event-driven architecture (not polling)
- Implement adaptive scanning (more frequent when active)
- Memory limit enforcement (<100MB)
- CPU throttling (max 5% average)

### 5.5 Startup Time Optimization

**<3 Second Startup Goal:**

```dart
// lib/app/optimized_startup.dart

class OptimizedStartup {
  Future<void> initialize() async {
    final stopwatch = Stopwatch()..start();

    // Phase 1: Critical path (0-500ms)
    await _initializeCriticalComponents();
    _logger.info('Critical components ready: ${stopwatch.elapsedMilliseconds}ms');

    // Phase 2: Show UI (500-1000ms)
    await _showMainWindow();
    _logger.info('UI visible: ${stopwatch.elapsedMilliseconds}ms');

    // Phase 3: Background initialization (1000-3000ms)
    unawaited(_initializeBackgroundComponents());

    _logger.info('Total startup time: ${stopwatch.elapsedMilliseconds}ms');
  }

  Future<void> _initializeCriticalComponents() async {
    await Future.wait([
      _loadConfiguration(),
      _initializeDatabase(),
      _loadSignatureCache(),
    ]);
  }

  Future<void> _showMainWindow() async {
    // Show window before all components are ready
    await WindowManager.show();

    // Display loading screen while background init continues
    await Navigator.push(LoadingScreen());
  }

  Future<void> _initializeBackgroundComponents() async {
    // These can load after UI is visible
    await Future.wait([
      _loadMLModel(),
      _initializeFileMonitor(),
      _checkForUpdates(),
      _loadYaraRules(),
    ]);

    // Transition from loading screen to dashboard
    Navigator.replace(DashboardScreen());
  }
}
```

**Startup Optimization Strategies:**

1. **Lazy Loading:**
   - Load only essential components initially
   - Defer ML model loading until first scan
   - Load UI assets on-demand
   - Cache splash screen for instant display

2. **Parallel Initialization:**
   - Use `Future.wait()` for independent tasks
   - Multi-threaded native initialization
   - Async database initialization
   - Background asset preloading

3. **Progressive Enhancement:**
   - Show UI before all features are ready
   - Enable features as they initialize
   - Display loading indicators for pending components
   - Cache previous session state for instant restore

4. **Performance Budget:**
   - Critical path: <500ms (config, DB, cache)
   - UI rendering: <1000ms (show window)
   - Background init: <3000ms (ML, monitoring, updates)
   - Total: <3000ms to fully operational state

---

## 6. MEMORY MANAGEMENT STRATEGY

### 6.1 Peak Memory Constraints

**Memory Budget Allocation:**

```dart
// lib/core/memory/memory_budget.dart

class MemoryBudget {
  static const int IDLE_BUDGET = 100 * 1024 * 1024; // 100MB
  static const int ACTIVE_BUDGET = 500 * 1024 * 1024; // 500MB

  static const Map<ComponentType, int> COMPONENT_BUDGETS = {
    ComponentType.UI: 50 * 1024 * 1024,         // 50MB
    ComponentType.SCANNER: 200 * 1024 * 1024,    // 200MB
    ComponentType.ML_MODEL: 100 * 1024 * 1024,   // 100MB
    ComponentType.FILE_CACHE: 50 * 1024 * 1024,  // 50MB
    ComponentType.MONITOR: 20 * 1024 * 1024,     // 20MB
    ComponentType.DATABASE: 30 * 1024 * 1024,    // 30MB
    ComponentType.OTHER: 50 * 1024 * 1024,       // 50MB
  };

  static Future<void> enforceMemoryLimits() async {
    final currentUsage = await _getMemoryUsage();

    if (currentUsage > ACTIVE_BUDGET) {
      _logger.warning('Memory limit exceeded: ${currentUsage ~/ 1024 / 1024}MB');
      await _performMemoryCleanup();
    }
  }

  static Future<void> _performMemoryCleanup() async {
    // Clear caches
    await CacheManager.instance.evictLRU(0.3); // Evict 30% of cache

    // Force garbage collection
    await _forceGC();

    // Release unnecessary buffers
    BufferPool.instance.releaseIdleBuffers();
  }
}
```

**Memory Monitoring:**

```dart
// lib/core/memory/memory_monitor.dart

class MemoryMonitor {
  Timer? _monitorTimer;
  final List<int> _usageHistory = [];

  void startMonitoring() {
    _monitorTimer = Timer.periodic(Duration(seconds: 10), (_) {
      _checkMemoryUsage();
    });
  }

  Future<void> _checkMemoryUsage() async {
    final usage = await _getMemoryUsage();
    _usageHistory.add(usage);

    // Keep last 100 measurements (16 minutes)
    if (_usageHistory.length > 100) {
      _usageHistory.removeAt(0);
    }

    // Detect memory leaks
    if (_isMemoryLeaking()) {
      _logger.error('Possible memory leak detected!');
      await _captureHeapSnapshot();
    }
  }

  bool _isMemoryLeaking() {
    if (_usageHistory.length < 10) return false;

    // Check if memory is monotonically increasing
    final recent = _usageHistory.sublist(_usageHistory.length - 10);
    for (int i = 1; i < recent.length; i++) {
      if (recent[i] <= recent[i - 1]) return false;
    }

    // Memory increased 10 times in a row - likely a leak
    return true;
  }
}
```

### 6.2 Garbage Collection Optimization

**Proactive GC Management:**

```dart
// lib/core/memory/gc_optimizer.dart

class GCOptimizer {
  static Future<void> forceMinorGC() async {
    // Trigger minor GC using RawReceivePort trick
    final port = RawReceivePort();
    port.close();
  }

  static Future<void> optimizeForScanning() async {
    // Before large batch scan, trigger GC to free memory
    await forceMinorGC();

    // Hint to VM: we're about to allocate a lot
    // (no direct API, but clearing caches helps)
    await _clearTransientCaches();
  }

  static Future<void> optimizeAfterScanning() async {
    // After scan, trigger GC to reclaim temp allocations
    await forceMinorGC();

    // Wait for GC to complete
    await Future.delayed(Duration(milliseconds: 100));
  }

  static void configureVMFlags() {
    // Set via flutter run --dart-vm-flags
    // --no-concurrent-gc (for lower latency)
    // --old-gen-heap-size=512 (limit heap growth)
    // --scavenger-tasks=2 (parallel GC)
  }
}
```

**GC-Friendly Coding Patterns:**

```dart
// GOOD: Reuse objects
class ScanResultPool {
  final Queue<ScanResult> _pool = Queue();

  ScanResult acquire() {
    if (_pool.isNotEmpty) {
      return _pool.removeFirst()..reset();
    }
    return ScanResult();
  }

  void release(ScanResult result) {
    _pool.add(result);
  }
}

// BAD: Create new objects in hot loops
for (final file in files) {
  final result = ScanResult(); // Allocates every iteration!
  // ...
}

// GOOD: Pre-allocate and reuse
final result = ScanResult();
for (final file in files) {
  result.reset();
  // ...
}
```

### 6.3 Memory Pools for Frequent Allocations

**Typed Object Pools:**

```dart
// lib/core/memory/object_pools.dart

class ObjectPool<T> {
  final Queue<T> _available = Queue();
  final T Function() _factory;
  final void Function(T)? _reset;
  final int _maxSize;

  ObjectPool(this._factory, {void Function(T)? reset, int maxSize = 1000})
      : _reset = reset,
        _maxSize = maxSize;

  T acquire() {
    if (_available.isNotEmpty) {
      return _available.removeFirst();
    }
    return _factory();
  }

  void release(T obj) {
    if (_available.length >= _maxSize) {
      return; // Pool full, let GC handle it
    }

    _reset?.call(obj);
    _available.add(obj);
  }

  void clear() {
    _available.clear();
  }
}

// Usage example
class ScannerPools {
  static final scanResults = ObjectPool<ScanResult>(
    () => ScanResult(),
    reset: (r) => r.reset(),
    maxSize: 500,
  );

  static final fileMetadata = ObjectPool<FileMetadata>(
    () => FileMetadata(),
    reset: (m) => m.reset(),
    maxSize: 1000,
  );

  static final byteBuffers = ObjectPool<Uint8List>(
    () => Uint8List(1024 * 1024), // 1MB
    reset: (b) => b.fillRange(0, b.length, 0),
    maxSize: 50,
  );
}
```

**Pool Benefits:**
- Reduce allocation pressure (10-100x fewer allocations)
- Reduce GC pauses (fewer objects to collect)
- Improve cache locality (reused objects stay warm)
- Predictable memory usage (capped pool size)

### 6.4 Large File Handling without Memory Spikes

**Streaming Large File Scanner:**

```dart
// lib/scanner/large_file/streaming_scanner.dart

class StreamingLargeFileScanner {
  static const int CHUNK_SIZE = 1024 * 1024; // 1MB
  static const int MAX_CHUNKS_IN_MEMORY = 5; // 5MB max

  Future<ScanResult> scanLargeFile(File file) async {
    final fileSize = await file.length();

    if (fileSize > 100 * 1024 * 1024) {
      // Use memory-mapped I/O for very large files
      return _scanWithMMap(file);
    }

    return _scanWithStreaming(file);
  }

  Future<ScanResult> _scanWithStreaming(File file) async {
    final stream = file.openRead();
    final signatureMatcher = SignatureMatcher();
    final hasher = SHA256();

    // Process in chunks
    await for (final chunk in stream) {
      // Update hash
      hasher.add(chunk);

      // Search for signatures
      final matches = signatureMatcher.scanChunk(chunk);
      if (matches.isNotEmpty) {
        return ScanResult.threat(matches.first);
      }

      // Yield to prevent blocking
      await Future.delayed(Duration.zero);
    }

    return ScanResult.clean(hasher.close());
  }

  Future<ScanResult> _scanWithMMap(File file) async {
    final mmapReader = MMapFileReader();
    await mmapReader.open(file.path);

    try {
      final fileSize = await file.length();
      int offset = 0;

      while (offset < fileSize) {
        final chunkSize = min(CHUNK_SIZE, fileSize - offset);
        final chunk = mmapReader.readChunk(offset, chunkSize);

        // Process chunk without copying
        final result = _processChunk(chunk);
        if (result.isThreat) return result;

        offset += chunkSize;
      }

      return ScanResult.clean();
    } finally {
      mmapReader.close();
    }
  }
}
```

**Large File Strategies:**
- Files <10MB: Load into memory
- Files 10-100MB: Streaming with chunks
- Files >100MB: Memory-mapped I/O
- Files >1GB: Skip or sample-based scanning

### 6.5 Memory Leak Prevention and Monitoring

**Leak Detection System:**

```dart
// lib/core/memory/leak_detector.dart

class LeakDetector {
  static final Map<String, WeakReference<Object>> _trackedObjects = {};
  static final Map<String, int> _allocationCounts = {};

  static void trackAllocation(String type, Object obj) {
    final id = '${type}_${_allocationCounts[type] ?? 0}';
    _trackedObjects[id] = WeakReference(obj);
    _allocationCounts[type] = (_allocationCounts[type] ?? 0) + 1;
  }

  static Future<LeakReport> detectLeaks() async {
    // Force GC to clear unreachable objects
    await GCOptimizer.forceMinorGC();
    await Future.delayed(Duration(seconds: 1));

    final leaks = <String, int>{};

    for (final entry in _trackedObjects.entries) {
      final obj = entry.value.target;
      if (obj != null) {
        // Object still alive - might be a leak
        final type = entry.key.split('_').first;
        leaks[type] = (leaks[type] ?? 0) + 1;
      }
    }

    return LeakReport(leaks);
  }
}

// Usage in components
class FileScanner {
  FileScanner() {
    LeakDetector.trackAllocation('FileScanner', this);
  }

  void dispose() {
    // Clean up resources
    _controller?.close();
    _subscription?.cancel();
  }
}
```

**Common Leak Sources & Fixes:**

1. **Stream Subscriptions:**
```dart
// BAD
class MyWidget extends StatefulWidget {
  @override
  void initState() {
    scanStream.listen((result) { ... }); // Never cancelled!
  }
}

// GOOD
class MyWidget extends StatefulWidget {
  StreamSubscription? _subscription;

  @override
  void initState() {
    _subscription = scanStream.listen((result) { ... });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
```

2. **Timers:**
```dart
// BAD
Timer.periodic(Duration(seconds: 1), (timer) { ... }); // Never cancelled!

// GOOD
Timer? _timer;
_timer = Timer.periodic(Duration(seconds: 1), (timer) { ... });

@override
void dispose() {
  _timer?.cancel();
  super.dispose();
}
```

3. **Event Listeners:**
```dart
// BAD
EventBus.instance.on<ScanEvent>().listen(...); // Never removed!

// GOOD
StreamSubscription? _eventSub;
_eventSub = EventBus.instance.on<ScanEvent>().listen(...);

@override
void dispose() {
  _eventSub?.cancel();
  super.dispose();
}
```

**Automated Leak Detection:**
- Run leak detector every 5 minutes in debug mode
- Log warning if object count grows >20% over 5 minutes
- Capture heap snapshot for offline analysis
- Use `flutter --analyze` to catch common patterns

---

## 7. PROFILING AND BENCHMARKING

### 7.1 Performance Metrics to Track

**Key Performance Indicators (KPIs):**

```dart
// lib/core/metrics/performance_metrics.dart

class PerformanceMetrics {
  // Scanning Metrics
  static final scanThroughput = MetricGauge('scan_throughput_fps');
  static final scanLatency = MetricHistogram('scan_latency_ms');
  static final scanQueueDepth = MetricGauge('scan_queue_depth');

  // UI Metrics
  static final frameRate = MetricGauge('ui_frame_rate');
  static final frameBuildTime = MetricHistogram('frame_build_ms');
  static final jankyFrames = MetricCounter('jank_frames_total');

  // Memory Metrics
  static final heapUsage = MetricGauge('heap_usage_mb');
  static final heapPeak = MetricGauge('heap_peak_mb');
  static final gcPauses = MetricHistogram('gc_pause_ms');

  // ML Metrics
  static final inferenceLatency = MetricHistogram('ml_inference_ms');
  static final modelLoadTime = MetricGauge('model_load_ms');
  static final batchSize = MetricHistogram('ml_batch_size');

  // System Metrics
  static final cpuUsage = MetricGauge('cpu_usage_percent');
  static final diskIO = MetricGauge('disk_io_mbps');
  static final startupTime = MetricGauge('startup_time_ms');

  static void recordScanLatency(Duration latency) {
    scanLatency.observe(latency.inMilliseconds.toDouble());
  }

  static void recordFrameJank(Duration frameTime) {
    if (frameTime.inMilliseconds > 16) {
      jankyFrames.increment();
    }
  }
}
```

**Metrics Collection:**

```dart
// lib/core/metrics/metrics_collector.dart

class MetricsCollector {
  static Timer? _collectionTimer;

  static void startCollection() {
    _collectionTimer = Timer.periodic(Duration(seconds: 10), (_) {
      _collectMetrics();
    });
  }

  static Future<void> _collectMetrics() async {
    // Memory metrics
    final memInfo = await _getMemoryInfo();
    PerformanceMetrics.heapUsage.set(memInfo.heapUsage / 1024 / 1024);
    PerformanceMetrics.heapPeak.set(memInfo.heapPeak / 1024 / 1024);

    // CPU metrics
    final cpuInfo = await _getCPUInfo();
    PerformanceMetrics.cpuUsage.set(cpuInfo.usagePercent);

    // Scan queue depth
    final queueDepth = ScanQueue.instance.depth;
    PerformanceMetrics.scanQueueDepth.set(queueDepth.toDouble());
  }

  static Map<String, dynamic> exportMetrics() {
    return {
      'scan_throughput': PerformanceMetrics.scanThroughput.value,
      'avg_scan_latency': PerformanceMetrics.scanLatency.average,
      'p95_scan_latency': PerformanceMetrics.scanLatency.percentile(0.95),
      'frame_rate': PerformanceMetrics.frameRate.value,
      'jank_rate': PerformanceMetrics.jankyFrames.value / _totalFrames,
      'heap_usage_mb': PerformanceMetrics.heapUsage.value,
      'cpu_usage': PerformanceMetrics.cpuUsage.value,
    };
  }
}
```

### 7.2 Dart DevTools Integration

**DevTools Performance Workflow:**

```dart
// lib/core/profiling/devtools_integration.dart

class DevToolsIntegration {
  static void enableProfiling() {
    // Enable timeline events for DevTools
    Timeline.startSync('AppInitialization');
    // ... app initialization code
    Timeline.finishSync();
  }

  static void profileScanOperation(String fileHash) {
    Timeline.startSync('ScanFile', arguments: {'hash': fileHash});
    // ... scanning code
    Timeline.finishSync();
  }

  static Future<void> captureSnapshot() async {
    // Capture heap snapshot for memory analysis
    final snapshot = await _captureHeapSnapshot();
    await File('heap_snapshot.json').writeAsString(snapshot);
  }
}
```

**Profiling Commands:**
```bash
# Run with performance overlay
flutter run --profile --dart-vm-flags="--observe --timeline-streams=Dart,Embedder,GC"

# Connect DevTools
flutter pub global activate devtools
flutter pub global run devtools

# Capture CPU profile
flutter attach --profile
# In DevTools: Performance tab → Record → Stop → Analyze

# Capture memory snapshot
# In DevTools: Memory tab → Snapshot → Diff
```

### 7.3 Custom Benchmarking Harness

**Benchmark Framework:**

```dart
// test/benchmarks/benchmark_harness.dart

abstract class BenchmarkBase {
  final String name;

  BenchmarkBase(this.name);

  void setup() {}
  void teardown() {}
  void run();

  Future<BenchmarkResult> measure({int iterations = 100}) async {
    setup();

    final stopwatch = Stopwatch()..start();

    for (int i = 0; i < iterations; i++) {
      run();
    }

    stopwatch.stop();

    teardown();

    final avgTime = stopwatch.elapsedMicroseconds / iterations;
    return BenchmarkResult(name, avgTime, iterations);
  }
}

// Example benchmark
class SignatureScanBenchmark extends BenchmarkBase {
  late File testFile;
  late SignatureScanner scanner;

  SignatureScanBenchmark() : super('SignatureScan');

  @override
  void setup() {
    testFile = File('test/fixtures/sample.exe');
    scanner = SignatureScanner();
  }

  @override
  void run() {
    scanner.scan(testFile);
  }
}
```

**Benchmark Suite:**

```dart
// test/benchmarks/benchmark_suite.dart

void main() async {
  final benchmarks = [
    SignatureScanBenchmark(),
    HeuristicScanBenchmark(),
    MLInferenceBenchmark(),
    FileIOBenchmark(),
    MemoryAllocationBenchmark(),
  ];

  print('Running benchmark suite...\n');

  for (final benchmark in benchmarks) {
    final result = await benchmark.measure(iterations: 1000);
    print(result.toString());
  }

  print('\nBenchmark suite complete.');
}

// Output:
// SignatureScan: 1.23ms avg (1000 iterations)
// HeuristicScan: 5.67ms avg (1000 iterations)
// MLInference: 34.56ms avg (1000 iterations)
// ...
```

### 7.4 Real-World Performance Testing

**Load Testing Framework:**

```dart
// test/performance/load_test.dart

class LoadTest {
  static Future<void> runScanLoadTest() async {
    final testFiles = await _generateTestFiles(10000);

    print('Starting load test: 10,000 files...');

    final stopwatch = Stopwatch()..start();
    final results = await ScanPipeline.instance.scanBatch(testFiles);
    stopwatch.stop();

    final throughput = testFiles.length / stopwatch.elapsed.inSeconds;
    final avgLatency = stopwatch.elapsedMilliseconds / testFiles.length;

    print('Throughput: ${throughput.toStringAsFixed(1)} files/sec');
    print('Avg Latency: ${avgLatency.toStringAsFixed(1)}ms per file');

    // Verify performance targets
    assert(throughput >= 40, 'Failed throughput target: $throughput < 40 fps');
    assert(avgLatency <= 67, 'Failed latency target: $avgLatency > 67ms');
  }

  static Future<List<File>> _generateTestFiles(int count) async {
    // Generate mix of file types and sizes
    final files = <File>[];

    for (int i = 0; i < count; i++) {
      final size = _randomFileSize();
      final file = await _createTestFile(size);
      files.add(file);
    }

    return files;
  }
}
```

**Stress Testing:**

```dart
// test/performance/stress_test.dart

class StressTest {
  static Future<void> runMemoryStressTest() async {
    print('Starting memory stress test...');

    final initialMemory = await _getMemoryUsage();

    // Scan 100,000 files continuously
    for (int batch = 0; batch < 100; batch++) {
      final files = await _generateTestFiles(1000);
      await ScanPipeline.instance.scanBatch(files);

      final currentMemory = await _getMemoryUsage();
      final memoryGrowth = currentMemory - initialMemory;

      print('Batch $batch: Memory = ${currentMemory ~/ 1024 / 1024}MB '
            '(+${memoryGrowth ~/ 1024 / 1024}MB)');

      // Check for memory leaks
      if (memoryGrowth > 100 * 1024 * 1024) {
        throw Exception('Memory leak detected: ${memoryGrowth ~/ 1024 / 1024}MB growth');
      }
    }

    print('Memory stress test passed!');
  }
}
```

### 7.5 CI/CD Performance Regression Testing

**Automated Performance Tests:**

```yaml
# .github/workflows/performance.yml

name: Performance Tests

on:
  pull_request:
    branches: [main]
  schedule:
    - cron: '0 0 * * *'  # Daily

jobs:
  performance:
    runs-on: windows-latest

    steps:
      - uses: actions/checkout@v3

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.16.0'

      - name: Run Benchmarks
        run: |
          flutter pub get
          flutter test test/benchmarks --profile

      - name: Run Load Tests
        run: |
          flutter test test/performance/load_test.dart --profile

      - name: Compare Results
        run: |
          python scripts/compare_perf.py \
            --baseline baseline_perf.json \
            --current current_perf.json \
            --threshold 10  # 10% regression threshold

      - name: Upload Results
        uses: actions/upload-artifact@v3
        with:
          name: performance-results
          path: perf_results.json
```

**Performance Comparison Script:**

```python
# scripts/compare_perf.py

import json
import sys

def compare_performance(baseline_file, current_file, threshold_percent):
    with open(baseline_file) as f:
        baseline = json.load(f)

    with open(current_file) as f:
        current = json.load(f)

    regressions = []

    for metric, current_value in current.items():
        baseline_value = baseline.get(metric)
        if baseline_value is None:
            continue

        change_percent = ((current_value - baseline_value) / baseline_value) * 100

        if change_percent > threshold_percent:
            regressions.append({
                'metric': metric,
                'baseline': baseline_value,
                'current': current_value,
                'regression': f'{change_percent:.1f}%'
            })

    if regressions:
        print('❌ Performance regressions detected:')
        for reg in regressions:
            print(f"  {reg['metric']}: {reg['baseline']} → {reg['current']} "
                  f"({reg['regression']})")
        sys.exit(1)
    else:
        print('✅ No performance regressions detected')

if __name__ == '__main__':
    # Usage: python compare_perf.py --baseline baseline.json --current current.json --threshold 10
    compare_performance(sys.argv[2], sys.argv[4], float(sys.argv[6]))
```

---

## 8. SYSTEM RESOURCE MONITORING

### 8.1 Real-Time Resource Tracking

**System Monitor Dashboard:**

```dart
// lib/core/monitoring/system_monitor.dart

class SystemMonitor {
  static final instance = SystemMonitor._();
  SystemMonitor._();

  final StreamController<SystemMetrics> _metricsController =
    StreamController.broadcast();

  Stream<SystemMetrics> get metrics => _metricsController.stream;

  Timer? _monitorTimer;

  void startMonitoring() {
    _monitorTimer = Timer.periodic(Duration(seconds: 1), (_) async {
      final metrics = await _collectSystemMetrics();
      _metricsController.add(metrics);
    });
  }

  Future<SystemMetrics> _collectSystemMetrics() async {
    final cpuUsage = await _getCPUUsage();
    final memoryUsage = await _getMemoryUsage();
    final diskIO = await _getDiskIO();
    final networkIO = await _getNetworkIO();

    return SystemMetrics(
      cpuPercent: cpuUsage,
      memoryMB: memoryUsage ~/ 1024 / 1024,
      diskReadMBps: diskIO.readMBps,
      diskWriteMBps: diskIO.writeMBps,
      networkSentKbps: networkIO.sentKbps,
      networkRecvKbps: networkIO.recvKbps,
      timestamp: DateTime.now(),
    );
  }

  Future<double> _getCPUUsage() async {
    // Windows: Use PDH (Performance Data Helper) API
    final query = PdhQuery();
    final counter = query.addCounter(r'\Processor(_Total)\% Processor Time');

    await Future.delayed(Duration(milliseconds: 100));
    query.collect();

    return counter.getValue();
  }

  void stopMonitoring() {
    _monitorTimer?.cancel();
  }
}
```

**Resource Usage UI Widget:**

```dart
// lib/ui/widgets/resource_monitor_widget.dart

class ResourceMonitorWidget extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SystemMetrics>(
      stream: SystemMonitor.instance.metrics,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return CircularProgressIndicator();

        final metrics = snapshot.data!;

        return Column(
          children: [
            _buildMetricRow('CPU', metrics.cpuPercent, '%',
              threshold: 25.0),
            _buildMetricRow('Memory', metrics.memoryMB.toDouble(), 'MB',
              threshold: 500.0),
            _buildMetricRow('Disk Read', metrics.diskReadMBps, 'MB/s',
              threshold: 100.0),
          ],
        );
      },
    );
  }

  Widget _buildMetricRow(String label, double value, String unit,
      {double threshold = 100.0}) {
    final isOverThreshold = value > threshold;
    final color = isOverThreshold ? Colors.red : Colors.green;

    return Row(
      children: [
        Text(label),
        Spacer(),
        Text(
          '${value.toStringAsFixed(1)} $unit',
          style: TextStyle(color: color, fontWeight: FontWeight.bold),
        ),
        SizedBox(width: 8),
        LinearProgressIndicator(
          value: value / threshold,
          backgroundColor: Colors.grey[300],
          color: color,
        ),
      ],
    );
  }
}
```

### 8.2 Resource Throttling

**Adaptive Resource Limiter:**

```dart
// lib/core/throttling/resource_throttler.dart

class ResourceThrottler {
  static final instance = ResourceThrottler._();
  ResourceThrottler._();

  ThrottleLevel _currentLevel = ThrottleLevel.NORMAL;

  void monitorAndAdjust() {
    SystemMonitor.instance.metrics.listen((metrics) {
      final newLevel = _determineThrottleLevel(metrics);

      if (newLevel != _currentLevel) {
        _applyThrottling(newLevel);
        _currentLevel = newLevel;
      }
    });
  }

  ThrottleLevel _determineThrottleLevel(SystemMetrics metrics) {
    // High resource usage - throttle
    if (metrics.cpuPercent > 80 || metrics.memoryMB > 450) {
      return ThrottleLevel.AGGRESSIVE;
    }

    // Moderate usage - slight throttle
    if (metrics.cpuPercent > 50 || metrics.memoryMB > 300) {
      return ThrottleLevel.MODERATE;
    }

    // Low usage - full speed
    return ThrottleLevel.NORMAL;
  }

  void _applyThrottling(ThrottleLevel level) {
    switch (level) {
      case ThrottleLevel.NORMAL:
        ScanPipeline.instance.setWorkerCount(4);
        ScanPipeline.instance.setBatchSize(20);
        break;

      case ThrottleLevel.MODERATE:
        ScanPipeline.instance.setWorkerCount(3);
        ScanPipeline.instance.setBatchSize(15);
        break;

      case ThrottleLevel.AGGRESSIVE:
        ScanPipeline.instance.setWorkerCount(2);
        ScanPipeline.instance.setBatchSize(10);
        // Pause monitoring temporarily
        FileSystemMonitor.instance.pause();
        break;
    }
  }
}

enum ThrottleLevel {
  NORMAL,
  MODERATE,
  AGGRESSIVE,
}
```

### 8.3 Battery and Power Optimization

**Power-Aware Scanning (for laptops):**

```dart
// lib/core/power/power_manager.dart

class PowerManager {
  static final instance = PowerManager._();
  PowerManager._();

  PowerState _currentPowerState = PowerState.AC_POWER;

  Future<void> initialize() async {
    // Monitor power state changes
    _currentPowerState = await _getPowerState();

    // Listen for power state changes
    _subscribeToPowerNotifications();
  }

  void _subscribeToPowerNotifications() {
    // Windows: Register for WM_POWERBROADCAST messages
    WindowsPowerNotifier.onPowerStateChanged.listen((state) {
      _currentPowerState = state;
      _adjustScanningBehavior();
    });
  }

  void _adjustScanningBehavior() {
    switch (_currentPowerState) {
      case PowerState.AC_POWER:
        // Full performance mode
        ScanPipeline.instance.setPerformanceMode(PerformanceMode.HIGH);
        FileSystemMonitor.instance.setMonitoringInterval(Duration(seconds: 1));
        break;

      case PowerState.BATTERY_POWER:
        final batteryPercent = await _getBatteryLevel();

        if (batteryPercent < 20) {
          // Critical battery - minimal scanning
          ScanPipeline.instance.setPerformanceMode(PerformanceMode.ECO);
          FileSystemMonitor.instance.setMonitoringInterval(Duration(minutes: 5));
        } else if (batteryPercent < 50) {
          // Low battery - reduced scanning
          ScanPipeline.instance.setPerformanceMode(PerformanceMode.BALANCED);
          FileSystemMonitor.instance.setMonitoringInterval(Duration(minutes: 1));
        } else {
          // Good battery - normal scanning
          ScanPipeline.instance.setPerformanceMode(PerformanceMode.BALANCED);
          FileSystemMonitor.instance.setMonitoringInterval(Duration(seconds: 5));
        }
        break;
    }
  }
}

enum PowerState {
  AC_POWER,
  BATTERY_POWER,
}

enum PerformanceMode {
  HIGH,      // Full speed, all cores
  BALANCED,  // Moderate speed, some cores
  ECO,       // Low speed, minimal cores
}
```

---

## 9. PERFORMANCE TUNING RECOMMENDATIONS

### 9.1 Quick Wins (Immediate Impact)

**Top 10 Performance Optimizations:**

1. **Enable Dart VM Flags:**
```bash
flutter run --profile --dart-vm-flags="--old-gen-heap-size=512 --no-concurrent-gc"
```

2. **Use RepaintBoundary for Sentinel Orb:**
```dart
RepaintBoundary(
  child: SentinelOrbWidget(), // Isolate expensive 3D rendering
)
```

3. **Implement Signature Bloom Filter:**
```dart
// 10-100x faster negative lookups
class SignatureBloomFilter {
  final BloomFilter _filter = BloomFilter(size: 1000000, hashCount: 3);

  bool mightContain(String hash) => _filter.mightContain(hash);
}
```

4. **Pre-allocate Collections:**
```dart
// BAD
final results = <ScanResult>[];

// GOOD
final results = List<ScanResult>.filled(files.length, ScanResult.empty());
```

5. **Use const Constructors:**
```dart
// BAD
final icon = Icon(Icons.security);

// GOOD
const icon = Icon(Icons.security); // No runtime allocation
```

6. **Batch File Metadata Reads:**
```dart
// Instead of file.stat() for each file, batch with FFI
final metadataList = Win32Bridge.getFileInfoBatch(filePaths);
```

7. **Cache Expensive Computations:**
```dart
final _hashCache = LRUCache<String, String>(maxSize: 10000);

String getFileHash(File file) {
  final path = file.path;
  if (_hashCache.containsKey(path)) {
    return _hashCache[path]!;
  }
  final hash = _computeHash(file);
  _hashCache.put(path, hash);
  return hash;
}
```

8. **Use Isolates for CPU-Intensive Work:**
```dart
// Move signature matching to isolate
final result = await compute(_signatureScan, fileBytes);
```

9. **Optimize List Operations:**
```dart
// BAD
for (final item in list) {
  if (item.isPotentialThreat) {
    threats.add(item);
  }
}

// GOOD
final threats = list.where((item) => item.isPotentialThreat).toList();
```

10. **Use FutureBuilder Wisely:**
```dart
// Cache future to avoid re-execution on rebuild
late final Future<List<Threat>> _threatsFuture = _loadThreats();

@override
Widget build(BuildContext context) {
  return FutureBuilder(
    future: _threatsFuture, // Reuses same future
    builder: ...
  );
}
```

### 9.2 Architecture Recommendations

**Layered Performance Architecture:**

```
┌─────────────────────────────────────────────────┐
│              UI Layer (Main Isolate)             │
│  - 60fps rendering                               │
│  - User input handling                           │
│  - Animations (WebGL Orb)                        │
└────────────────┬────────────────────────────────┘
                 │ SendPort/ReceivePort
┌────────────────▼────────────────────────────────┐
│          Application Layer (Isolates)            │
│  - Business logic                                │
│  - State management                              │
│  - Event coordination                            │
└────────────────┬────────────────────────────────┘
                 │ Work Distribution
┌────────────────▼────────────────────────────────┐
│        Execution Layer (Worker Isolates)         │
│  - File scanning (3-7 workers)                   │
│  - ML inference (1 worker, GPU)                  │
│  - File system monitoring (1 worker)             │
└────────────────┬────────────────────────────────┘
                 │ FFI Boundary
┌────────────────▼────────────────────────────────┐
│          Native Layer (C/C++/Rust)               │
│  - Windows API calls                             │
│  - YARA engine                                   │
│  - Memory-mapped I/O                             │
│  - SIMD operations                               │
└─────────────────────────────────────────────────┘
```

**Design Principles:**
1. **Never block the UI thread** - all CPU work in isolates
2. **Minimize FFI crossings** - batch calls, use native buffers
3. **Cache aggressively** - results, features, metadata
4. **Stream instead of load** - process files in chunks
5. **Fail fast** - early exit on threat detection
6. **Monitor constantly** - track all performance metrics

### 9.3 Code Review Checklist

**Performance Review Checklist:**

- [ ] No blocking calls in UI thread (build(), event handlers)
- [ ] Long-running operations use isolates or compute()
- [ ] Collections pre-allocated when size is known
- [ ] Objects pooled for frequent allocations (>1000/sec)
- [ ] Streams cancelled in dispose()
- [ ] Timers cancelled in dispose()
- [ ] Large lists use ListView.builder (lazy rendering)
- [ ] Images use caching and appropriate resolution
- [ ] Network calls batched and cached
- [ ] Database queries indexed and optimized
- [ ] File I/O uses buffering and batching
- [ ] Const constructors used where possible
- [ ] Keys used for stateful widgets in lists
- [ ] RepaintBoundary used for expensive widgets
- [ ] shouldRepaint() implemented for CustomPainter
- [ ] Animations use AnimatedBuilder (not setState)
- [ ] No unnecessary rebuilds (use ValueListenableBuilder)
- [ ] No synchronous I/O on main isolate
- [ ] Memory leaks checked (subscriptions, timers, listeners)
- [ ] Performance regression tests added

### 9.4 Continuous Optimization Strategy

**Quarterly Performance Review:**

1. **Q1 Goals:**
   - Achieve 40 fps scan throughput
   - Reduce startup time to <3 seconds
   - Implement ML inference pipeline
   - Establish performance baseline

2. **Q2 Goals:**
   - Optimize to 60 fps scan throughput
   - Reduce ML inference to <50ms
   - Implement GPU acceleration
   - Add performance regression tests

3. **Q3 Goals:**
   - Achieve 100 fps burst throughput
   - Reduce memory footprint to <80MB idle
   - Optimize battery usage (<3% drain)
   - Profile and optimize hot paths

4. **Q4 Goals:**
   - Maintain all performance targets
   - Optimize for low-end hardware
   - Implement adaptive performance tuning
   - Document all optimizations

**Performance Budget Enforcement:**

```dart
// lib/core/performance/budget_enforcer.dart

class PerformanceBudgetEnforcer {
  static const Map<String, double> BUDGETS = {
    'startup_time_ms': 3000.0,
    'scan_throughput_fps': 40.0,
    'ml_inference_ms': 67.0,
    'heap_usage_mb': 500.0,
    'frame_build_ms': 13.0,
    'cpu_usage_percent': 25.0,
  };

  static void enforceInCI() {
    final metrics = PerformanceMetrics.exportMetrics();

    for (final entry in BUDGETS.entries) {
      final metric = entry.key;
      final budget = entry.value;
      final actual = metrics[metric];

      if (actual > budget) {
        throw Exception(
          'Performance budget exceeded for $metric: '
          '$actual > $budget'
        );
      }
    }
  }
}
```

---

## 10. FLUTTER-SPECIFIC OPTIMIZATIONS

### 10.1 Widget Performance

**Optimized Widget Tree:**

```dart
// lib/ui/optimized/efficient_widgets.dart

// BAD: Rebuilds entire tree
class BadDashboard extends StatefulWidget {
  @override
  State<BadDashboard> createState() => _BadDashboardState();
}

class _BadDashboardState extends State<BadDashboard> {
  int _scanCount = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Header(), // Rebuilds unnecessarily
        ScanStatus(count: _scanCount),
        ThreatList(), // Rebuilds unnecessarily
      ],
    );
  }
}

// GOOD: Minimizes rebuilds
class GoodDashboard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Header(), // const = never rebuilds
        ValueListenableBuilder<int>(
          valueListenable: scanCountNotifier,
          builder: (_, count, __) => ScanStatus(count: count), // Only this rebuilds
        ),
        const ThreatList(), // const = never rebuilds
      ],
    );
  }
}
```

**Performance Widgets Checklist:**
- Use `const` constructors wherever possible
- Prefer `ValueListenableBuilder` over `setState`
- Use `ListView.builder` for long lists (lazy rendering)
- Implement `shouldRebuild()` for providers
- Use `RepaintBoundary` for isolated subtrees
- Avoid `Opacity` widget (expensive), use `AnimatedOpacity`
- Minimize `StatefulWidget` usage

### 10.2 Rendering Optimization

**Custom Painter Optimization:**

```dart
// lib/ui/orb/optimized_orb_painter.dart

class OptimizedOrbPainter extends CustomPainter {
  final Animation<double> animation;
  final ThreatLevel threatLevel;

  // Cache paint objects (expensive to create)
  static final _glowPaint = Paint()
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10);

  static final _corePaint = Paint()
    ..style = PaintingStyle.fill;

  OptimizedOrbPainter(this.animation, this.threatLevel)
    : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    // Use cached paint objects
    _corePaint.color = _getColorForThreatLevel(threatLevel);

    // Draw core
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      50.0,
      _corePaint,
    );

    // Draw glow (expensive, skip if off-screen)
    if (_isVisible(canvas)) {
      canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        60.0 + animation.value * 10,
        _glowPaint,
      );
    }
  }

  @override
  bool shouldRepaint(OptimizedOrbPainter oldDelegate) {
    // Only repaint if animation or threat level changed
    return oldDelegate.animation.value != animation.value ||
           oldDelegate.threatLevel != threatLevel;
  }
}
```

### 10.3 Asset Loading Optimization

**Efficient Image Loading:**

```dart
// lib/ui/assets/optimized_images.dart

class OptimizedImages {
  // Preload critical images at startup
  static Future<void> preloadCriticalAssets(BuildContext context) async {
    await Future.wait([
      precacheImage(AssetImage('assets/logo.png'), context),
      precacheImage(AssetImage('assets/icons/threat.png'), context),
      precacheImage(AssetImage('assets/icons/safe.png'), context),
    ]);
  }

  // Use cached network images
  static Widget cachedNetworkImage(String url) {
    return CachedNetworkImage(
      imageUrl: url,
      memCacheWidth: 200, // Limit decoded size
      memCacheHeight: 200,
      maxWidthDiskCache: 400,
      maxHeightDiskCache: 400,
      placeholder: (_, __) => CircularProgressIndicator(),
      errorWidget: (_, __, ___) => Icon(Icons.error),
    );
  }

  // Use resolution-aware images
  static Widget responsiveImage(String assetName) {
    return Image.asset(
      assetName,
      cacheWidth: 200, // Decode at specific resolution
      cacheHeight: 200,
      filterQuality: FilterQuality.medium,
    );
  }
}
```

### 10.4 State Management Performance

**Efficient State Management:**

```dart
// lib/state/optimized_state.dart

// Using Riverpod for performant state management
final scanStatusProvider = StateNotifierProvider<ScanStatusNotifier, ScanStatus>((ref) {
  return ScanStatusNotifier();
});

class ScanStatusNotifier extends StateNotifier<ScanStatus> {
  ScanStatusNotifier() : super(ScanStatus.initial());

  void updateProgress(int scannedFiles, int totalFiles) {
    // Only notify if actually changed
    if (state.scannedFiles != scannedFiles || state.totalFiles != totalFiles) {
      state = state.copyWith(
        scannedFiles: scannedFiles,
        totalFiles: totalFiles,
      );
    }
  }
}

// Consuming in UI
class ScanProgressWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only rebuilds when scanStatus changes
    final status = ref.watch(scanStatusProvider);

    return Text('${status.scannedFiles} / ${status.totalFiles}');
  }
}
```

**State Management Best Practices:**
- Use `Riverpod` or `Provider` for scoped rebuilds
- Implement `select()` to listen to specific fields only
- Use `ChangeNotifier` with `notifyListeners()` sparingly
- Avoid global `setState()` calls
- Cache computed values with `useMemoized()`

---

## APPENDIX A: PERFORMANCE TARGETS SUMMARY

| Metric | Target | Measurement Method |
|--------|--------|--------------------|
| **Scan Throughput** | 40+ files/sec | Batch of 1000 files, measure time |
| **UI Frame Rate** | 60 fps (16.67ms) | DevTools Performance tab |
| **Memory (Idle)** | <100MB | Task Manager / DevTools Memory |
| **Memory (Active)** | <500MB | During full system scan |
| **ML Inference** | <67ms per file | Stopwatch around inference call |
| **Startup Time** | <3 seconds | Main() to UI interactive |
| **CPU Usage (Idle)** | <5% | Task Manager / Performance Monitor |
| **CPU Usage (Active)** | <25% | During active scan |
| **False Positive Rate** | <0.1% | Manual review of 10,000 clean files |
| **Disk I/O** | <100 MB/s | Performance Monitor: Disk Read Bytes/sec |

---

## APPENDIX B: RECOMMENDED TOOLS

**Development Tools:**
- **Dart DevTools:** CPU profiler, memory profiler, timeline
- **Flutter Performance Overlay:** `flutter run --profile`
- **Lighthouse:** Web performance (if web version)
- **Windows Performance Toolkit:** ETW tracing, CPU sampling
- **Perfetto:** Cross-platform performance tracing

**Profiling Tools:**
- **VisualVM:** JVM-like profiling for Dart
- **perf (Linux):** Low-level CPU profiling
- **Intel VTune:** Advanced CPU/GPU profiling
- **AMD uProf:** AMD-specific profiling

**Benchmarking Tools:**
- **hyperfine:** Command-line benchmarking
- **ab (Apache Bench):** HTTP load testing (for update server)
- **sysbench:** System performance benchmarking

**Monitoring Tools:**
- **Grafana + Prometheus:** Real-time metrics dashboards
- **Sentry:** Error and performance monitoring
- **Firebase Performance Monitoring:** Mobile/desktop app monitoring

---

## APPENDIX C: OPTIMIZATION QUICK REFERENCE

**Isolate Usage:**
```dart
// CPU-intensive task
final result = await compute(expensiveFunction, data);

// Long-running task
final isolate = await Isolate.spawn(workerFunction, sendPort);
```

**Memory Pooling:**
```dart
final pool = ObjectPool<Buffer>(() => Buffer(1024));
final buffer = pool.acquire();
// use buffer
pool.release(buffer);
```

**FFI Optimization:**
```dart
// Cache DynamicLibrary
late final kernel32 = DynamicLibrary.open('kernel32.dll');

// Cache function pointers
late final _ReadFile = kernel32.lookup<NativeFunction<...>>('ReadFile');
```

**Widget Optimization:**
```dart
// Use const
const Text('Hello');

// RepaintBoundary
RepaintBoundary(child: ExpensiveWidget());

// ListView.builder
ListView.builder(itemBuilder: (_, index) => Item(data[index]));
```

**State Management:**
```dart
// ValueListenableBuilder
ValueListenableBuilder<int>(
  valueListenable: counter,
  builder: (_, value, __) => Text('$value'),
);

// Riverpod select
ref.watch(provider.select((state) => state.specificField));
```

---

## CONCLUSION

This performance architecture provides Project Sentinel with:

1. **40+ files/second scan throughput** using multi-isolate pipeline
2. **60fps UI rendering** with isolate isolation and efficient widgets
3. **<500MB memory footprint** through pooling, streaming, and GC optimization
4. **<67ms ML inference** with quantization, batching, and GPU acceleration
5. **<3 second startup** via lazy loading and parallel initialization
6. **<5% CPU idle usage** with event-driven monitoring and throttling

**Next Steps:**
1. Implement isolate worker pool (Week 1-2)
2. Build streaming file scanner (Week 2-3)
3. Integrate TensorFlow Lite with GPU (Week 3-4)
4. Optimize UI rendering with RepaintBoundary (Week 4)
5. Add performance monitoring and metrics (Week 5)
6. Run load tests and optimize bottlenecks (Week 6)
7. Set up CI/CD performance regression tests (Week 7-8)

**Estimated Implementation Time:** 8-12 weeks for full performance architecture

**Budget Allocation for Performance:**
- Performance Engineering Team: $400k (2 engineers, 6 months)
- Profiling Tools & Infrastructure: $50k
- Load Testing Infrastructure: $30k
- CI/CD Performance Testing: $20k
- **Total: $500k** (5% of $10M budget)

---

**Report Generated By:** System Optimizer Skill
**Date:** 2025-11-01
**Version:** 1.0
**Status:** Ready for Implementation
