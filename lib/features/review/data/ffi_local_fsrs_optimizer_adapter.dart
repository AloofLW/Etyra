import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import '../../shared/domain/result.dart';
import '../domain/fsrs_adapter.dart';
import '../domain/review_models.dart';

typedef _VersionJsonNative = Pointer<Utf8> Function();
typedef _VersionJsonDart = Pointer<Utf8> Function();

typedef _JsonEndpointNative = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _JsonEndpointDart = Pointer<Utf8> Function(Pointer<Utf8>);

typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

/// Immutable single-rating FSRS-6 next-state output returned by native
/// `etyra_fsrs_next_states_json`, used for cross-engine equivalence checks.
final class FfiNextStateEntry {
  const FfiNextStateEntry({
    required this.stability,
    required this.difficulty,
    required this.interval,
  });

  final double stability;
  final double difficulty;
  final double interval;
}

/// Immutable 4-rating FSRS-6 next-state bundle from native `fsrs-rs 6.6.2`.
final class FfiNextStates {
  const FfiNextStates({
    required this.again,
    required this.hard,
    required this.good,
    required this.easy,
  });

  final FfiNextStateEntry again;
  final FfiNextStateEntry hard;
  final FfiNextStateEntry good;
  final FfiNextStateEntry easy;

  FfiNextStateEntry forRating(FsrsRating rating) => switch (rating) {
    FsrsRating.again => again,
    FsrsRating.hard => hard,
    FsrsRating.good => good,
    FsrsRating.easy => easy,
  };
}

/// Native FFI adapter wrapping `native/etyra_fsrs_ffi` (`fsrs-rs 6.6.2`).
///
/// Architectural guarantees:
/// - `dart:ffi` and `package:ffi` stay strictly inside this `data/` file.
/// - Heavy optimization, evaluation, and next-state queries execute inside a
///   background `Isolate.run(...)` so the UI Isolate is never blocked.
/// - Every `Pointer<Utf8>` allocated by Dart (`calloc`) or returned by Rust
///   (`etyra_fsrs_free_string`) is freed in `try/finally`, even on errors.
/// - Missing/unloadable host libraries degrade honestly to `isAvailable == false`
///   without throwing during construction.
final class FfiLocalFsrsOptimizerAdapter implements LocalFsrsOptimizerAdapter {
  FfiLocalFsrsOptimizerAdapter({
    String? libraryPath,
    this.minimumReviewCount = defaultMinimumReviewCount,
    this.enableShortTerm = true,
  }) : assert(minimumReviewCount > 0),
       _useProcessLibrary = libraryPath == null && Platform.isIOS,
       _libraryPath = _resolveLibraryPath(libraryPath) {
    _probeNativeLibrary();
  }

  static const defaultMinimumReviewCount = 400;
  static const expectedParameterCount = 21;
  static const envLibraryPathKey = 'ETYRA_FSRS_FFI_LIB';
  static const defaultHostDylibRelativePath =
      'native/etyra_fsrs_ffi/target/release/libetyra_fsrs_ffi.dylib';

  static const _symbolVersionJson = 'etyra_fsrs_version_json';
  static const _symbolEvaluateJson = 'etyra_fsrs_evaluate_json';
  static const _symbolOptimizeJson = 'etyra_fsrs_optimize_json';
  static const _symbolNextStatesJson = 'etyra_fsrs_next_states_json';
  static const _symbolFreeString = 'etyra_fsrs_free_string';

  final bool _useProcessLibrary;
  final String? _libraryPath;

  @override
  final int minimumReviewCount;

  final bool enableShortTerm;

  bool _isAvailable = false;
  FsrsEngineInfo? _info;
  List<double>? _nativeDefaultWeights;

  @override
  bool get isAvailable => _isAvailable;

  @override
  FsrsEngineInfo? get info => _info;

  /// Official 21 FSRS-6 default weights reported by `fsrs-rs 6.6.2`, or `null`
  /// when the native library is unavailable.
  List<double>? get nativeDefaultWeights => _nativeDefaultWeights;

  static String? _resolveLibraryPath(String? explicitPath) {
    if (explicitPath != null) {
      return explicitPath;
    }
    if (Platform.isIOS) {
      return null;
    }
    final envPath = Platform.environment[envLibraryPathKey]?.trim();
    if (envPath != null && envPath.isNotEmpty) {
      return envPath;
    }
    return defaultHostDylibRelativePath;
  }

