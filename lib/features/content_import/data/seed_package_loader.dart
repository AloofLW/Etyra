import 'dart:convert';

import '../../roots/domain/root.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../shared/domain/source_ref.dart';
import '../../words/domain/word.dart';
import 'seed_package.dart';

/// One precise, UI-independent finding about a package file. `path` points at
/// the offending JSON location (for example `words[3].translation`) and `code`
/// is a stable key. Neither contains content text.
final class SeedIssue {
  const SeedIssue(this.path, this.code);
  final String path;
  final String code;

  @override
  String toString() => '$path: $code';
}

/// Result of inspecting a package file without writing anywhere. `package` is
/// non-null only when there are no issues.
final class SeedInspection {
  SeedInspection(this.package, Iterable<SeedIssue> issues)
    : issues = List.unmodifiable(issues);
  final SeedPackage? package;
  final List<SeedIssue> issues;
  bool get isValid => package != null && issues.isEmpty;
}

/// Parses the versioned `etyra-seed-package` JSON file into a [SeedPackage].
///
/// This is a pure, strict gate in front of `SeedImporter`; it never touches a
/// database. It only accepts content that a human reviewer explicitly marked
/// `approved`, and it blocks (never repairs) everything else:
///  - record `reviewStatus` other than `approved` (candidate_only, unverified,
///    decided_by_agent, pending ...);
///  - roots/affixes whose `verificationStatus` is not `verified`;
///  - sources whose `redistributionDecision` is not `approved_for_redistribution`;
///  - CC BY / CC BY-SA sources missing non-empty `attributionText` (ADR-029;
///    CC0 / Public Domain may omit `attributionText`);
///  - blank definitions/translations/meanings, dangling or duplicate references,
///    unknown fields, unknown enum values and malformed timestamps.
///
/// A spreadsheet such as the Muse delivery is never read here. It must first be
/// reviewed and exported by a separate, audited step into this format.
final class SeedPackageLoader {
  const SeedPackageLoader();

  static const formatName = 'etyra-seed-package';
  static const supportedFormatVersion = 1;
  static const approvedReviewStatus = 'approved';
  static const approvedRedistribution = 'approved_for_redistribution';
  static const maxReportedIssues = 200;

  static final _ccByPattern = RegExp(
    r'(?:^|[^a-z0-9])(cc[\s_-]+by(?:\b|[\s_-])|creative[\s_-]+commons[\s_-]+attribution(?:\b|[\s_-]))',
    caseSensitive: false,
  );

  /// ADR-029: CC BY / CC BY-SA licenses require explicit non-empty attribution;
  /// CC0 and Public Domain dedications do not.
  static bool requiresAttribution(String licenseName) =>
      _ccByPattern.hasMatch(licenseName);

  /// Returns the package, or a Validation failure carrying the first issue code.
  Result<SeedPackage> load(String json) {
    final inspection = inspect(json);
    final package = inspection.package;
    if (package != null && inspection.issues.isEmpty) return Success(package);
    return Failure(
      DomainFailure(
        FailureKind.validation,
        inspection.issues.isEmpty
            ? 'seed.invalid_package'
            : inspection.issues.first.code,
      ),
    );
  }

  SeedInspection inspect(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return SeedInspection(null, const [
        SeedIssue(r'$', 'seed.malformed_json'),
      ]);
    }
    final parser = _Parser();
    final package = parser.parse(decoded);
    return SeedInspection(
      parser.issues.isEmpty ? package : null,
      parser.issues,
    );
  }
}

final class _Parser {
  final List<SeedIssue> issues = [];
  static final _zone = RegExp(r'(Z|[+-]\d{2}:\d{2})$');

  void _add(String path, String code) {
    if (issues.length < SeedPackageLoader.maxReportedIssues) {
      issues.add(SeedIssue(path, code));
    }
  }

  Map<String, Object?>? _object(Object? value, String path) {
    if (value is Map<String, Object?>) return value;
    _add(path, 'seed.invalid_type');
    return null;
  }

  List<Object?> _array(Object? value, String path) {
    if (value == null) return const [];
    if (value is List<Object?>) return value;
    _add(path, 'seed.invalid_type');
    return const [];
  }

  void _allowOnly(Map<String, Object?> map, Set<String> keys, String path) {
    for (final key in map.keys) {
      if (!keys.contains(key)) _add('$path.$key', 'seed.unknown_field');
    }
  }

  String? _text(
    Map<String, Object?> map,
    String key,
    String path, {
    bool required = true,
  }) {
    final value = map[key];
    if (value == null) {
      if (required) _add('$path.$key', 'seed.required_text_missing');
      return null;
    }
    if (value is! String) {
      _add('$path.$key', 'seed.invalid_type');
      return null;
    }
    if (value.trim().isEmpty) {
      // Blank optional text is rejected too: absence must be explicit null.
      _add('$path.$key', 'seed.required_text_missing');
      return null;
    }
    return value;
  }

