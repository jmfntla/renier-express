import { BadRequestException, Logger } from '@nestjs/common';
import { PgService } from './pg.service';

type FakePool = { query: jest.Mock };

function serviceWithPool(pool: FakePool): PgService {
  const service = new PgService();
  // The real getter builds a `pg.Pool` from DATABASE_URL; drop a stub in its
  // place so the query path can be exercised without a database.
  (service as unknown as { _pool: FakePool })._pool = pool;
  return service;
}

function pgError(code: string, message: string): Error {
  return Object.assign(new Error(message), { code });
}

describe('PgService.query', () => {
  it('returns the driver result untouched on success', async () => {
    const result = { rows: [{ id: 1 }] };
    const service = serviceWithPool({
      query: jest.fn().mockResolvedValue(result),
    });

    await expect(service.query('select 1')).resolves.toBe(result);
  });

  // A path id that never reached a uuid column would be a 22P02 here, and as
  // an unrecognized exception the global filter reported it as a 500. It is a
  // client error: the text came from the caller.
  it('turns an invalid-text-representation error into a 400', async () => {
    const service = serviceWithPool({
      query: jest
        .fn()
        .mockRejectedValue(
          pgError('22P02', 'invalid input syntax for type uuid: "12345"'),
        ),
    });

    await expect(
      service.query('select * from orders where id = $1', ['12345']),
    ).rejects.toBeInstanceOf(BadRequestException);
  });

  it('keeps the driver detail in the logs', async () => {
    const warn = jest.spyOn(Logger.prototype, 'warn').mockImplementation();
    const service = serviceWithPool({
      query: jest
        .fn()
        .mockRejectedValue(
          pgError('22P02', 'invalid input syntax for type uuid: "12345"'),
        ),
    });

    await expect(service.query('select 1', ['12345'])).rejects.toThrow();
    expect(warn).toHaveBeenCalledWith(
      expect.stringContaining('invalid input syntax for type uuid: "12345"'),
    );
    warn.mockRestore();
  });

  it('leaves every other database error alone', async () => {
    const failure = pgError('23505', 'duplicate key value violates ...');
    const service = serviceWithPool({
      query: jest.fn().mockRejectedValue(failure),
    });

    await expect(service.query('insert ...')).rejects.toBe(failure);
  });
});
