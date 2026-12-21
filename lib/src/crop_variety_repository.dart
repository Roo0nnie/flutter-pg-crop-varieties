import 'package:flutter/services.dart';

import 'crop_variety.dart';
import 'crop_variety_data_exception.dart';
import 'crop_variety_data_source.dart';

/// Provides cached, offline lookups over the bundled crop-variety data.
final class CropVarietyRepository {
  /// Creates a repository backed by this package's bundled JSON asset.
  CropVarietyRepository({AssetBundle? assetBundle})
      : this._(
          CropVarietyDataSource(
            () => (assetBundle ?? rootBundle).loadString(_packageAssetPath),
          ),
        );

  /// Creates a repository with an injected JSON loader.
  ///
  /// This is useful for tests and applications that manage their own trusted
  /// copy of the same data contract.
  CropVarietyRepository.fromJsonLoader(Future<String> Function() jsonLoader)
      : this._(CropVarietyDataSource(jsonLoader));

  CropVarietyRepository._(this._dataSource);

  static const _packageAssetPath =
      'packages/ph_crop_varieties/lib/data/varieties_clean.json';

  final CropVarietyDataSource _dataSource;
  List<CropVariety>? _cachedVarieties;
  Future<List<CropVariety>>? _loadInProgress;

  Future<List<CropVariety>> getGenericVarieties({
    required String lineCode,
    required int region,
  }) async {
    final normalizedLineCode = _normalizeLineCode(lineCode);
    final expectedPrefix = switch (normalizedLineCode) {
      'RC' => 'RICE',
      'CR' => 'CORN',
      _ => null,
    };
    if (expectedPrefix == null || region < 1 || region > 13) {
      return const <CropVariety>[];
    }

    final grouped = <String, List<CropVariety>>{};
    for (final variety in await _loadVarieties()) {
      if (_normalizeLineCode(variety.lineCode) != normalizedLineCode ||
          variety.region != region) {
        continue;
      }
      final nameKey = _normalizeGenericVarietyName(variety.varietyName);
      if (!RegExp('^$expectedPrefix[1-9][0-9]*DAYS\$').hasMatch(nameKey)) {
        continue;
      }
      grouped.putIfAbsent(nameKey, () => <CropVariety>[]).add(variety);
    }

    final choices = <CropVariety>[];
    for (final entry in grouped.entries) {
      final signatures = <({int varietyId, String growthStage})>{};
      var hasInvalidGroup = false;
      for (final variety in entry.value) {
        final sourceStage = variety.growthStage;
        if (sourceStage == null) {
          hasInvalidGroup = true;
          break;
        }
        final normalizedStage = _normalizeGrowthStage(sourceStage);
        if (!RegExp(r'^days[1-9][0-9]*$').hasMatch(normalizedStage)) {
          hasInvalidGroup = true;
          break;
        }
        signatures.add((
          varietyId: variety.varietyId,
          growthStage: normalizedStage,
        ));
      }
      if (hasInvalidGroup || signatures.length != 1) continue;
      final signature = signatures.single;
      choices.add(entry.value.firstWhere(
        (variety) =>
            variety.varietyId == signature.varietyId &&
            variety.growthStage != null &&
            _normalizeGrowthStage(variety.growthStage!) ==
                signature.growthStage,
      ));
    }

    choices.sort((left, right) {
      final leftKey = _normalizeGenericVarietyName(left.varietyName);
      final rightKey = _normalizeGenericVarietyName(right.varietyName);
      final dayComparison =
          _genericNameDays(leftKey).compareTo(_genericNameDays(rightKey));
      if (dayComparison != 0) return dayComparison;
      final nameComparison = leftKey.compareTo(rightKey);
      return nameComparison != 0
          ? nameComparison
          : left.varietyId.compareTo(right.varietyId);
    });
    return List<CropVariety>.unmodifiable(choices);
  }

  Future<CropVariety?> findGenericVariety({
    required String lineCode,
    required int region,
    required String varietyName,
  }) async {
    final nameKey = _normalizeGenericVarietyName(varietyName);
    if (nameKey.isEmpty) return null;
    for (final choice in await getGenericVarieties(
      lineCode: lineCode,
      region: region,
    )) {
      if (_normalizeGenericVarietyName(choice.varietyName) == nameKey) {
        return choice;
      }
    }
    return null;
  }

