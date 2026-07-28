import {
  CanActivate,
  ExecutionContext,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { timingSafeEqual } from 'crypto';

const SECRET_HEADER = 'x-test-reset-secret';

/**
 * Guards the destructive `POST /admin/test/reset` endpoint.
 *
 * This route is intended only for automated test environments. It is protected
 * by two independent controls, both of which must pass:
 *   1. `ENABLE_TEST_RESET=true` — feature flag; when unset the route behaves as
 *      if it does not exist (404), so it is inert in production by default.
 *   2. `TEST_RESET_SECRET` — a shared secret the caller must present in the
 *      `x-test-reset-secret` header (constant-time compared).
 *
 * Every failure returns 404 (not 401/403) so the endpoint's existence is not
 * revealed to unauthenticated probers. A user JWT is deliberately NOT used here
 * because the caller is a CI script, not a logged-in admin.
 */
@Injectable()
export class TestResetGuard implements CanActivate {
  constructor(private readonly configService: ConfigService) {}

  canActivate(context: ExecutionContext): boolean {
    const enabled = (
      this.configService.get<string>('ENABLE_TEST_RESET') ?? ''
    )
      .trim()
      .toLowerCase();
    if (enabled !== 'true') {
      throw new NotFoundException();
    }

    const secret = this.configService.get<string>('TEST_RESET_SECRET')?.trim();
    // Fail safe: enabled without a configured secret is a misconfiguration, so
    // refuse rather than fall back to an unauthenticated destructive endpoint.
    if (!secret) {
      throw new NotFoundException();
    }

    const request = context.switchToHttp().getRequest<{
      headers: Record<string, string | string[] | undefined>;
    }>();
    const rawHeader = request.headers[SECRET_HEADER];
    const provided = Array.isArray(rawHeader) ? rawHeader[0] : rawHeader;

    if (!provided || !this.secretsMatch(provided, secret)) {
      throw new NotFoundException();
    }

    return true;
  }

  private secretsMatch(provided: string, expected: string): boolean {
    const providedBuffer = Buffer.from(provided);
    const expectedBuffer = Buffer.from(expected);
    // timingSafeEqual requires equal-length buffers; a length mismatch is
    // already a non-match, so short-circuit without leaking timing.
    if (providedBuffer.length !== expectedBuffer.length) {
      return false;
    }
    return timingSafeEqual(providedBuffer, expectedBuffer);
  }
}
