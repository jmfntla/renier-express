import { ArgumentMetadata, BadRequestException } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { parseEntityId } from './parse-entity-id.pipe';

const metadata: ArgumentMetadata = { type: 'param', data: 'id' };

describe('parseEntityId', () => {
  const pipe = parseEntityId('That booking link is not valid.');

  it('passes an id the app actually issues straight through', async () => {
    const id = randomUUID();
    await expect(pipe.transform(id, metadata)).resolves.toBe(id);
  });

  // These are the four shapes the device sweep hit, and every one of them was
  // a 500 before the id was validated at the route. `intraday` is the notable
  // one: POST /bookings/intraday exists, so a GET falls through to :id.
  it.each(['not-a-uuid', '12345', 'intraday', ' '])(
    'rejects %p as a client error',
    async (value) => {
      await expect(pipe.transform(value, metadata)).rejects.toBeInstanceOf(
        BadRequestException,
      );
    },
  );

  it('fails with the caller-supplied message, not the default one', async () => {
    await expect(pipe.transform('12345', metadata)).rejects.toThrow(
      'That booking link is not valid.',
    );
  });
});
