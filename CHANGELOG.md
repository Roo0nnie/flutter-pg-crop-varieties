# Changelog

## 0.4.0

- Replaced `lib/data/varieties_clean.json` with the verified PCIC/PABS CSV export (7,455 active records).
- Removed the duplicate Region 5 RICE135DAYS row (ID 575) so Region 5 resolves to ID 572.
- Added the missing Region 10 records for HV, RC, and CR, and removed the Region 1 duplicates caused by Region 10 rows being labeled as Region 1.
- Converted `"NULL"` growth stages to `null`, trimmed trailing spaces from `"RC "` line codes, and dropped the inactive RC row `id=3811`.
- Added `getHighValueCropVarieties` to list every HV variety in a region regardless of growth stage, including `null`, blank, and `"0"` stages.
- Added `findVarietyByRegionAndId` to resolve a variety by exact region and variety ID (HV by default), for mapping an HV `ProductID`.
- Kept the existing generic and stage-first RCCR APIs unchanged.

## 0.3.0

- Added `getGenericVarieties` and `findGenericVariety` for generic rice and corn names within an exact region.
- Omitted ambiguous generic name groups instead of choosing an arbitrary source ID or growth stage.
- Corrected conflicting `RICE135DAYS` source rows while retaining the approved regional mappings.
- Kept the stage-first `getGrowthStages`, `getVarieties`, and `findVariety` methods unchanged for actual varieties and HV-capable consumers.

## 0.2.0

- Added `getGrowthStages` for discovering valid stages by line code and exact region.
- Kept Region 10 empty when the source contains no Region 10 records.
- Added pub.dev repository metadata and documented the cascading lookup flow.

## 0.1.0

- Added offline crop-variety filtering by line code, region, and growth stage.
- Added exact selected-variety resolution with the source variety ID.
- Added duplicate-ID support, exact-choice deduplication, strict JSON validation, and successful-load caching.
- Added regression coverage for variety ID 406 in Regions 1 and 13 and the current empty Region 10 result.