  void _probeNativeLibrary() {
    try {
      final rawJson = _invokeFfiVersionEndpoint(
        _FfiLibraryTarget(
          useProcessLibrary: _useProcessLibrary,
          libraryPath: _libraryPath,
        ),
      );
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
        return;
      }
      final engineName = decoded['engineName'];
      final engineVersion = decoded['engineVersion'];
      final algorithmVersion = decoded['algorithmVersion'];
      final parameterCount = decoded['parameterCount'];
      final rawWeights = decoded['defaultWeights'];
      if (engineName is! String ||
          engineVersion is! String ||
          algorithmVersion is! String ||
          parameterCount != expectedParameterCount ||
          rawWeights is! List ||
          rawWeights.length != expectedParameterCount) {
        return;
      }
      final parsedWeights = _parseFiniteWeightList(rawWeights);
      if (parsedWeights == null) {
        return;
      }
      _info = FsrsEngineInfo(
        engineName: engineName,
        engineVersion: engineVersion,
        algorithmVersion: algorithmVersion,
      );
      _nativeDefaultWeights = List.unmodifiable(parsedWeights);
      _isAvailable = true;
    } catch (_) {
      _isAvailable = false;
      _info = null;
      _nativeDefaultWeights = null;
    }
  }

  @override
  Future<Result<FsrsOptimizationResult>> optimize({
    required List<FsrsTrainingItem> items,
    required FsrsParameters baselineParameters,
    void Function(double progress)? onProgress,
  }) async {
    if (!_isAvailable) {
      return const Failure(
        DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
      );
    }
    if (!_areValidWeights(baselineParameters.weights)) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_parameters'),
      );
    }
    if (items.isEmpty) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
      );
    }
    final serializedItems = _serializeItems(items);
    if (serializedItems == null) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_input'),
      );
    }

    onProgress?.call(0.0);
    final payloadJson = jsonEncode({
      'baselineWeights': baselineParameters.weights,
      'items': serializedItems,
      'enableShortTerm': enableShortTerm,
    });
    final responseResult = await _runEndpointInIsolate(
      symbolName: _symbolOptimizeJson,
      payloadJson: payloadJson,
    );
    if (responseResult case Failure(:final error)) {
      return Failure(error);
    }
    final decoded = (responseResult as Success<Map<String, dynamic>>).value;
    final engineName = decoded['engineName'];
    final engineVersion = decoded['engineVersion'];
    final algorithmVersion = decoded['algorithmVersion'];
    final optimizedWeights = _parseFiniteWeightList(
      decoded['optimizedWeights'],
    );
    final baselineMetrics = _parseMetrics(decoded['baselineMetrics']);
    final optimizedMetrics = _parseMetrics(decoded['optimizedMetrics']);
    final improvedOverBaseline = decoded['improvedOverBaseline'];
    final elapsedMilliseconds = decoded['elapsedMilliseconds'];

    if (engineName is! String ||
        engineVersion is! String ||
        algorithmVersion is! String ||
        optimizedWeights == null ||
        baselineMetrics == null ||
        optimizedMetrics == null ||
        improvedOverBaseline is! bool ||
        elapsedMilliseconds is! int ||
        elapsedMilliseconds < 0) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
      );
    }

    onProgress?.call(1.0);
    return Success(
      FsrsOptimizationResult(
        engineInfo: FsrsEngineInfo(
          engineName: engineName,
          engineVersion: engineVersion,
          algorithmVersion: algorithmVersion,
        ),
        optimizedWeights: optimizedWeights,
        baselineMetrics: baselineMetrics,
        optimizedMetrics: optimizedMetrics,
        improvedOverBaseline: improvedOverBaseline,
        elapsedMilliseconds: elapsedMilliseconds,
      ),
    );
  }

  @override
  Future<Result<FsrsEvaluationMetrics>> evaluate({
    required List<FsrsTrainingItem> items,
    required FsrsParameters parameters,
  }) async {
    if (!_isAvailable) {
      return const Failure(
        DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
      );
    }
    if (!_areValidWeights(parameters.weights)) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_parameters'),
      );
    }
    if (items.isEmpty) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.not_enough_data'),
      );
    }
    final serializedItems = _serializeItems(items);
    if (serializedItems == null) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_input'),
      );
    }

    final payloadJson = jsonEncode({
      'weights': parameters.weights,
      'items': serializedItems,
    });
    final responseResult = await _runEndpointInIsolate(
      symbolName: _symbolEvaluateJson,
      payloadJson: payloadJson,
    );
    if (responseResult case Failure(:final error)) {
      return Failure(error);
    }
    final decoded = (responseResult as Success<Map<String, dynamic>>).value;
    final metrics = _parseMetrics(decoded);
    if (metrics == null) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
      );
    }
    return Success(metrics);
  }

  /// Calls native `etyra_fsrs_next_states_json` in a background Isolate for
  /// cross-engine FSRS-6 verification against `DartFsrsEngineAdapter`.
  Future<Result<FfiNextStates>> queryNextStates({
    required List<double> weights,
    required double desiredRetention,
    required int elapsedDays,
    double? stability,
    double? difficulty,
  }) async {
    if (!_isAvailable) {
      return const Failure(
        DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
      );
    }
    if (!_areValidWeights(weights)) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_parameters'),
      );
    }
    if (!desiredRetention.isFinite ||
        desiredRetention <= 0 ||
        desiredRetention >= 1 ||
        elapsedDays < 0 ||
        (stability == null) != (difficulty == null) ||
        (stability != null && (!stability.isFinite || !difficulty!.isFinite))) {
      return const Failure(
        DomainFailure(FailureKind.validation, 'fsrs.invalid_input'),
      );
    }

    final payloadJson = jsonEncode({
      'weights': weights,
      'desiredRetention': desiredRetention,
      'elapsedDays': elapsedDays,
      'memoryState': stability == null
          ? null
          : {'stability': stability, 'difficulty': difficulty},
    });
    final responseResult = await _runEndpointInIsolate(
      symbolName: _symbolNextStatesJson,
      payloadJson: payloadJson,
    );
    if (responseResult case Failure(:final error)) {
      return Failure(error);
    }
    final decoded = (responseResult as Success<Map<String, dynamic>>).value;
    final again = _parseNextStateEntry(decoded['again']);
    final hard = _parseNextStateEntry(decoded['hard']);
    final good = _parseNextStateEntry(decoded['good']);
    final easy = _parseNextStateEntry(decoded['easy']);
    if (again == null || hard == null || good == null || easy == null) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
      );
    }
    return Success(
      FfiNextStates(again: again, hard: hard, good: good, easy: easy),
    );
  }

  Future<Result<Map<String, dynamic>>> _runEndpointInIsolate({
    required String symbolName,
    required String payloadJson,
  }) async {
    final request = _FfiJsonCallRequest(
      target: _FfiLibraryTarget(
        useProcessLibrary: _useProcessLibrary,
        libraryPath: _libraryPath,
      ),
      symbolName: symbolName,
      payloadJson: payloadJson,
    );

    final String rawResponse;
    try {
      rawResponse = await Isolate.run(() => _invokeFfiJsonEndpoint(request));
    } catch (_) {
      return const Failure(
        DomainFailure(FailureKind.unsupported, 'fsrs.optimizer_unavailable'),
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawResponse);
    } on FormatException {
      return const Failure(
        DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
      );
    }

    if (decoded['ok'] != true) {
      final code = decoded['errorCode'];
      final errorCode = code is String && code.isNotEmpty
          ? code
          : 'fsrs.serialization_error';
      return Failure(_mapNativeError(errorCode));
    }
    return Success(decoded);
  }

  static DomainFailure _mapNativeError(String errorCode) => switch (errorCode) {
    'fsrs.not_enough_data' => const DomainFailure(
      FailureKind.validation,
      'fsrs.not_enough_data',
    ),
    'fsrs.invalid_parameters' => const DomainFailure(
      FailureKind.validation,
      'fsrs.invalid_parameters',
    ),
    'fsrs.invalid_input' => const DomainFailure(
      FailureKind.validation,
      'fsrs.invalid_input',
    ),
    'fsrs.invalid_deck_size' => const DomainFailure(
      FailureKind.validation,
      'fsrs.invalid_deck_size',
    ),
    'fsrs.interrupted' => const DomainFailure(
      FailureKind.storage,
      'fsrs.interrupted',
    ),
    'fsrs.optimal_not_found' => const DomainFailure(
      FailureKind.storage,
      'fsrs.optimal_not_found',
    ),
    _ => const DomainFailure(FailureKind.storage, 'fsrs.serialization_error'),
  };

  static bool _areValidWeights(List<double> weights) =>
      weights.length == expectedParameterCount &&
      weights.every((w) => w.isFinite);

  static List<double>? _parseFiniteWeightList(Object? raw) {
    if (raw is! List || raw.length != expectedParameterCount) {
      return null;
    }
    final out = <double>[];
    for (final entry in raw) {
      if (entry is! num) return null;
      final value = entry.toDouble();
      if (!value.isFinite) return null;
      out.add(value);
    }
    return out;
  }

  static List<Map<String, Object?>>? _serializeItems(
    List<FsrsTrainingItem> items,
  ) {
    final serialized = <Map<String, Object?>>[];
    for (final item in items) {
      if (item.reviews.isEmpty) {
        return null;
      }
      final reviews = <Map<String, Object?>>[];
      for (final review in item.reviews) {
        if (review.deltaDays < 0) {
          return null;
        }
        reviews.add({
          'rating': review.rating.numericValue,
          'deltaDays': review.deltaDays,
        });
      }
      serialized.add({'reviews': reviews});
    }
    return serialized;
  }

  static FsrsEvaluationMetrics? _parseMetrics(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final logLoss = raw['logLoss'];
    final rmseBins = raw['rmseBins'];
    final sampleCount = raw['sampleCount'];
    if (logLoss is! num ||
        rmseBins is! num ||
        sampleCount is! int ||
        sampleCount < 0) {
      return null;
    }
    final logLossDouble = logLoss.toDouble();
    final rmseBinsDouble = rmseBins.toDouble();
    if (!logLossDouble.isFinite || !rmseBinsDouble.isFinite) {
      return null;
    }
    return FsrsEvaluationMetrics(
      logLoss: logLossDouble,
      rmseBins: rmseBinsDouble,
      sampleCount: sampleCount,
    );
  }

  static FfiNextStateEntry? _parseNextStateEntry(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    final stability = raw['stability'];
    final difficulty = raw['difficulty'];
    final interval = raw['interval'];
    if (stability is! num || difficulty is! num || interval is! num) {
      return null;
    }
    final s = stability.toDouble();
    final d = difficulty.toDouble();
    final i = interval.toDouble();
    if (!s.isFinite || !d.isFinite || !i.isFinite) {
      return null;
    }
    return FfiNextStateEntry(stability: s, difficulty: d, interval: i);
  }
}

