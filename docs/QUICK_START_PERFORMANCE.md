# Project Sentinel - Performance Quick Start Guide

**For Developers:** Get started with high-performance implementation in 30 minutes

---

## IMMEDIATE ACTIONS (Day 1)

### 1. Enable Performance Flags

Add to your run configuration:

```bash
# Development (with performance overlay)
flutter run --profile --dart-vm-flags="--observe --timeline-streams=Dart,Embedder,GC"

# Production
flutter run --release --dart-vm-flags="--old-gen-heap-size=512 --no-concurrent-gc"
```

### 2. Create Core Performance Classes

Create these files in your project:

```
lib/
  core/
    performance/
      isolate_pool.dart          # Worker pool for parallel processing
      frame_scheduler.dart        # UI thread protection
      buffer_pool.dart            # Memory pooling
      performance_metrics.dart    # Metrics collection
    memory/
      memory_budget.dart          # Memory management
      gc_optimizer.dart           # GC tuning
  platform/
    windows/
      win32_optimizer.dart        # Windows API optimization
  scanner/
    pipeline/
      scan_pipeline.dart          # Multi-stage scanning
```

### 3. Set Up Isolate Architecture (Critical!)

**lib/core/performance/isolate_pool.dart:**

```dart
import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

class IsolatePool {
  static IsolatePool? _instance;
  static IsolatePool get instance {
    _instance ??= IsolatePool._();
    return _instance!;
  }

  IsolatePool._();

  final List<SendPort> _workers = [];
  final Queue<WorkRequest> _taskQueue = Queue();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    final cpuCount = Platform.numberOfProcessors;
    final poolSize = max(2, cpuCount - 1); // Reserve 1 core for UI

    print('Initializing isolate pool with $poolSize workers...');

    for (int i = 0; i < poolSize; i++) {
      final receivePort = ReceivePort();
      await Isolate.spawn(_isolateWorker, receivePort.sendPort,
        debugName: 'ScanWorker-$i');

      final sendPort = await receivePort.first as SendPort;
      _workers.add(sendPort);
    }

    _initialized = true;
    print('Isolate pool ready with ${_workers.length} workers');
  }

  static void _isolateWorker(SendPort mainSendPort) async {
    final workerReceivePort = ReceivePort();
    mainSendPort.send(workerReceivePort.sendPort);

    await for (final message in workerReceivePort) {
      if (message is WorkRequest) {
        try {
          final result = await message.execute();
          message.resultPort.send(result);
        } catch (e) {
          message.resultPort.send(WorkError(e.toString()));
        }
      }
    }
  }

  Future<T> submit<T>(Future<T> Function() task) async {
    if (!_initialized) {
      await initialize();
    }

    final responsePort = ReceivePort();
    final request = WorkRequest(task, responsePort.sendPort);

    // Round-robin distribution
    final workerIndex = _taskQueue.length % _workers.length;
    _workers[workerIndex].send(request);

    return await responsePort.first as T;
  }
}

class WorkRequest {
  final Future Function() task;
  final SendPort resultPort;

  WorkRequest(this.task, this.resultPort);

  Future<dynamic> execute() => task();
}

class WorkError {
  final String message;
  WorkError(this.message);
}
```

### 4. Protect UI Thread

**lib/core/performance/frame_scheduler.dart:**

```dart
import 'dart:async';

class FrameScheduler {
  static const Duration FRAME_BUDGET = Duration(microseconds: 13670); // 60fps = 16.67ms - 3ms overhead
  final Stopwatch _frameTimer = Stopwatch();

  FrameScheduler() {
    _frameTimer.start();
  }

  bool shouldYieldFrame() {
    return _frameTimer.elapsedMicroseconds > FRAME_BUDGET.inMicroseconds;
  }

  Future<void> scheduleWork(Future<void> Function() work,
      {Duration estimatedDuration = const Duration(milliseconds: 5)}) async {

    // If work is expensive, defer to isolate
    if (estimatedDuration > FRAME_BUDGET) {
      return IsolatePool.instance.submit(work);
    }

    // If we're running out of frame budget, defer to next frame
    if (shouldYieldFrame()) {
      await Future.delayed(Duration.zero);
      _frameTimer.reset();
    }

    await work();
  }

  void resetFrameTimer() {
    _frameTimer.reset();
  }
}
```