  DateTime? _time(
    Map<String, Object?> map,
    String key,
    String path, {
    bool required = true,
  }) {
    final raw = _text(map, key, path, required: required);
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    // A timestamp without an explicit zone would be silently local-time.
    if (parsed == null || !_zone.hasMatch(raw)) {
      _add('$path.$key', 'seed.invalid_timestamp');
      return null;
    }
    return parsed.toUtc();
  }

  T? _enum<T extends Enum>(
    Map<String, Object?> map,
    String key,
    String path,
    List<T> values,
  ) {
    final raw = _text(map, key, path);
    if (raw == null) return null;
    final value = knownEnum(values, raw);
    if (value == null) _add('$path.$key', 'seed.invalid_enum');
    return value;
  }

  void _requireApproved(Map<String, Object?> map, String path) {
    if (map['reviewStatus'] != SeedPackageLoader.approvedReviewStatus) {
      _add('$path.reviewStatus', 'seed.record_not_approved');
    }
  }

  void _requireVerified(Map<String, Object?> map, String path) {
    final raw = map['verificationStatus'];
    if (raw is! String || knownEnum(VerificationStatus.values, raw) == null) {
      _add('$path.verificationStatus', 'seed.invalid_enum');
    } else if (raw != VerificationStatus.verified.name) {
      _add('$path.verificationStatus', 'seed.record_not_verified');
    }
  }

  List<SourceRef> _sourceRefs(
    Map<String, Object?> map,
    String path,
    Map<String, SourceRef> registry,
  ) {
    final raw = map['sourceIds'];
    if (raw is! List<Object?> || raw.isEmpty) {
      _add('$path.sourceIds', 'seed.source_or_license_missing');
      return const [];
    }
    final result = <SourceRef>[];
    final seen = <String>{};
    for (var i = 0; i < raw.length; i++) {
      final id = raw[i];
      final source = id is String ? registry[id] : null;
      if (source == null) {
        _add('$path.sourceIds[$i]', 'seed.unknown_source');
      } else if (seen.add(source.id)) {
        result.add(source);
      }
    }
    return result;
  }

  SeedPackage? parse(Object? decoded) {
    final top = _object(decoded, r'$');
    if (top == null) return null;
    _allowOnly(top, {
      'format',
      'formatVersion',
      'packageId',
      'version',
      'review',
      'sources',
      'roots',
      'affixes',
      'words',
      'components',
      'examples',
    }, r'$');
    if (top['format'] != SeedPackageLoader.formatName) {
      _add(r'$.format', 'seed.unsupported_format');
    }
    if (top['formatVersion'] != SeedPackageLoader.supportedFormatVersion) {
      _add(r'$.formatVersion', 'seed.unsupported_format_version');
    }
    final packageId = _text(top, 'packageId', r'$');
    final version = top['version'];
    if (version is! int || version <= 0) {
      _add(r'$.version', 'seed.invalid_manifest');
    }

    String? reviewedBy;
    String? reviewReference;
    DateTime? reviewedAt;
    final review = _object(top['review'], r'$.review');
    if (review != null) {
      _allowOnly(review, {
        'reviewedBy',
        'reviewReference',
        'reviewedAt',
        'approvedForRedistribution',
      }, r'$.review');
      reviewedBy = _text(review, 'reviewedBy', r'$.review');
      reviewReference = _text(review, 'reviewReference', r'$.review');
      reviewedAt = _time(review, 'reviewedAt', r'$.review');
      if (review['approvedForRedistribution'] != true) {
        _add(r'$.review.approvedForRedistribution', 'seed.review_required');
      }
    }

    final registry = <String, SourceRef>{};
    final sourceList = _array(top['sources'], r'$.sources');
    for (var i = 0; i < sourceList.length; i++) {
      final path = '\$.sources[$i]';
      final map = _object(sourceList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'id',
        'title',
        'publisher',
        'edition',
        'url',
        'locator',
        'licenseName',
        'licenseUrl',
        'attributionText',
        'accessedAt',
        'redistributionDecision',
      }, path);
      final id = _text(map, 'id', path);
      final title = _text(map, 'title', path);
      final license = _text(map, 'licenseName', path);
      final url = _text(map, 'url', path, required: false);
      final locator = _text(map, 'locator', path, required: false);
      if (url == null && locator == null) {
        _add(path, 'seed.source_or_license_missing');
      }
      if (map['redistributionDecision'] !=
          SeedPackageLoader.approvedRedistribution) {
        _add('$path.redistributionDecision', 'seed.source_not_redistributable');
      }
      final accessedAt = _time(map, 'accessedAt', path, required: false);
      final publisher = _text(map, 'publisher', path, required: false);
      final edition = _text(map, 'edition', path, required: false);
      final licenseUrl = _text(map, 'licenseUrl', path, required: false);
      final requiresAttribution =
          license != null && SeedPackageLoader.requiresAttribution(license);
      String? attribution;
      if (requiresAttribution) {
        final rawAttribution = map['attributionText'];
        if (rawAttribution == null ||
            (rawAttribution is String && rawAttribution.trim().isEmpty)) {
          _add('$path.attributionText', 'seed.attribution_required');
        } else if (rawAttribution is String) {
          attribution = rawAttribution;
        } else {
          _add('$path.attributionText', 'seed.invalid_type');
        }
      } else {
        attribution = _text(map, 'attributionText', path, required: false);
      }
      if (id == null || title == null || license == null) continue;
      if (registry.containsKey(id)) {
        _add('$path.id', 'seed.duplicate_source_id');
        continue;
      }
      registry[id] = SourceRef(
        id: id,
        title: title,
        publisher: publisher,
        edition: edition,
        url: url,
        locator: locator,
        licenseName: license,
        licenseUrl: licenseUrl,
        attributionText: attribution,
        accessedAt: accessedAt,
      );
    }