final class _FfiLibraryTarget {
  const _FfiLibraryTarget({
    required this.useProcessLibrary,
    required this.libraryPath,
  });

  final bool useProcessLibrary;
  final String? libraryPath;
}

final class _FfiJsonCallRequest {
  const _FfiJsonCallRequest({
    required this.target,
    required this.symbolName,
    required this.payloadJson,
  });

  final _FfiLibraryTarget target;
  final String symbolName;
  final String payloadJson;
}

DynamicLibrary _openNativeLibrary(_FfiLibraryTarget target) {
  if (target.useProcessLibrary) {
    return DynamicLibrary.process();
  }
  final path = target.libraryPath;
  if (path == null || path.isEmpty) {
    throw ArgumentError('Missing native library path.');
  }
  return DynamicLibrary.open(path);
}

String _invokeFfiVersionEndpoint(_FfiLibraryTarget target) {
  final lib = _openNativeLibrary(target);
  final versionFn = lib.lookupFunction<_VersionJsonNative, _VersionJsonDart>(
    FfiLocalFsrsOptimizerAdapter._symbolVersionJson,
  );
  final freeFn = lib.lookupFunction<_FreeStringNative, _FreeStringDart>(
    FfiLocalFsrsOptimizerAdapter._symbolFreeString,
  );
  Pointer<Utf8> responsePtr = nullptr;
  try {
    responsePtr = versionFn();
    if (responsePtr == nullptr) {
      return '{"ok":false,"errorCode":"fsrs.serialization_error","message":"null pointer"}';
    }
    return responsePtr.toDartString();
  } finally {
    if (responsePtr != nullptr) {
      freeFn(responsePtr);
    }
  }
}

String _invokeFfiJsonEndpoint(_FfiJsonCallRequest request) {
  final lib = _openNativeLibrary(request.target);
  final endpointFn = lib.lookupFunction<_JsonEndpointNative, _JsonEndpointDart>(
    request.symbolName,
  );
  final freeFn = lib.lookupFunction<_FreeStringNative, _FreeStringDart>(
    FfiLocalFsrsOptimizerAdapter._symbolFreeString,
  );
  final requestPtr = request.payloadJson.toNativeUtf8(allocator: calloc);
  Pointer<Utf8> responsePtr = nullptr;
  try {
    responsePtr = endpointFn(requestPtr);
    if (responsePtr == nullptr) {
      return '{"ok":false,"errorCode":"fsrs.serialization_error","message":"null pointer"}';
    }
    return responsePtr.toDartString();
  } finally {
    try {
      if (responsePtr != nullptr) {
        freeFn(responsePtr);
      }
    } finally {
      calloc.free(requestPtr);
    }
  }
}