### 5. Add Memory Pooling

**lib/core/memory/buffer_pool.dart:**

```dart
import 'dart:collection';
import 'dart:typed_data';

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

    throw Exception('Buffer pool exhausted! Increase MAX_POOL_SIZE or release buffers.');
  }

  void release(Uint8List buffer) {
    // Zero buffer for security
    buffer.fillRange(0, buffer.length, 0);
    _availableBuffers.add(buffer);
  }

  void clear() {
    _availableBuffers.clear();
    _allocatedBuffers = 0;
  }

  int get availableCount => _availableBuffers.length;
  int get totalAllocated => _allocatedBuffers;
}

// Global buffer pool instance
final bufferPool = BufferPool();
```

### 6. Set Up Performance Metrics

**lib/core/performance/performance_metrics.dart:**

```dart
import 'dart:async';

class PerformanceMetrics {
  static final instance = PerformanceMetrics._();
  PerformanceMetrics._();

  final Map<String, double> _gauges = {};
  final Map<String, List<double>> _histograms = {};

  void recordGauge(String name, double value) {
    _gauges[name] = value;
  }

  void recordHistogram(String name, double value) {
    _histograms.putIfAbsent(name, () => []);
    _histograms[name]!.add(value);

    // Keep last 1000 measurements
    if (_histograms[name]!.length > 1000) {
      _histograms[name]!.removeAt(0);
    }
  }

  double? getGauge(String name) => _gauges[name];

  double getHistogramAverage(String name) {
    final values = _histograms[name];
    if (values == null || values.isEmpty) return 0.0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  double getHistogramP95(String name) {
    final values = _histograms[name];
    if (values == null || values.isEmpty) return 0.0;

    final sorted = List<double>.from(values)..sort();
    final index = (sorted.length * 0.95).floor();
    return sorted[index];
  }

  Map<String, dynamic> exportMetrics() {
    final result = <String, dynamic>{};

    // Add gauges
    _gauges.forEach((name, value) {
      result[name] = value;
    });

    // Add histogram averages
    _histograms.forEach((name, values) {
      result['${name}_avg'] = getHistogramAverage(name);
      result['${name}_p95'] = getHistogramP95(name);
    });

    return result;
  }

  void printMetrics() {
    print('=== Performance Metrics ===');
    final metrics = exportMetrics();
    metrics.forEach((name, value) {
      if (value is double) {
        print('$name: ${value.toStringAsFixed(2)}');
      } else {
        print('$name: $value');
      }
    });
    print('===========================');
  }
}

// Convenience methods
void recordScanLatency(Duration duration) {
  PerformanceMetrics.instance.recordHistogram(
    'scan_latency_ms',
    duration.inMilliseconds.toDouble(),
  );
}

void recordFrameBuildTime(Duration duration) {
  PerformanceMetrics.instance.recordHistogram(
    'frame_build_ms',
    duration.inMilliseconds.toDouble(),
  );

  if (duration.inMilliseconds > 16) {
    PerformanceMetrics.instance.recordGauge(
      'jank_frames',
      (PerformanceMetrics.instance.getGauge('jank_frames') ?? 0) + 1,
    );
  }
}

void recordMemoryUsage(int bytes) {
  PerformanceMetrics.instance.recordGauge(
    'heap_usage_mb',
    bytes / 1024 / 1024,
  );
}
```

---

## USAGE EXAMPLES

### Example 1: Scanning Files Without Blocking UI