  /// Returns the selectable growth stages available for [lineCode] and
  /// [region], ordered by their numeric day value.
  ///
  /// Only normalized `daysN` values where `N` is positive are returned.
  Future<List<String>> getGrowthStages({
    required String lineCode,
    required int region,
  }) async {
    final normalizedLineCode = _normalizeLineCode(lineCode);
    if (normalizedLineCode.isEmpty || region < 1 || region > 13) {
      return const <String>[];
    }

    final varieties = await _loadVarieties();
    final stages = <String>{};
    for (final variety in varieties) {
      if (_normalizeLineCode(variety.lineCode) != normalizedLineCode ||
          variety.region != region) {
        continue;
      }

      final sourceStage = variety.growthStage;
      if (sourceStage == null) {
        continue;
      }
      final normalizedStage = _normalizeGrowthStage(sourceStage);
      final match = RegExp(r'^days([0-9]+)$').firstMatch(normalizedStage);
      final days = match == null ? null : int.tryParse(match.group(1)!);
      if (days == null || days < 1) {
        continue;
      }
      stages.add(normalizedStage);
    }

    final sorted = stages.toList()
      ..sort((left, right) {
        final leftDays = int.parse(left.substring(4));
        final rightDays = int.parse(right.substring(4));
        final dayComparison = leftDays.compareTo(rightDays);
        return dayComparison != 0 ? dayComparison : left.compareTo(right);
      });
    return List<String>.unmodifiable(sorted);
  }

  /// Returns all choices matching [lineCode], [region], and [growthStage].
  ///
  /// Identical choices are returned once. Distinct choices remain separate
  /// even when they share the same variety ID.
  Future<List<CropVariety>> getVarieties({
    required String lineCode,
    required int region,
    required String growthStage,
  }) async {
    final normalizedLineCode = _normalizeLineCode(lineCode);
    final normalizedGrowthStage = _normalizeGrowthStage(growthStage);
    if (normalizedLineCode.isEmpty ||
        normalizedGrowthStage.isEmpty ||
        region < 1 ||
        region > 13) {
      return const <CropVariety>[];
    }

    final varieties = await _loadVarieties();
    final matchesByKey = <({
      String lineCode,
      int region,
      String growthStage,
      String varietyName,
      int varietyId,
    }),
        CropVariety>{};

    for (final variety in varieties) {
      final sourceGrowthStage = variety.growthStage;
      if (_normalizeLineCode(variety.lineCode) != normalizedLineCode ||
          variety.region != region ||
          sourceGrowthStage == null ||
          _normalizeGrowthStage(sourceGrowthStage) != normalizedGrowthStage) {
        continue;
      }

      final key = (
        lineCode: normalizedLineCode,
        region: variety.region,
        growthStage: normalizedGrowthStage,
        varietyName: _normalizeVarietyName(variety.varietyName),
        varietyId: variety.varietyId,
      );
      matchesByKey.putIfAbsent(key, () => variety);
    }

    final matches = matchesByKey.values.toList()
      ..sort((left, right) {
        final nameComparison = _normalizeVarietyName(left.varietyName)
            .compareTo(_normalizeVarietyName(right.varietyName));
        if (nameComparison != 0) {
          return nameComparison;
        }
        return left.varietyId.compareTo(right.varietyId);
      });
    return List<CropVariety>.unmodifiable(matches);
  }

  /// Resolves one farmer-selected variety under the complete lookup key.
  ///
  /// Returns `null` when the selection does not exist. Throws
  /// [CropVarietyDataException] when the exact selected name maps to multiple
  /// IDs under the same line code, region, and growth stage.
  Future<CropVariety?> findVariety({
    required String lineCode,
    required int region,
    required String growthStage,
    required String varietyName,
  }) async {
    final normalizedName = _normalizeVarietyName(varietyName);
    if (normalizedName.isEmpty) {
      return null;
    }

    final choices = await getVarieties(
      lineCode: lineCode,
      region: region,
      growthStage: growthStage,
    );
    final matches = choices
        .where(
          (choice) =>
              _normalizeVarietyName(choice.varietyName) == normalizedName,
        )
        .toList(growable: false);
    if (matches.isEmpty) {
      return null;
    }

    final ids = matches.map((choice) => choice.varietyId).toSet().toList()
      ..sort();
    if (ids.length > 1) {
      throw CropVarietyDataException(
        'The crop variety selection is ambiguous for '
        'lineCode "${_normalizeLineCode(lineCode)}", '
        'Region $region, growthStage '
        '"${_normalizeGrowthStage(growthStage)}", and varietyName '
        '"${varietyName.trim()}": IDs ${ids.join(', ')}.',
      );
    }

    return matches.first;
  }