    final roots = <Root>[];
    final rootList = _array(top['roots'], r'$.roots');
    for (var i = 0; i < rootList.length; i++) {
      final path = '\$.roots[$i]';
      final map = _object(rootList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'id',
        'lemma',
        'displayForm',
        'language',
        'meaning',
        'originNote',
        'reviewStatus',
        'verificationStatus',
        'sourceIds',
      }, path);
      _requireApproved(map, path);
      _requireVerified(map, path);
      final id = _text(map, 'id', path);
      final lemma = _text(map, 'lemma', path);
      final display = _text(map, 'displayForm', path);
      final language = _text(map, 'language', path);
      final meaning = _text(map, 'meaning', path);
      final note = _text(map, 'originNote', path, required: false);
      final sources = _sourceRefs(map, path, registry);
      if ([id, lemma, display, language, meaning].contains(null)) continue;
      roots.add(
        Root(
          id: id!,
          lemma: lemma!,
          displayForm: display!,
          language: language!,
          meaning: meaning!,
          originNote: note,
          verificationStatus: VerificationStatus.verified,
          sources: sources,
        ),
      );
    }

    final affixes = <Affix>[];
    final affixList = _array(top['affixes'], r'$.affixes');
    for (var i = 0; i < affixList.length; i++) {
      final path = '\$.affixes[$i]';
      final map = _object(affixList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'id',
        'form',
        'kind',
        'meaning',
        'reviewStatus',
        'verificationStatus',
        'sourceIds',
      }, path);
      _requireApproved(map, path);
      _requireVerified(map, path);
      final id = _text(map, 'id', path);
      final form = _text(map, 'form', path);
      final kind = _enum(map, 'kind', path, AffixKind.values);
      final meaning = _text(map, 'meaning', path);
      final sources = _sourceRefs(map, path, registry);
      if ([id, form, kind, meaning].contains(null)) continue;
      affixes.add(
        Affix(
          id: id!,
          form: form!,
          kind: kind!,
          meaning: meaning!,
          verificationStatus: VerificationStatus.verified,
          sources: sources,
        ),
      );
    }

    final words = <Word>[];
    final wordList = _array(top['words'], r'$.words');
    for (var i = 0; i < wordList.length; i++) {
      final path = '\$.words[$i]';
      final map = _object(wordList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'id',
        'word',
        'normalizedWord',
        'partOfSpeech',
        'definition',
        'translation',
        'pronunciationRef',
        'reviewStatus',
        'sourceIds',
      }, path);
      _requireApproved(map, path);
      final id = _text(map, 'id', path);
      final word = _text(map, 'word', path);
      final normalized = _text(map, 'normalizedWord', path);
      final definition = _text(map, 'definition', path);
      // The learner-facing Chinese meaning is mandatory; an empty one is the
      // exact Muse defect (46 words) that must never reach the app.
      final translation = _text(map, 'translation', path);
      final pos = _text(map, 'partOfSpeech', path, required: false);
      final pron = _text(map, 'pronunciationRef', path, required: false);
      final sources = _sourceRefs(map, path, registry);
      if ([id, word, normalized, definition, translation].contains(null)) {
        continue;
      }
      words.add(
        Word(
          id: id!,
          word: word!,
          normalizedWord: normalized!,
          partOfSpeech: pos,
          definition: definition!,
          translation: translation,
          pronunciationRef: pron,
          sources: sources,
        ),
      );
    }

    final components = <WordComponent>[];
    final componentList = _array(top['components'], r'$.components');
    for (var i = 0; i < componentList.length; i++) {
      final path = '\$.components[$i]';
      final map = _object(componentList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'wordId',
        'componentType',
        'componentId',
        'role',
        'confidence',
        'reviewStatus',
        'sourceIds',
      }, path);
      _requireApproved(map, path);
      final wordId = _text(map, 'wordId', path);
      final type = _enum(map, 'componentType', path, ComponentType.values);
      final componentId = _text(map, 'componentId', path);
      final role = _enum(map, 'role', path, ComponentRole.values);
      final rawConfidence = map['confidence'];
      double? confidence;
      if (rawConfidence != null) {
        if (rawConfidence is! num ||
            !rawConfidence.isFinite ||
            rawConfidence < 0 ||
            rawConfidence > 1) {
          _add('$path.confidence', 'seed.invalid_confidence');
        } else {
          confidence = rawConfidence.toDouble();
        }
      }
      final sources = _sourceRefs(map, path, registry);
      if ([wordId, type, componentId, role].contains(null)) continue;
      components.add(
        WordComponent(
          wordId: wordId!,
          componentType: type!,
          componentId: componentId!,
          role: role!,
          confidence: confidence,
          sources: sources,
        ),
      );
    }

    final examples = <ExampleSentence>[];
    final exampleList = _array(top['examples'], r'$.examples');
    for (var i = 0; i < exampleList.length; i++) {
      final path = '\$.examples[$i]';
      final map = _object(exampleList[i], path);
      if (map == null) continue;
      _allowOnly(map, {
        'id',
        'wordId',
        'sentence',
        'translation',
        'reviewStatus',
        'sourceIds',
      }, path);
      _requireApproved(map, path);
      final id = _text(map, 'id', path);
      final wordId = _text(map, 'wordId', path);
      final sentence = _text(map, 'sentence', path);
      final translation = _text(map, 'translation', path, required: false);
      final sources = _sourceRefs(map, path, registry);
      if ([id, wordId, sentence].contains(null)) continue;
      examples.add(
        ExampleSentence(
          id: id!,
          wordId: wordId!,
          sentence: sentence!,
          translation: translation,
          sources: sources,
        ),
      );
    }

    _checkReferences(roots, affixes, words, components, examples);
    if (roots.isEmpty && words.isEmpty && issues.isEmpty) {
      _add(r'$', 'seed.empty_package');
    }
    if (issues.isNotEmpty ||
        packageId == null ||
        reviewedBy == null ||
        reviewReference == null ||
        reviewedAt == null ||
        version is! int) {
      return null;
    }
    return SeedPackage(
      packageId: packageId,
      version: version,
      reviewedBy: reviewedBy,
      reviewReference: reviewReference,
      reviewedAt: reviewedAt,
      approvedForRedistribution: true,
      roots: roots,
      affixes: affixes,
      words: words,
      components: components,
      examples: examples,
    );
  }

  void _duplicates(Iterable<String> ids, String collection) {
    final seen = <String>{};
    var index = 0;
    for (final id in ids) {
      if (!seen.add(id)) _add('\$.$collection[$index].id', 'seed.duplicate_id');
      index++;
    }
  }

  void _checkReferences(
    List<Root> roots,
    List<Affix> affixes,
    List<Word> words,
    List<WordComponent> components,
    List<ExampleSentence> examples,
  ) {
    _duplicates(roots.map((r) => r.id), 'roots');
    _duplicates(affixes.map((a) => a.id), 'affixes');
    _duplicates(words.map((w) => w.id), 'words');
    _duplicates(examples.map((e) => e.id), 'examples');
    final rootIds = roots.map((r) => r.id).toSet();
    final affixIds = affixes.map((a) => a.id).toSet();
    final wordIds = words.map((w) => w.id).toSet();
    final keys = <(String, ComponentType, String, ComponentRole)>{};
    for (var i = 0; i < components.length; i++) {
      final c = components[i];
      final targets = c.componentType == ComponentType.root
          ? rootIds
          : affixIds;
      if (!wordIds.contains(c.wordId) || !targets.contains(c.componentId)) {
        _add('\$.components[$i]', 'seed.dangling_component');
      }
      if (!keys.add((c.wordId, c.componentType, c.componentId, c.role))) {
        _add('\$.components[$i]', 'seed.duplicate_component');
      }
    }
    for (var i = 0; i < examples.length; i++) {
      if (!wordIds.contains(examples[i].wordId)) {
        _add('\$.examples[$i].wordId', 'seed.dangling_example');
      }
    }
  }
}