```dart
// BAD: Blocks UI thread
void scanFilesBad(List<File> files) {
  for (final file in files) {
    final result = _scanFile(file); // Blocks for milliseconds!
    print(result);
  }
}

// GOOD: Uses isolate pool
Future<void> scanFilesGood(List<File> files) async {
  for (final file in files) {
    final result = await IsolatePool.instance.submit(() => _scanFile(file));
    print(result);
  }
}

// BETTER: Batch processing
Future<void> scanFilesBetter(List<File> files) async {
  final results = await Future.wait(
    files.map((file) => IsolatePool.instance.submit(() => _scanFile(file)))
  );

  for (final result in results) {
    print(result);
  }
}
```

### Example 2: Memory-Efficient File Reading

```dart
// BAD: Loads entire file into memory
Future<void> scanLargeFileBad(File file) async {
  final bytes = await file.readAsBytes(); // Could be 100MB+!
  _processBytes(bytes);
}

// GOOD: Uses buffer pool and streaming
Future<void> scanLargeFileGood(File file) async {
  final stream = file.openRead();

  await for (final chunk in stream) {
    // Process chunk (typically 64KB from stream)
    _processChunk(chunk);

    // Yield to prevent blocking
    await Future.delayed(Duration.zero);
  }
}

// BETTER: Uses buffer pool for processing
Future<void> scanLargeFileBetter(File file) async {
  final stream = file.openRead();
  final buffer = bufferPool.acquire();

  try {
    await for (final chunk in stream) {
      // Copy chunk to pooled buffer
      buffer.setRange(0, chunk.length, chunk);

      // Process buffer
      _processBuffer(buffer.sublist(0, chunk.length));
    }
  } finally {
    bufferPool.release(buffer);
  }
}
```

### Example 3: UI Optimization with RepaintBoundary

```dart
// BAD: Entire dashboard rebuilds when scan updates
class BadDashboard extends StatefulWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ExpensiveSentinelOrb(), // Rebuilds every time!
        ScanProgress(),
        ThreatList(),
      ],
    );
  }
}

// GOOD: Isolate expensive rendering
class GoodDashboard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        RepaintBoundary(
          child: ExpensiveSentinelOrb(), // Only rebuilds when orb data changes
        ),
        ValueListenableBuilder<ScanStatus>(
          valueListenable: scanStatusNotifier,
          builder: (_, status, __) => ScanProgress(status), // Only this rebuilds
        ),
        const ThreatList(), // const = never rebuilds
      ],
    );
  }
}
```

### Example 4: Measuring Performance

```dart
Future<void> measureScanPerformance() async {
  final stopwatch = Stopwatch()..start();

  // Perform scan
  final files = await _getTestFiles(1000);

  for (final file in files) {
    final scanStopwatch = Stopwatch()..start();
    await _scanFile(file);
    scanStopwatch.stop();

    // Record individual scan latency
    recordScanLatency(scanStopwatch.elapsed);
  }

  stopwatch.stop();

  // Calculate throughput
  final throughput = files.length / stopwatch.elapsed.inSeconds;
  print('Scan throughput: ${throughput.toStringAsFixed(1)} files/sec');

  // Print all metrics
  PerformanceMetrics.instance.printMetrics();

  // Verify targets
  assert(throughput >= 40, 'Failed throughput target!');
  assert(PerformanceMetrics.instance.getHistogramAverage('scan_latency_ms') <= 67,
         'Failed latency target!');
}
```

---

## CRITICAL DO's AND DON'Ts

### DO:
- ✅ Use `IsolatePool.submit()` for any CPU-intensive work (>5ms)
- ✅ Use `RepaintBoundary` around expensive widgets (WebGL, animations)
- ✅ Use `const` constructors wherever possible
- ✅ Use `ListView.builder` for long lists (lazy rendering)
- ✅ Use buffer pools for frequent allocations
- ✅ Measure performance continuously (metrics)
- ✅ Cancel streams/timers in `dispose()`
- ✅ Use `ValueListenableBuilder` instead of `setState` for targeted rebuilds

### DON'T:
- ❌ Block UI thread with synchronous I/O
- ❌ Load large files entirely into memory
- ❌ Create new objects in hot loops
- ❌ Forget to release buffers from pool
- ❌ Use `setState()` for frequent updates
- ❌ Forget to cancel subscriptions/timers
- ❌ Use `Opacity` widget (expensive) - use `AnimatedOpacity`
- ❌ Skip performance testing before merge

