import { ConfigService } from '@nestjs/config';
import { PushTransport } from './push-transport';
import { FcmPushTransport } from './transports/fcm.transport';
import { LogPushTransport } from './transports/log.transport';

export type PushTransportName = 'fcm' | 'log';

const SUPPORTED: readonly PushTransportName[] = ['fcm', 'log'];

/**
 * Resolves PUSH_TRANSPORT the way resolveMailTransport handles
 * MAIL_TRANSPORT: an unknown value is a boot failure, not a silent fallback.
 *
 * Unset means `fcm`, which is where this differs from mail. Mail defaults to
 * `log` so an unconfigured deployment fails visibly; push already has that
 * covered by `GET /admin/notifications/status`, which reports
 * `configured: false` with the reason. Defaulting to `log` here would instead
 * mean that the moment Railway is given a real service-account key, an
 * environment variable nobody set would still be quietly swallowing every
 * send. `fcm` keeps the deployed default honest, and `.env.example` carries
 * `PUSH_TRANSPORT=log` so a fresh local checkout gets the offline transport.
 */
export function resolvePushTransportName(
  config: ConfigService,
): PushTransportName {
  const raw = (config.get<string>('PUSH_TRANSPORT') ?? 'fcm').trim();
  if (!SUPPORTED.includes(raw as PushTransportName)) {
    throw new Error(
      `PUSH_TRANSPORT must be one of ${SUPPORTED.join(' | ')} (got "${raw}")`,
    );
  }
  return raw as PushTransportName;
}

export function createPushTransport(config: ConfigService): PushTransport {
  return resolvePushTransportName(config) === 'log'
    ? new LogPushTransport()
    : new FcmPushTransport(config);
}
