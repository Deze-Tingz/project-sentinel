/// Threat Detection Result Model
///
/// Contains the result of ML-based threat detection analysis
/// including confidence scores, threat classification, and metadata
class ThreatDetectionResult {
  /// Primary threat type classification
  final String threatType;

  /// Confidence score (0.0 to 1.0)
  final double confidence;

  /// Probability distribution across all threat types
  final Map<String, double> threatProbabilities;

  /// Inference time in milliseconds
  final int inferenceTimeMs;

  /// Error message if inference failed
  final String? error;

  /// Timestamp when detection was performed
  final DateTime timestamp;

  ThreatDetectionResult({
    required this.threatType,
    required this.confidence,
    required this.threatProbabilities,
    required this.inferenceTimeMs,
    this.error,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Create an error result
  factory ThreatDetectionResult.error(String error) {
    return ThreatDetectionResult(
      threatType: 'error',
      confidence: 0.0,
      threatProbabilities: {},
      inferenceTimeMs: 0,
      error: error,
    );
  }

  /// Whether this represents a threat (non-benign classification)
  bool get isThreat => threatType != 'benign' && confidence > 0.5;

  /// Whether the inference had an error
  bool get hasError => error != null;

  /// Risk level based on confidence score
  String get riskLevel {
    if (confidence >= 0.9) return 'Critical';
    if (confidence >= 0.7) return 'High';
    if (confidence >= 0.5) return 'Medium';
    if (confidence >= 0.3) return 'Low';
    return 'Minimal';
  }

  /// Convert to JSON for serialization
  Map<String, dynamic> toJson() {
    return {
      'threatType': threatType,
      'confidence': confidence,
      'threatProbabilities': threatProbabilities,
      'inferenceTimeMs': inferenceTimeMs,
      'error': error,
      'timestamp': timestamp.toIso8601String(),
      'isThreat': isThreat,
      'riskLevel': riskLevel,
    };
  }

  /// Create from JSON
  factory ThreatDetectionResult.fromJson(Map<String, dynamic> json) {
    return ThreatDetectionResult(
      threatType: json['threatType'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      threatProbabilities: Map<String, double>.from(
        json['threatProbabilities'] as Map,
      ),
      inferenceTimeMs: json['inferenceTimeMs'] as int,
      error: json['error'] as String?,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }

  @override
  String toString() {
    return 'ThreatDetectionResult('
        'type: $threatType, '
        'confidence: ${(confidence * 100).toStringAsFixed(1)}%, '
        'time: ${inferenceTimeMs}ms'
        ')';
  }
}