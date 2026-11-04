import 'package:renier_express/models/app_models.dart';

/// Laguna rests on rider-1 alone; Cavite has rider-1 and rider-2; Pampanga has
/// nobody. That is one of each case the coverage check has to tell apart.
CoverageReport coverageFixture() {
  const first = CoverageAreaRider(
    id: 'rider-1',
    fullName: 'Ramon Rider',
    isActive: true,
    isAvailable: true,
  );
  const second = CoverageAreaRider(
    id: 'rider-2',
    fullName: 'Second Rider',
    isActive: true,
    isAvailable: false,
  );
  return const CoverageReport(
    isFullyCovered: false,
    uncoveredAreas: ['Pampanga'],
    noRiderOnlineAreas: [],
    areas: [
      AreaCoverage(
        name: 'Pampanga',
        status: 'uncovered',
        activeRiderCount: 0,
        onlineRiderCount: 0,
        riders: [],
      ),
      AreaCoverage(
        name: 'Laguna',
        status: 'covered',
        activeRiderCount: 1,
        onlineRiderCount: 1,
        riders: [first],
      ),
      AreaCoverage(
        name: 'Cavite',
        status: 'covered',
        activeRiderCount: 2,
        onlineRiderCount: 1,
        riders: [first, second],
      ),
    ],
    ridersNeedingReview: [],
  );
}