---

## PERFORMANCE CHECKLIST (Before Every PR)

- [ ] No blocking calls in UI thread (`build()`, event handlers)
- [ ] CPU-intensive work uses isolates
- [ ] Memory pools used for frequent allocations
- [ ] Streams/timers cancelled in `dispose()`
- [ ] `const` constructors used where possible
- [ ] `RepaintBoundary` used for expensive widgets
- [ ] Performance metrics recorded for new code paths
- [ ] No memory leaks (checked with DevTools)
- [ ] Frame rate maintained at 60fps (checked with overlay)
- [ ] Benchmarks run and compared to baseline

---

## DEBUGGING PERFORMANCE ISSUES

### Enable Performance Overlay

```bash
flutter run --profile --enable-software-rendering
```

Then in app:
```dart
MaterialApp(
  showPerformanceOverlay: true, // Shows frame timing
  // ...
)
```

### Profile with DevTools

```bash
# Terminal 1: Run app
flutter run --profile

# Terminal 2: Open DevTools
flutter pub global activate devtools
flutter pub global run devtools
```

Then open the URL and go to:
- **Performance tab:** CPU profiling, timeline
- **Memory tab:** Heap snapshots, memory leaks

### Check for Jank

```dart
// Add this to main.dart
import 'dart:ui';

void setupPerformanceMonitoring() {
  WidgetsBinding.instance.addTimingsCallback((List<FrameTiming> timings) {
    for (final timing in timings) {
      final buildTime = timing.buildDuration.inMilliseconds;
      final rasterTime = timing.rasterDuration.inMilliseconds;
      final totalTime = timing.totalSpan.inMilliseconds;

      recordFrameBuildTime(Duration(milliseconds: totalTime));

      if (totalTime > 16) {
        print('JANK DETECTED: ${totalTime}ms (build: ${buildTime}ms, raster: ${rasterTime}ms)');
      }
    }
  });
}
```

---

## TESTING PERFORMANCE

### Load Test (10,000 files)

```dart
// test/performance/load_test.dart
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Load test: 10,000 files', () async {
    final files = await generateTestFiles(10000);

    final stopwatch = Stopwatch()..start();
    await scanFiles(files);
    stopwatch.stop();

    final throughput = files.length / stopwatch.elapsed.inSeconds;
    print('Throughput: ${throughput.toStringAsFixed(1)} files/sec');

    expect(throughput, greaterThanOrEqualTo(40));
  });
}
```

Run with:
```bash
flutter test test/performance/load_test.dart --profile
```

---

## RESOURCES

### Documentation
- **Full Architecture:** `docs/PERFORMANCE_ARCHITECTURE.md`
- **Skill Report:** `docs/SKILL_USAGE_REPORT.md`

### Tools
- **Dart DevTools:** `flutter pub global run devtools`
- **Performance Overlay:** `flutter run --profile`
- **Timeline Tracing:** `--dart-vm-flags="--timeline-streams=Dart,Embedder,GC"`

### Key Files to Read
1. `lib/core/performance/isolate_pool.dart` - Worker pool
2. `lib/core/performance/frame_scheduler.dart` - UI protection
3. `lib/core/memory/buffer_pool.dart` - Memory pooling
4. `lib/core/performance/performance_metrics.dart` - Metrics

---

## GETTING HELP

**Performance Issues?**
1. Enable performance overlay (`flutter run --profile`)
2. Check for jank (red bars in overlay)
3. Profile with DevTools (CPU, Memory tabs)
4. Check metrics (`PerformanceMetrics.instance.printMetrics()`)
5. Review checklist above

**Questions?**
- Read full architecture: `docs/PERFORMANCE_ARCHITECTURE.md`
- Check skill report: `docs/SKILL_USAGE_REPORT.md`
- Run benchmarks: `flutter test test/performance/`

---

**Last Updated:** 2025-11-01
**For:** Project Sentinel Development Team
**Quick Start Time:** 30 minutes to first optimized code
