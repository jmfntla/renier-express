import { BadRequestException, ParseUUIDPipe } from '@nestjs/common';

/**
 * A `ParseUUIDPipe` for an entity id in a path, with a message a user can act
 * on.
 *
 * Every id this API hands out is a `crypto.randomUUID()` value in both
 * persistence modes, so a path id of any other shape can only have come from a
 * stale link, a hand-edited URL or a route that fell through to `:id`.
 * Rejecting it here keeps the raw text away from the uuid columns, where
 * Postgres raises 22P02 and the request surfaces as a 500 rather than as the
 * client error it is.
 *
 * The default message ("Validation failed (uuid is expected)") is shown to the
 * member as-is, so each route passes wording that fits the screen it serves.
 */
export function parseEntityId(message: string): ParseUUIDPipe {
  return new ParseUUIDPipe({
    exceptionFactory: () => new BadRequestException(message),
  });
}

/** Placeholder for the `@ApiParam` examples: any id in this API looks like this. */
export const EXAMPLE_ENTITY_ID = 'a1b2c3d4-e5f6-7890-abcd-ef1234567890';
