import { BadRequestException, Injectable } from '@nestjs/common';
import { randomInt } from 'crypto';
import * as bcrypt from 'bcryptjs';
import { AuthCodeRepository } from '../../repositories/auth-code.repository';
import { AuthCode, AuthCodePurpose, Profile } from '../../store/types';
import { MailService } from '../mail/mail.service';

/**
 * Issues and checks the one-time codes behind password reset, email
 * verification and change-email.
 *
 * Codes rather than links: this is a mobile-only product with no deep-link
 * handling and no web front end, so a link would need App Links, a universal
 * link, a hosted assetlinks.json and a fallback web page before it could work
 * at all. Six digits typed into the app need none of that and work from any
 * mail client on any device.
 */
@Injectable()
export class AuthCodeService {
  /** Long enough to switch apps and read a mail, short enough to matter. */
  static readonly ttlMinutes = 10;

  /**
   * A 6-digit code has a million values, so 5 guesses is nowhere near enough
   * to brute force one. The limit exists so an attacker cannot grind a code
   * down over its whole lifetime with an automated client.
   */
  static readonly maxAttempts = 5;

  /** Stops a user (or a script) from using resend as a mail cannon. */
  static readonly resendCooldownSeconds = 60;

  constructor(
    private readonly codes: AuthCodeRepository,
    private readonly mail: MailService,
  ) {}

  /**
   * Mints a code and mails it, in one call, so the plaintext never travels
   * further than it has to. Answers whether the mail went out: callers decide
   * what to do when it did not, and they do not all decide the same thing.
   *
   * `targetEmail` defaults to the address on the profile and differs only for
   * `email_change`, which proves an address the account does not hold yet.
   */
  async issueAndSend(
    profile: Profile,
    purpose: AuthCodePurpose,
    targetEmail: string = profile.email,
  ): Promise<boolean> {
    const code = await this.issue(profile.id, purpose, targetEmail);
    const ttl = AuthCodeService.ttlMinutes;

    switch (purpose) {
      case 'password_reset':
        return this.mail.sendPasswordResetCode(
          targetEmail,
          profile.fullName,
          code,
          ttl,
        );
      case 'email_verify':
        return this.mail.sendEmailVerificationCode(
          targetEmail,
          profile.fullName,
          code,
          ttl,
        );
      case 'email_change':
        return this.mail.sendEmailChangeCode(
          targetEmail,
          profile.fullName,
          code,
          ttl,
        );
    }
  }

  /**
   * Retires any outstanding code and mints a replacement, returning the
   * plaintext digits. That plaintext is handed to the mail service and then
   * dropped: only its bcrypt hash is stored, so a database dump does not
   * contain live codes.
   */
  async issue(
    profileId: string,
    purpose: AuthCodePurpose,
    targetEmail: string,
  ): Promise<string> {
    // At most one live code per purpose, so entering the digits from an
    // earlier mail after tapping resend fails cleanly instead of ambiguously.
    await this.codes.invalidateAll(profileId, purpose);

    const code = AuthCodeService.generateCode();
    await this.codes.create({
      profileId,
      purpose,
      codeHash: await bcrypt.hash(code, 10),
      targetEmail,
      expiresAt: new Date(
        Date.now() + AuthCodeService.ttlMinutes * 60 * 1000,
      ).toISOString(),
    });
    return code;
  }

  /**
   * Throws when the last code for this purpose is younger than the cooldown.
   * Callers that must not leak whether an account exists check
   * {@link secondsUntilResend} instead and stay quiet about the result.
   */
  async assertCanResend(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<void> {
    const wait = await this.secondsUntilResend(profileId, purpose);
    if (wait > 0) {
      throw new BadRequestException(
        `Wait ${wait} more second${wait === 1 ? '' : 's'} before asking for another code.`,
      );
    }
  }

  /** Seconds left on the resend cooldown; 0 when a new code may be sent. */
  async secondsUntilResend(
    profileId: string,
    purpose: AuthCodePurpose,
  ): Promise<number> {
    const latest = await this.codes.findLatest(profileId, purpose);
    if (!latest) {
      return 0;
    }
    const elapsedMs = Date.now() - new Date(latest.createdAt).getTime();
    const remainingMs =
      AuthCodeService.resendCooldownSeconds * 1000 - elapsedMs;
    return remainingMs > 0 ? Math.ceil(remainingMs / 1000) : 0;
  }

  /**
   * Checks a submitted code and consumes it on success. Single-use: a code
   * read over someone's shoulder is worthless once it has been spent.
   *
   * Wrong and expired codes give the same message on purpose — telling an
   * attacker that the digits were right but late is a hint they can act on.
   */
  async verify(
    profileId: string,
    purpose: AuthCodePurpose,
    submitted: string,
  ): Promise<AuthCode> {
    const normalized = submitted.replace(/\s/g, '');
    const live = await this.codes.findLive(profileId, purpose);
    if (!live) {
      throw new BadRequestException(AuthCodeService.invalidMessage);
    }

    if (!(await bcrypt.compare(normalized, live.codeHash))) {
      const attempts = await this.codes.recordAttempt(live.id);
      if (attempts >= AuthCodeService.maxAttempts) {
        await this.codes.invalidateAll(profileId, purpose);
        throw new BadRequestException(
          'Too many incorrect codes. Request a new one.',
        );
      }
      throw new BadRequestException(AuthCodeService.invalidMessage);
    }

    await this.codes.consume(live.id);
    return live;
  }

  /** Drops any outstanding code, e.g. once a reset has landed. */
  invalidate(profileId: string, purpose: AuthCodePurpose): Promise<void> {
    return this.codes.invalidateAll(profileId, purpose);
  }

  private static readonly invalidMessage =
    'That code is incorrect or has expired. Request a new one.';

  /**
   * `randomInt` rather than `Math.random`: this is a credential, and the
   * padded range keeps every value equally likely (including 000123).
   */
  private static generateCode(): string {
    return randomInt(0, 1_000_000).toString().padStart(6, '0');
  }
}
