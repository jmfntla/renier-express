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

  // The guard used to be `count() > 0`, so a single live row — one real
  // delivery, on any environment that keeps its rows — locked the dataset out
  // forever and left both models training on live traffic alone.
  it('seeds the dataset even when live rows are already on record', async () => {
    await repo.create({
      orderId: 'c0ffee00-0000-4000-8000-000000000001',
      bookingDate: '2026-01-01',
      bookingCountForDate: 1,
      actualDeliveryDurationMinutes: 42,
    });

    const total = await seeder.seed();

    expect(total).toBeGreaterThan(5000);
    expect(await repo.count()).toBe(total);
    // The live row survives seeding.
    const live = (await repo.list()).filter(
      (row) => !row.orderId.startsWith('seed-'),
    );
    expect(live).toHaveLength(1);
    expect(live[0].orderId).toBe('c0ffee00-0000-4000-8000-000000000001');
  });

  it('skips the dataset once the marker records the same version', async () => {
    const first = await seeder.seed();
    const countAfterFirst = await repo.count();

    const second = await seeder.seed();

    expect(second).toBe(first);
    expect(await repo.count()).toBe(countAfterFirst);
  });

  // The marker is written through to system_config asynchronously, so a boot
  // can insert the rows and still lose the marker. Re-seeding then has to
  // converge on one copy rather than stack a second.
  it('replaces the previous copy when the marker was lost', async () => {
    const first = await seeder.seed();
    store.setSystemConfig('ai_dataset_seeded', undefined);

    const second = await seeder.seed();

    expect(second).toBe(first);
    expect(await repo.count()).toBe(first);
  });
});