  /// Returns every high-value crop (`HV`) variety in the exact [region].
  ///
  /// Unlike the stage-first [getVarieties], this lookup does not filter by
  /// growth stage, so HV records whose `growthStage` is `null`, blank, or
  /// `"0"` are included. Identical records are returned once. Results are
  /// immutable and sorted by variety name (case-insensitive), then variety
  /// ID. Returns an empty list when [region] is outside 1 through 13.
  Future<List<CropVariety>> getHighValueCropVarieties({
    required int region,
  }) async {
    if (region < 1 || region > 13) {
      return const <CropVariety>[];
    }

    final matches = <CropVariety>{};
    for (final variety in await _loadVarieties()) {
      if (_normalizeLineCode(variety.lineCode) != _highValueCropLineCode ||
          variety.region != region) {
        continue;
      }
      matches.add(variety);
    }

    final sorted = matches.toList()
      ..sort((left, right) {
        final nameComparison = _normalizeVarietyName(left.varietyName)
            .compareTo(_normalizeVarietyName(right.varietyName));
        return nameComparison != 0
            ? nameComparison
            : left.varietyId.compareTo(right.varietyId);
      });
    return List<CropVariety>.unmodifiable(sorted);
  }

  /// Resolves the variety with [varietyId] in the exact [region].
  ///
  /// [lineCode] defaults to `HV`, which lets callers map an HV
  /// `ProductID` back to its regional variety record without collisions
  /// from the same ID in another region or line code. Returns `null` when
  /// no record matches, or when [region] is outside 1 through 13.
  ///
  /// Throws [CropVarietyDataException] when the same region, line code,
  /// and ID map to records that differ in variety name or growth stage.
  Future<CropVariety?> findVarietyByRegionAndId({
    required int region,
    required int varietyId,
    String lineCode = _highValueCropLineCode,
  }) async {
    final normalizedLineCode = _normalizeLineCode(lineCode);
    if (normalizedLineCode.isEmpty ||
        varietyId <= 0 ||
        region < 1 ||
        region > 13) {
      return null;
    }

    final matches = <CropVariety>{};
    for (final variety in await _loadVarieties()) {
      if (variety.varietyId == varietyId &&
          variety.region == region &&
          _normalizeLineCode(variety.lineCode) == normalizedLineCode) {
        matches.add(variety);
      }
    }

    if (matches.isEmpty) {
      return null;
    }
    if (matches.length > 1) {
      throw CropVarietyDataException(
        'The crop variety ID is ambiguous for '
        'lineCode "$normalizedLineCode", Region $region, and '
        'varietyID $varietyId: ${matches.length} distinct records.',
      );
    }
    return matches.single;
  }

  Future<List<CropVariety>> _loadVarieties() async {
    final cached = _cachedVarieties;
    if (cached != null) {
      return cached;
    }

    final existingLoad = _loadInProgress;
    if (existingLoad != null) {
      return existingLoad;
    }

    final load = _dataSource.load();
    _loadInProgress = load;
    try {
      final varieties = await load;
      final immutable = List<CropVariety>.unmodifiable(varieties);
      _cachedVarieties = immutable;
      return immutable;
    } finally {
      if (identical(_loadInProgress, load)) {
        _loadInProgress = null;
      }
    }
  }

  static const _highValueCropLineCode = 'HV';

  static String _normalizeLineCode(String value) => value.trim().toUpperCase();

  static String _normalizeGrowthStage(String value) =>
      value.trim().toLowerCase();

  static String _normalizeVarietyName(String value) =>
      value.trim().toLowerCase();

  static String _normalizeGenericVarietyName(String value) =>
      value.replaceAll(RegExp(r'\s+'), '').toUpperCase();

  static int _genericNameDays(String normalizedName) => int.parse(
        RegExp(r'[1-9][0-9]*').firstMatch(normalizedName)!.group(0)!,
      );
}
