/**
 * Why a transport cannot deliver. Reported verbatim by
 * `GET /admin/notifications/status`, so each value names the fix.
 */
export type PushDisabledReason =
  | 'placeholder_private_key'
  | 'missing_credentials'
  | 'malformed_private_key'
  | 'initialization_failed';

export interface PushMessage {
  /** The device registration token this message is addressed to. */
  token: string;
  platform: 'android' | 'ios' | 'web';
  title: string;
  body: string;
  /**
   * FCM only carries strings in `data`, and the mobile app reads `orderId` /
   * `batchId` / `profileId` out of it to route a tapped notification.
   */
  data?: Record<string, string>;
}

/**
 * How a push actually leaves the process.
 *
 * The same shape as MailTransport: the vendor is a `PUSH_TRANSPORT` config
 * value rather than a code change, and local development and the test suite
 * can run against an implementation that never opens a socket.
 */
export abstract class PushTransport {
  /** Which implementation this is, for the status endpoint. */
  abstract readonly name: 'fcm' | 'log';

  /**
   * `null` when this transport can deliver. A non-null value means every
   * `send` would be a no-op, and callers are expected to check it rather than
   * calling `send` and discarding the result.
   */
  abstract readonly disabledReason: PushDisabledReason | null;

  /**
   * The specific thing that is wrong, when there is one: which variables are
   * unset, what the key failed to parse as. The reason says which category of
   * problem this is; this says what to go and change. Never contains the
   * credential itself.
   */
  abstract readonly disabledDetail: string | null;

  abstract send(message: PushMessage): Promise<void>;
}
