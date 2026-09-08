import { AppStore } from '../../store/app.store';
import { InMemoryAiTrainingDataRepository } from '../../repositories/ai-training-data.repository.memory';
import { AiTrainingSeederService } from './ai-training-seeder.service';

/**
 * Exercises the real `backend/data/deliveries_geo.json`: the dataset is what
 * every deployment trains on before it has history of its own, so a change to
 * its shape should fail here rather than in a boot log.
 */
describe('AiTrainingSeederService', () => {
  let store: AppStore;
  let repo: InMemoryAiTrainingDataRepository;
  let seeder: AiTrainingSeederService;

  beforeEach(() => {
    store = new AppStore();
    repo = new InMemoryAiTrainingDataRepository(store);
    seeder = new AiTrainingSeederService(repo, store);
  });

  it('seeds the bundled dataset into an empty training store', async () => {
    const imported = await seeder.seed();

    expect(imported).toBeGreaterThan(5000);
    expect(await repo.count()).toBe(imported);
    expect(store.getSystemConfig('ai_dataset_seeded', '')).toMatch(/^geo-v/);
  });

  it('gives every day of the window a row, including the closure days', async () => {
    await seeder.seed();
    const rows = await repo.list();

    const days = await repo.countDistinctBookingDates();
    expect(days).toBe(365);

    // 66 of the 365 days had no deliveries — 52 of them Sundays. Leaving them
    // out taught Prophet nothing about closures and it forecast Sunday as a
    // normal (in fact the busiest) day.
    const closures = rows.filter((row) => row.bookingCountForDate === 0);
    expect(closures).toHaveLength(66);
    expect(
      closures.every((row) => row.actualDeliveryDurationMinutes === undefined),
    ).toBe(true);
  });

  it('builds ETA features for every delivery row', async () => {
    await seeder.seed();
    const deliveries = (await repo.list()).filter(
      (row) => row.actualDeliveryDurationMinutes !== undefined,
    );

    expect(deliveries).toHaveLength(6806);
    for (const row of deliveries) {
      expect(row.distanceKm).toBeGreaterThan(0);
      expect(row.dayOfWeek).toBeGreaterThanOrEqual(0);
      expect(row.dayOfWeek).toBeLessThanOrEqual(6);
      expect(row.hourOfDay).toBeGreaterThanOrEqual(0);
      expect(row.areaCluster).toBeGreaterThanOrEqual(0);
      expect(row.batchSize).toBeGreaterThan(0);
    }
  });

  it('does not re-seed a store that already has rows', async () => {
    await repo.create({
      orderId: 'existing',
      bookingDate: '2026-01-01',
      bookingCountForDate: 1,
    });

    const imported = await seeder.seed();

    expect(imported).toBe(1);
    expect(await repo.count()).toBe(1);
  });
});
