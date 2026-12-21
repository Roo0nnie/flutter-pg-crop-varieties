import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ph_crop_varieties/ph_crop_varieties.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, Object?>> records;
  late CropVarietyRepository bundled;

  setUpAll(() async {
    final source = await File('lib/data/varieties_clean.json').readAsString();
    records = (jsonDecode(source) as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(Map<String, Object?>.from)
        .toList();
  });

  setUp(() {
    bundled = CropVarietyRepository();
  });

  List<Map<String, Object?>> bundledWhere(
    bool Function(Map<String, Object?> record) predicate,
  ) =>
      records.where(predicate).toList();

  bool isHv(Map<String, Object?> record) =>
      (record['lineCode']! as String).trim().toUpperCase() == 'HV';

  group('bundled data converted from the verified CSV', () {
    test('contains 7,454 active records across all 13 regions', () {
      expect(records, hasLength(7454));
      expect(
        records.map((record) => record['Region']).toSet(),
        <int>{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13},
      );
    });

    test('contains Region 10 records for HV, RC, and CR', () {
      final region10 = bundledWhere((record) => record['Region'] == 10);
      expect(region10, hasLength(530));
      expect(
        region10.where((record) => record['lineCode'] == 'HV'),
        hasLength(96),
      );
      expect(
        region10.where((record) => record['lineCode'] == 'RC'),
        hasLength(213),
      );
      expect(
        region10.where((record) => record['lineCode'] == 'CR'),
        hasLength(221),
      );
    });

    test('keeps only ID 572 for Region 5 RICE135DAYS', () {
      final region5Rice135 = bundledWhere(
        (record) =>
            record['Region'] == 5 && record['varietyName'] == 'RICE135DAYS',
      );
      expect(
        region5Rice135.map((record) => record['varietyID']),
        <int>[572],
      );
    });

    test('keeps Region 1 HV records clean with 119 unique variety IDs', () {
      final region1Hv = bundledWhere(
        (record) => record['Region'] == 1 && isHv(record),
      );
      expect(region1Hv, hasLength(119));
      expect(
        region1Hv.map((record) => record['varietyID']).toSet(),
        hasLength(119),
      );
    });

    test('has 1,296 HV records with unique (Region, varietyID) pairs', () {
      final hv = bundledWhere(isHv);
      expect(hv, hasLength(1296));
      final pairs =
          hv.map((record) => (record['Region'], record['varietyID'])).toSet();
      expect(pairs, hasLength(hv.length));

      final namesByPair = <(Object?, Object?), Set<Object?>>{};
      for (final record in hv) {
        namesByPair.putIfAbsent(
          (record['Region'], record['varietyID']),
          () => <Object?>{},
        ).add(record['varietyName']);
      }
      expect(namesByPair.values.every((names) => names.length == 1), isTrue);
    });

    test('stores no "NULL" text and no line code with surrounding spaces', () {
      expect(
        records.where((record) => record['growthStage'] == 'NULL'),
        isEmpty,
      );
      expect(
        records.where((record) {
          final lineCode = record['lineCode']! as String;
          return lineCode != lineCode.trim();
        }),
        isEmpty,
      );
      expect(
        records.map((record) => record['lineCode']).toSet(),
        <String>{'RC', 'CR', 'HV', 'FS'},
      );
    });

    test('excludes the inactive RC row id 3811 (varietyID 582, Region 5)', () {
      expect(
        bundledWhere(
          (record) =>
              record['varietyID'] == 582 &&
              record['Region'] == 5 &&
              record['lineCode'] == 'RC' &&
              record['varietyName'] == 'NSIC RC222 (TUBIGAN 18) TPR',
        ),
        isEmpty,
      );
    });

    test('keeps repaired non-ASCII variety names', () {
      final names = records
          .map((record) => record['varietyName']! as String)
          .where((name) => name.runes.any((rune) => rune > 127))
          .toSet();
      expect(names, contains('PSB RC82 (PE\u00d1ARANDA)'));
      expect(names.any((name) => name.contains('\u00c3')), isFalse);
    });
  });

  group('getHighValueCropVarieties', () {
    test('lists all HV varieties for every region, ignoring growth stage',
        () async {
      var total = 0;
      for (var region = 1; region <= 13; region++) {
        final expected = bundledWhere(
          (record) => record['Region'] == region && isHv(record),
        ).length;
        final hv = await bundled.getHighValueCropVarieties(region: region);
        expect(hv, hasLength(expected), reason: 'Region $region');
        expect(hv.every((variety) => variety.lineCode == 'HV'), isTrue);
        expect(hv.every((variety) => variety.region == region), isTrue);
        total += hv.length;
      }
      expect(total, 1296);
    });

    test('returns Region 10 HV varieties', () async {
      final hv = await bundled.getHighValueCropVarieties(region: 10);
      expect(hv, hasLength(96));
    });

    test('returns Region 1 HV varieties without duplicates', () async {
      final hv = await bundled.getHighValueCropVarieties(region: 1);
      expect(hv, hasLength(119));
      expect(hv.map((variety) => variety.varietyId).toSet(), hasLength(119));
    });

    test('includes HV rows whose growth stage is null, blank, or "0"',
        () async {
      final region8 = await bundled.getHighValueCropVarieties(region: 8);
      final expectedUnclassified = bundledWhere(
        (record) =>
            record['Region'] == 8 &&
            isHv(record) &&
            (record['growthStage'] == null ||
                record['growthStage'] == '' ||
                record['growthStage'] == '0'),
      );
      expect(expectedUnclassified, isNotEmpty);

      for (final record in expectedUnclassified) {
        expect(
          region8.where(
            (variety) => variety.varietyId == record['varietyID'],
          ),
          hasLength(1),
          reason: 'varietyID ${record['varietyID']}',
        );
      }
      expect(region8.any((variety) => variety.growthStage == null), isTrue);
      expect(region8.any((variety) => variety.growthStage == ''), isTrue);
      expect(region8.any((variety) => variety.growthStage == '0'), isTrue);

      var nullStages = 0;
      for (var region = 1; region <= 13; region++) {
        nullStages += (await bundled.getHighValueCropVarieties(region: region))
            .where((variety) => variety.growthStage == null)
            .length;
      }
      expect(nullStages, 502);
    });

    test('sorts results by variety name and returns an immutable list',
        () async {
      final hv = await bundled.getHighValueCropVarieties(region: 10);
      final names = hv
          .map((variety) => variety.varietyName.trim().toLowerCase())
          .toList();
      final sorted = List<String>.of(names)..sort();
      expect(names, sorted);
      expect(() => hv.removeLast(), throwsUnsupportedError);
    });

    test('returns an empty list for a region outside 1 through 13', () async {
      expect(await bundled.getHighValueCropVarieties(region: 0), isEmpty);
      expect(await bundled.getHighValueCropVarieties(region: 14), isEmpty);
    });

    test('deduplicates identical records from an injected loader', () async {
      final repository = CropVarietyRepository.fromJsonLoader(
        () async => jsonEncode(<Map<String, Object?>>[
          _record(158, 'HV', 'Abaca', null, 1),
          _record(158, 'HV', 'Abaca', null, 1),
          _record(422, 'HV', 'MANGO TREE', '', 1),
          _record(1, 'RC', 'NSIC RC150', 'days110', 1),
          _record(158, 'HV', 'Abaca', null, 2),
        ]),
      );

      final hv = await repository.getHighValueCropVarieties(region: 1);
      expect(
        hv.map((variety) => variety.varietyId),
        <int>[158, 422],
      );
    });
  });

  group('findVarietyByRegionAndId', () {
    test('resolves every HV record by its own region and variety ID', () async {
      for (final record in bundledWhere(isHv)) {
        final found = await bundled.findVarietyByRegionAndId(
          region: record['Region']! as int,
          varietyId: record['varietyID']! as int,
        );
        expect(found, isNotNull);
        expect(found!.varietyName, record['varietyName']);
        expect(found.region, record['Region']);
        expect(found.lineCode, 'HV');
      }
    });

    test('returns the exact regional entry when an ID exists in many regions',
        () async {
      final regionsById = <int, Set<int>>{};
      for (final record in bundledWhere(isHv)) {
        regionsById
            .putIfAbsent(record['varietyID']! as int, () => <int>{})
            .add(record['Region']! as int);
      }
      final sharedId =
          regionsById.entries.firstWhere((entry) => entry.value.length > 1).key;

      for (final region in regionsById[sharedId]!) {
        final found = await bundled.findVarietyByRegionAndId(
          region: region,
          varietyId: sharedId,
        );
        expect(found?.region, region);
        final expectedName = bundledWhere(
          (record) =>
              isHv(record) &&
              record['Region'] == region &&
              record['varietyID'] == sharedId,
        ).single['varietyName'];
        expect(found?.varietyName, expectedName);
      }
    });

    test('does not return a record from another line code by default',
        () async {
      // varietyID 421 is HV CELERY in Region 1 but CR in other regions.
      final celery = await bundled.findVarietyByRegionAndId(
        region: 1,
        varietyId: 421,
      );
      expect(celery?.varietyName, 'CELERY');

      final corn = await bundled.findVarietyByRegionAndId(
        region: 10,
        varietyId: 421,
      );
      expect(corn, isNull);

      final cornByLine = await bundled.findVarietyByRegionAndId(
        region: 10,
        varietyId: 421,
        lineCode: 'cr',
      );
      expect(cornByLine?.varietyName, 'CORN 150 DAYS');
      expect(cornByLine?.lineCode, 'CR');
    });

    test('returns null when the ID is absent or inputs are invalid', () async {
      expect(
        await bundled.findVarietyByRegionAndId(region: 1, varietyId: 999999),
        isNull,
      );
      expect(
        await bundled.findVarietyByRegionAndId(region: 0, varietyId: 158),
        isNull,
      );
      expect(
        await bundled.findVarietyByRegionAndId(region: 1, varietyId: 0),
        isNull,
      );
      expect(
        await bundled.findVarietyByRegionAndId(
          region: 1,
          varietyId: 158,
          lineCode: ' ',
        ),
        isNull,
      );
    });

    test('throws when the same region, line code, and ID are ambiguous',
        () async {
      final repository = CropVarietyRepository.fromJsonLoader(
        () async => jsonEncode(<Map<String, Object?>>[
          _record(700, 'HV', 'CROP A', null, 3),
          _record(700, 'HV', 'CROP B', null, 3),
          _record(700, 'HV', 'CROP A', null, 3),
        ]),
      );

      await expectLater(
        repository.findVarietyByRegionAndId(region: 3, varietyId: 700),
        throwsA(isA<CropVarietyDataException>()),
      );
    });
  });

  group('existing RCCR lookups remain available', () {
    test('resolves generic rice mappings from the updated data', () async {
      final rice100 = await bundled.findGenericVariety(
        lineCode: 'RC',
        region: 3,
        varietyName: 'RICE 100 DAYS',
      );
      final rice135Region1 = await bundled.findGenericVariety(
        lineCode: 'RC',
        region: 1,
        varietyName: 'RICE135DAYS',
      );

      expect((rice100?.varietyId, rice100?.growthStage), (414, 'days100'));
      expect(rice135Region1?.varietyId, 487);
    });

    test('resolves ID 406 for Regions 1 and 13', () async {
      for (final region in <int>[1, 13]) {
        final selected = await bundled.findVariety(
          lineCode: 'CR',
          region: region,
          growthStage: 'days120',
          varietyName: 'PSB Cn-01 (USMARC 104)',
        );
        expect(selected?.varietyId, 406);
      }
    });

    test('serves Region 10 rice and corn through existing lookups', () async {
      final stages = await bundled.getGrowthStages(
        lineCode: 'RC',
        region: 10,
      );
      expect(stages, isNotEmpty);

      final corn = await bundled.getVarieties(
        lineCode: 'CR',
        region: 10,
        growthStage: 'days130',
      );
      expect(corn.any((variety) => variety.varietyId == 421), isTrue);
    });
  });
}

Map<String, Object?> _record(
  int varietyId,
  String lineCode,
  String varietyName,
  String? growthStage,
  int region,
) {
  return <String, Object?>{
    'varietyID': varietyId,
    'lineCode': lineCode,
    'varietyName': varietyName,
    'growthStage': growthStage,
    'Region': region,
  };
}
