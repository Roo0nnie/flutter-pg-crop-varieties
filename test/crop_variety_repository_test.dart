import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ph_crop_varieties/ph_crop_varieties.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CropVarietyRepository fixtures', () {
    test('returns only line-specific generic varieties for the exact region',
        () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 419,
          lineCode: 'CR',
          varietyName: 'CORN 100 DAYS',
          growthStage: 'days100',
          region: 1,
        ),
        _record(
          varietyId: 421,
          lineCode: ' cr ',
          varietyName: ' CORN 150 DAYS ',
          growthStage: 'days130',
          region: 1,
        ),
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 489,
          lineCode: 'CR',
          varietyName: 'HYBRID',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 420,
          lineCode: 'CR',
          varietyName: 'CORN 120 DAYS',
          growthStage: 'days120',
          region: 3,
        ),
        _record(
          varietyId: 414,
          lineCode: 'RC',
          varietyName: 'RICE100DAYS',
          growthStage: 'days100',
          region: 1,
        ),
      ]);

      final choices = await repository.getGenericVarieties(
        lineCode: ' cr ',
        region: 1,
      );

      expect(
        choices.map(
          (item) => (item.varietyName.trim(), item.varietyId, item.growthStage),
        ),
        <(String, int, String?)>[
          ('CORN 100 DAYS', 419, 'days100'),
          ('CORN 150 DAYS', 421, 'days130'),
        ],
      );
    });

    test('finds a generic variety without using growth stage as an input',
        () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 421,
          lineCode: 'CR',
          varietyName: 'CORN 150 DAYS',
          growthStage: 'days130',
          region: 1,
        ),
      ]);

      final selected = await repository.findGenericVariety(
        lineCode: 'cr',
        region: 1,
        varietyName: ' corn150days ',
      );

      expect(selected?.varietyId, 421);
      expect(selected?.growthStage, 'days130');
    });

    test('keeps only uniquely resolvable generic name groups', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 414,
          lineCode: 'RC',
          varietyName: 'RICE100DAYS',
          growthStage: 'days100',
          region: 3,
        ),
        _record(
          varietyId: 414,
          lineCode: ' rc ',
          varietyName: ' RICE 100 DAYS ',
          growthStage: ' DAYS100 ',
          region: 3,
        ),
        _record(
          varietyId: 416,
          lineCode: 'RC',
          varietyName: 'RICE120DAYS',
          growthStage: 'days120',
          region: 3,
        ),
        _record(
          varietyId: 999,
          lineCode: 'RC',
          varietyName: 'RICE 120 DAYS',
          growthStage: 'days120',
          region: 3,
        ),
        _record(
          varietyId: 417,
          lineCode: 'RC',
          varietyName: 'RICE130DAYS',
          growthStage: null,
          region: 3,
        ),
        _record(
          varietyId: 426,
          lineCode: 'RC',
          varietyName: 'RICE135DAYS',
          growthStage: 'seedling',
          region: 3,
        ),
      ]);

      final choices = await repository.getGenericVarieties(
        lineCode: 'RC',
        region: 3,
      );

      expect(choices, hasLength(1));
      expect(choices.single.varietyId, 414);
      expect(() => choices.add(choices.single), throwsUnsupportedError);
      expect(
        await repository.findGenericVariety(
          lineCode: 'RC',
          region: 3,
          varietyName: 'RICE120DAYS',
        ),
        isNull,
      );
    });

    test('rejects source data with non-positive variety IDs', () async {
      for (final invalidId in <int>[0, -1]) {
        final repository = _repository(<Map<String, Object?>>[
          _record(
            varietyId: invalidId,
            lineCode: 'RC',
            varietyName: 'RICE140DAYS',
            growthStage: 'days140',
            region: 3,
          ),
        ]);

        await expectLater(
          repository.getGenericVarieties(lineCode: 'RC', region: 3),
          throwsA(
            isA<CropVarietyDataException>().having(
              (error) => error.message,
              'message',
              contains('must be a positive integer'),
            ),
          ),
          reason: 'varietyID $invalidId must fail strict source parsing',
        );
      }
    });

    test('sorts by maturity embedded in the generic name', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 448,
          lineCode: 'RC',
          varietyName: 'RICE140DAYS',
          growthStage: 'days130',
          region: 1,
        ),
        _record(
          varietyId: 414,
          lineCode: 'RC',
          varietyName: 'RICE100DAYS',
          growthStage: 'days100',
          region: 1,
        ),
        _record(
          varietyId: 453,
          lineCode: 'RC',
          varietyName: 'RICE125DAYS',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final choices = await repository.getGenericVarieties(
        lineCode: 'RC',
        region: 1,
      );

      expect(
        choices.map((item) => item.varietyName),
        <String>['RICE100DAYS', 'RICE125DAYS', 'RICE140DAYS'],
      );
      expect(
        await repository.getGenericVarieties(lineCode: 'HV', region: 1),
        isEmpty,
      );
    });

    test('discovers valid growth stages in numeric day order', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 1,
          lineCode: 'RC',
          varietyName: 'LATE',
          growthStage: ' DAYS135 ',
          region: 3,
        ),
        _record(
          varietyId: 2,
          lineCode: ' rc ',
          varietyName: 'EARLY',
          growthStage: 'days100',
          region: 3,
        ),
        _record(
          varietyId: 3,
          lineCode: 'RC',
          varietyName: 'MIDDLE',
          growthStage: 'days114',
          region: 3,
        ),
        _record(
          varietyId: 4,
          lineCode: 'RC',
          varietyName: 'DUPLICATE STAGE',
          growthStage: 'DAYS100',
          region: 3,
        ),
        _record(
          varietyId: 5,
          lineCode: 'RC',
          varietyName: 'MISSING STAGE',
          growthStage: null,
          region: 3,
        ),
        _record(
          varietyId: 6,
          lineCode: 'RC',
          varietyName: 'INVALID STAGE',
          growthStage: 'seedling',
          region: 3,
        ),
        _record(
          varietyId: 7,
          lineCode: 'RC',
          varietyName: 'OTHER REGION',
          growthStage: 'days120',
          region: 4,
        ),
      ]);

      final stages = await repository.getGrowthStages(
        lineCode: ' rc ',
        region: 3,
      );

      expect(stages, orderedEquals(<String>['days100', 'days114', 'days135']));
      expect(() => stages.add('days180'), throwsUnsupportedError);
    });

    test('returns no growth stages for a region without records', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final stages = await repository.getGrowthStages(
        lineCode: 'CR',
        region: 10,
      );

      expect(stages, isEmpty);
    });

    test('filters normalized keys, removes exact duplicates, and sorts',
        () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 406,
          lineCode: ' cr ',
          varietyName: ' PSB Cn-01 (USMARC 104) ',
          growthStage: ' DAYS120 ',
          region: 1,
        ),
        _record(
          varietyId: 489,
          lineCode: 'CR',
          varietyName: 'HYBRID',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 13,
        ),
        _record(
          varietyId: 700,
          lineCode: 'CR',
          varietyName: 'NO STAGE',
          growthStage: null,
          region: 1,
        ),
      ]);

      final matches = await repository.getVarieties(
        lineCode: ' cr ',
        region: 1,
        growthStage: ' DAYS120 ',
      );

      expect(
        matches.map((variety) => variety.varietyName),
        orderedEquals(<String>['HYBRID', 'PSB Cn-01 (USMARC 104)']),
      );
      expect(matches.map((variety) => variety.varietyId), <int>[489, 406]);
      expect(
        () => matches.add(
          const CropVariety(
            varietyId: 999,
            lineCode: 'CR',
            varietyName: 'MUTATION',
            growthStage: 'days120',
            region: 1,
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('keeps distinct choices that share a variety ID', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'FIRST CHOICE',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'SECOND CHOICE',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final matches = await repository.getVarieties(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
      );

      expect(matches, hasLength(2));
      expect(matches.every((variety) => variety.varietyId == 406), isTrue);
    });

    test('returns an empty immutable list for an unknown filter', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final matches = await repository.getVarieties(
        lineCode: 'CR',
        region: 10,
        growthStage: 'days120',
      );

      expect(matches, isEmpty);
      expect(
        () => matches.add(
          const CropVariety(
            varietyId: 406,
            lineCode: 'CR',
            varietyName: 'PSB Cn-01 (USMARC 104)',
            growthStage: 'days120',
            region: 10,
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('finds the selected variety using normalized text', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final selected = await repository.findVariety(
        lineCode: 'cr',
        region: 1,
        growthStage: 'DAYS120',
        varietyName: ' psb cn-01 (usmarc 104) ',
      );

      expect(selected?.varietyId, 406);
    });

    test('returns null when the selected variety is absent', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
      ]);

      final selected = await repository.findVariety(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
        varietyName: 'UNKNOWN',
      );

      expect(selected, isNull);
    });

    test('rejects only the ambiguous exact selection being resolved', () async {
      final repository = _repository(<Map<String, Object?>>[
        _record(
          varietyId: 406,
          lineCode: 'CR',
          varietyName: 'PSB Cn-01 (USMARC 104)',
          growthStage: 'days120',
          region: 1,
        ),
        _record(
          varietyId: 226,
          lineCode: 'HV',
          varietyName: 'SPINACH',
          growthStage: 'days100',
          region: 1,
        ),
        _record(
          varietyId: 497,
          lineCode: 'HV',
          varietyName: 'spinach',
          growthStage: 'days100',
          region: 1,
        ),
      ]);

      final validSelection = await repository.findVariety(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
        varietyName: 'PSB Cn-01 (USMARC 104)',
      );
      expect(validSelection?.varietyId, 406);

      await expectLater(
        repository.findVariety(
          lineCode: 'HV',
          region: 1,
          growthStage: 'days100',
          varietyName: 'SPINACH',
        ),
        throwsA(
          isA<CropVarietyDataException>()
              .having(
                (error) => error.message,
                'message',
                contains('ambiguous'),
              )
              .having(
                (error) => error.message,
                'message',
                contains('226, 497'),
              ),
        ),
      );
    });

    test('caches data after a successful load', () async {
      var loadCount = 0;
      final repository = CropVarietyRepository.fromJsonLoader(() async {
        loadCount++;
        return jsonEncode(<Map<String, Object?>>[
          _record(
            varietyId: 406,
            lineCode: 'CR',
            varietyName: 'PSB Cn-01 (USMARC 104)',
            growthStage: 'days120',
            region: 1,
          ),
        ]);
      });

      await Future.wait(<Future<Object?>>[
        repository.getVarieties(
          lineCode: 'CR',
          region: 1,
          growthStage: 'days120',
        ),
        repository.findVariety(
          lineCode: 'CR',
          region: 1,
          growthStage: 'days120',
          varietyName: 'PSB Cn-01 (USMARC 104)',
        ),
      ]);
      await repository.getVarieties(
        lineCode: 'CR',
        region: 13,
        growthStage: 'days120',
      );

      expect(loadCount, 1);
    });

    test('allows a retry after a failed load', () async {
      var loadCount = 0;
      final repository = CropVarietyRepository.fromJsonLoader(() async {
        loadCount++;
        if (loadCount == 1) {
          throw StateError('temporary read failure');
        }
        return jsonEncode(<Map<String, Object?>>[
          _record(
            varietyId: 406,
            lineCode: 'CR',
            varietyName: 'PSB Cn-01 (USMARC 104)',
            growthStage: 'days120',
            region: 1,
          ),
        ]);
      });

      await expectLater(
        repository.getVarieties(
          lineCode: 'CR',
          region: 1,
          growthStage: 'days120',
        ),
        throwsA(isA<CropVarietyDataException>()),
      );

      final matches = await repository.getVarieties(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
      );

      expect(matches.single.varietyId, 406);
      expect(loadCount, 2);
    });
  });

  group('bundled production data', () {
    test('resolves the approved generic regional mappings', () async {
      final repository = CropVarietyRepository();

      // CORN 150 DAYS (ID 421) is a Region 10 record in the verified CSV;
      // the previous data mislabeled Region 10 as Region 1.
      final corn150 = await repository.findGenericVariety(
        lineCode: 'CR',
        region: 10,
        varietyName: 'CORN150DAYS',
      );
      final rice100 = await repository.findGenericVariety(
        lineCode: 'RC',
        region: 3,
        varietyName: 'RICE 100 DAYS',
      );
      final rice135Region1 = await repository.findGenericVariety(
        lineCode: 'RC',
        region: 1,
        varietyName: 'RICE135DAYS',
      );
      // The CSV lists Region 5 RICE135DAYS twice (IDs 572 and 575). The
      // duplicate ID 575 row is removed from the bundled data so that
      // Region 5 resolves to ID 572, as in the previous data.
      final rice135Region5 = await repository.findGenericVariety(
        lineCode: 'RC',
        region: 5,
        varietyName: 'RICE135DAYS',
      );

      expect((corn150?.varietyId, corn150?.growthStage), (421, 'days130'));
      expect((rice100?.varietyId, rice100?.growthStage), (414, 'days100'));
      expect(rice135Region1?.varietyId, 487);
      expect(rice135Region5?.varietyId, 572);
    });

    test('does not borrow generic choices from another region', () async {
      final repository = CropVarietyRepository();

      expect(
        await repository.findGenericVariety(
          lineCode: 'CR',
          region: 3,
          varietyName: 'CORN 150 DAYS',
        ),
        isNull,
      );
      expect(
        await repository.getGenericVarieties(lineCode: 'CR', region: 8),
        isEmpty,
      );
      // CORN 150 DAYS belongs to Region 10 only; Region 1 must not show it.
      expect(
        await repository.findGenericVariety(
          lineCode: 'CR',
          region: 1,
          varietyName: 'CORN 150 DAYS',
        ),
        isNull,
      );
    });

    test('generic choices exclude non-generic and days114 source records',
        () async {
      final repository = CropVarietyRepository();
      final choices = await repository.getGenericVarieties(
        lineCode: 'RC',
        region: 5,
      );

      expect(choices, isNotEmpty);
      expect(
        choices.any((item) => item.varietyName.toUpperCase().contains('NSIC')),
        isFalse,
      );
      expect(choices.any((item) => item.growthStage == 'days114'), isFalse);
    });

    test('discovers growth stages for Region 10', () async {
      final repository = CropVarietyRepository();

      final stages = await repository.getGrowthStages(
        lineCode: 'RC',
        region: 10,
      );

      expect(stages, isNotEmpty);
    });

    test('resolves ID 406 for Regions 1 and 13', () async {
      final repository = CropVarietyRepository();

      final region1 = await repository.findVariety(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
        varietyName: 'PSB Cn-01 (USMARC 104)',
      );
      final region13 = await repository.findVariety(
        lineCode: 'CR',
        region: 13,
        growthStage: 'days120',
        varietyName: 'PSB Cn-01 (USMARC 104)',
      );

      expect(region1?.varietyId, 406);
      expect(region13?.varietyId, 406);
    });

    test('deduplicates the repeated Region 1 ID 406 choice', () async {
      final repository = CropVarietyRepository();

      final matches = await repository.getVarieties(
        lineCode: 'CR',
        region: 1,
        growthStage: 'days120',
      );

      expect(
        matches.where(
          (variety) =>
              variety.varietyId == 406 &&
              variety.varietyName.trim() == 'PSB Cn-01 (USMARC 104)',
        ),
        hasLength(1),
      );
      expect(matches.any((variety) => variety.varietyId == 420), isTrue);
    });

    test('returns Region 10 records from the verified source', () async {
      final repository = CropVarietyRepository();

      final matches = await repository.getVarieties(
        lineCode: 'CR',
        region: 10,
        growthStage: 'days120',
      );

      expect(matches, isNotEmpty);
      expect(matches.every((variety) => variety.region == 10), isTrue);
    });
  });
}

CropVarietyRepository _repository(List<Map<String, Object?>> records) {
  return CropVarietyRepository.fromJsonLoader(
    () async => jsonEncode(records),
  );
}

Map<String, Object?> _record({
  required int varietyId,
  required String lineCode,
  required String varietyName,
  required String? growthStage,
  required int region,
}) {
  return <String, Object?>{
    'varietyID': varietyId,
    'lineCode': lineCode,
    'varietyName': varietyName,
    'growthStage': growthStage,
    'Region': region,
  };
}
