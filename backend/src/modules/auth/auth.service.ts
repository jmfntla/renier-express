import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  InternalServerErrorException,
  Logger,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomInt, randomUUID } from 'crypto';
import * as bcrypt from 'bcryptjs';
import { signAuthToken } from '../../common/auth/jwt';
import { AppStore } from '../../store/app.store';
import { InviteLink, Profile } from '../../store/types';
import {
  ProfileRepository,
  assertAccountNotDeleted,
} from '../../repositories/profile.repository';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { NotificationService } from '../notification/notification.service';
import { AuthCodeService } from './auth-code.service';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';
import { CURRENT_TERMS_VERSION, termsState } from '../../common/legal/terms';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';

export interface LoginResult {
  accessToken: string;
  refreshToken: string | null;
  expiresAt: number | null;
  tokenType: 'Bearer';
  profile: Profile & ReturnType<typeof termsState>;
}

export interface RegisterResult extends LoginResult {
  nextStep: 'pending_approval' | 'login';
}

export interface InviteValidationResult {
  code: string;
  valid: boolean;
  expiresAt?: string;
  usedAt?: string;
  reason?: 'invalid' | 'used' | 'expired' | 'valid';
  message: string;
}

export interface InviteCodeResult extends InviteLink {
  code: string;
  expiresInMinutes: number;
}

export type InviteCodeStatus = 'active' | 'used' | 'expired';

/**
 * One row of the admin invite-code list. `status` is derived at read time
 * rather than stored, so a code that simply ran out its 20 minutes flips to
 * `expired` without anything having to write to it.
 */
export interface InviteCodeSummary {
  id: string;
  code: string;
  status: InviteCodeStatus;
  createdAt: string;
  expiresAt: string;
  usedAt?: string;
  createdBy: string;
  createdByName?: string;
  usedBy?: string;
  usedByName?: string;
}

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly mode: PersistenceMode;
  private static readonly inviteCodeLength = 10;
  /**
   * Identical for known and unknown emails so the endpoint cannot be used to
   * enumerate accounts. It also has to stay true when the mail could not be
   * sent, which is why it describes what was attempted rather than promising
   * an inbox arrival.
   */
  private static readonly passwordResetAcknowledgement =
    'If an account exists for that email, we have sent it a 6-digit reset ' +
    'code. It expires in 10 minutes.';

  private static readonly inviteCodeTtlMinutes = 20;
  private static readonly inviteAlphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  constructor(
    private readonly store: AppStore,
    private readonly profiles: ProfileRepository,
    private readonly invites: InviteLinkRepository,
    private readonly configService: ConfigService,
    private readonly notificationService: NotificationService,
    private readonly authCodes: AuthCodeService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  private assertTermsVersion(dto: RegisterDto): void {
    if (
      dto.acceptedTermsVersion !== undefined &&
      dto.acceptedTermsVersion !== CURRENT_TERMS_VERSION
    ) {
      throw new BadRequestException(
        'Please accept the current terms to register.',
      );
    }
  }

  async register(dto: RegisterDto): Promise<RegisterResult> {
    this.assertTermsVersion(dto);
    const inviteCode = dto.inviteCode?.trim();
    const hasDcphIdPhoto = Boolean(
      dto.dcphIdPhotoPath?.trim() || dto.dcphIdPhotoUrl?.trim(),
    );
    if (!hasDcphIdPhoto && !inviteCode) {
      throw new BadRequestException(
        'Upload your DCPH ID photo or enter a valid invite code to continue',
      );
    }
    if (inviteCode) {
      return this.registerWithInvite(inviteCode, dto);
    }
    return this.registerPending(dto);
  }

  private async registerPending(dto: RegisterDto): Promise<RegisterResult> {
    const { profile, session } = await this.createProfileAndSession(dto, {
      registrationStatus: 'pending',
    });
    await this.notifyAdminOfPendingRegistration(profile);
    return {
      ...session,
      profile: { ...profile, ...termsState(profile) },
      nextStep: 'pending_approval',
    };
  }

  private async createProfileAndSession(
    dto: RegisterDto,
    options: {
      registrationStatus: 'pending' | 'approved';
      inviteLinkId?: string;
    },
  ): Promise<{ profile: Profile; session: LoginResult }> {
    const existing = await this.profiles.getByEmail(dto.email);
    if (existing) {
      throw new BadRequestException('Email is already registered');
    }

    const authId = randomUUID();
    const passwordHash =
      this.mode === 'postgres'
        ? await bcrypt.hash(dto.password, 10)
        : undefined;

    const profile = await this.profiles.create({
        authId,
        role: 'member',
        fullName: dto.fullName,
        contactNumber: dto.contactNumber,
        email: dto.email,
        password: this.mode === 'memory' ? dto.password : undefined,
        passwordHash,
        registrationStatus: options.registrationStatus,
        dcphIdPhotoPath: dto.dcphIdPhotoPath ?? dto.dcphIdPhotoUrl,
        inviteLinkId: options.inviteLinkId,
      isActive: true,
      termsVersionAccepted: dto.acceptedTermsVersion,
      termsAcceptedAt: dto.acceptedTermsVersion ? new Date().toISOString() : null,
    });

    await this.sendEmailVerification(profile);

    const session = await this.createRegistrationSession(profile, dto);
    return { profile, session };
  }

  /**
   * Mails the confirmation code for a freshly created account.
   *
   * Never allowed to fail registration: an unconfirmed email costs the member
   * a banner and a resend, while a rejected registration costs them the
   * account. The app prompts from `emailVerifiedAt` being unset.
   */
  private async sendEmailVerification(profile: Profile): Promise<void> {
    try {
      await this.authCodes.issueAndSend(profile, 'email_verify');
    } catch (error) {
      this.logger.warn(
        `Registered ${profile.email}, but could not send its confirmation code: ${
          error instanceof Error ? error.message : String(error)
        }`,
      );
    }
  }

  async registerWithInvite(
    token: string,
    dto: RegisterDto,
  ): Promise<RegisterResult> {
    this.assertTermsVersion(dto);
    const invite = await this.requireUsableInvite(token);
    const { profile, session } = await this.createProfileAndSession(
      {
        ...dto,
        inviteCode: undefined,
      },
      {
        registrationStatus: 'approved',
        inviteLinkId: invite.id,
      },
    );
    await this.invites.markUsed(invite.id, profile.id);

    return {
      ...session,
      profile: { ...profile, ...termsState(profile) },
      nextStep: 'login',
    };
  }

  async login(dto: LoginDto): Promise<LoginResult> {
    if (this.mode === 'postgres') {
      return this.loginPostgres(dto);
    }
    return this.loginMemory(dto);
  }

  private async loginPostgres(dto: LoginDto): Promise<LoginResult> {
    const found = await this.profiles.getByEmailWithHash(dto.email);
    if (
      !found ||
      !found.passwordHash ||
      !(await bcrypt.compare(dto.password, found.passwordHash))
    ) {
      throw new UnauthorizedException('Invalid credentials');
    }
    if (!found.profile.isActive) {
      throw new ForbiddenException('Your account is suspended.');
    }
    const { token, expiresAt } = signAuthToken(
      found.profile.id,
      found.profile.tokenVersion ?? 0,
    );
    return {
      accessToken: token,
      refreshToken: null,
      expiresAt,
      tokenType: 'Bearer',
      profile: { ...found.profile, ...termsState(found.profile) },
    };
  }

  async createInvite(createdBy: string): Promise<InviteCodeResult> {
    const token = await this.generateUniqueInviteCode();
    const expiresAt = new Date(
      Date.now() + AuthService.inviteCodeTtlMinutes * 60 * 1000,
    ).toISOString();
    const invite = await this.invites.create({ createdBy, token, expiresAt });
    return this.enrichInvite(invite);
  }

  /**
   * Every invite code ever generated, newest first, tagged with the state an
   * admin cares about: still usable, already redeemed, or timed out. Used codes
   * carry the name of the account that redeemed them.
   */
  async listInvites(): Promise<InviteCodeSummary[]> {
    const invites = await this.invites.list();
    const names = await this.resolveProfileNames(
      invites.flatMap((invite) => [invite.createdBy, invite.usedBy]),
    );
    const now = Date.now();

    return invites.map((invite) => ({
      id: invite.id,
      code: invite.token,
      status: AuthService.inviteStatus(invite, now),
      createdAt: invite.createdAt,
      expiresAt: invite.expiresAt,
      usedAt: invite.usedAt,
      createdBy: invite.createdBy,
      createdByName: names.get(invite.createdBy),
      usedBy: invite.usedBy,
      usedByName: invite.usedBy ? names.get(invite.usedBy) : undefined,
    }));
  }

  async validateInvite(token: string): Promise<InviteValidationResult> {
    const normalized = token.trim();
    if (!normalized) {
      return {
        code: normalized,
        valid: false,
        reason: 'invalid',
        message: 'Invite code is invalid',
      };
    }

    const invite = await this.invites.findByToken(normalized);
    if (!invite) {
      return {
        code: normalized,
        valid: false,
        reason: 'invalid',
        message: 'Invite code is invalid',
      };
    }

    if (invite.usedAt) {
      return {
        code: normalized,
        valid: false,
        expiresAt: invite.expiresAt,
        usedAt: invite.usedAt,
        reason: 'used',
        message: 'Invite code has already been used',
      };
    }

    if (new Date(invite.expiresAt) < new Date()) {
      return {
        code: normalized,
        valid: false,
        expiresAt: invite.expiresAt,
        reason: 'expired',
        message: 'Invite code has expired',
      };
    }

    return {
      code: normalized,
      valid: true,
      expiresAt: invite.expiresAt,
      reason: 'valid',
      message: 'Invite code is valid',
    };
  }

  private loginMemory(dto: LoginDto): Promise<LoginResult> {
    const profile = this.store.getProfileByEmail(dto.email);
    if (!profile || profile.password !== dto.password) {
      throw new UnauthorizedException('Invalid credentials');
    }
    if (!profile.isActive) {
      throw new ForbiddenException('Your account is suspended.');
    }
    const session = this.store.createSession(profile.id);
    return Promise.resolve({
      accessToken: session.token,
      refreshToken: null,
      expiresAt: null,
      tokenType: 'Bearer',
      profile: { ...profile, ...termsState(profile) },
    });
  }

  private async createRegistrationSession(
    profile: Profile,
    dto: Pick<RegisterDto, 'email' | 'password'>,
  ): Promise<LoginResult> {
    if (this.mode === 'postgres') {
      const { token, expiresAt } = signAuthToken(
        profile.id,
        profile.tokenVersion ?? 0,
      );
      return {
        accessToken: token,
        refreshToken: null,
        expiresAt,
        tokenType: 'Bearer',
        profile: { ...profile, ...termsState(profile) },
      };
    }

    const session = this.store.createSession(profile.id);
    return {
      accessToken: session.token,
      refreshToken: null,
      expiresAt: null,
      tokenType: 'Bearer',
      profile: { ...profile, ...termsState(profile) },
    };
  }

  /**
   * Invalidates every token already issued for this profile. The client also
   * drops its local copy, but this is what stops a token that has already been
   * copied off the device.
   */
  async logoutEverywhere(user: Profile): Promise<{ message: string }> {
    await this.profiles.bumpTokenVersion(user.id);
    return { message: 'Signed out on all devices.' };
  }

  /**
   * Starts a password reset by mailing a 6-digit code to the address on file,
   * which `resetPassword` then spends.
   *
   * The admin-fulfilled path this replaced is still here as the fallback: if
   * the mail cannot be sent, every admin gets the persistent alert they used
   * to get and can reset the password by hand with
   * `POST /admin/members/:id/reset-password`.
   *
   * The response is identical whether or not the account exists, so this
   * endpoint cannot be used to enumerate registered emails.
   *
   * Suspended accounts are treated like unknown ones: suspension is reversed
   * by an admin, not by the member, so a reset must not mail a suspended
   * person, alert admins on their behalf, or let them change credentials.
   */
  async forgotPassword(email: string): Promise<{ message: string }> {
    const profile = await this.profiles.getByEmail(email);
    if (!profile || profile.deletedAt || !profile.isActive) {
      return { message: AuthService.passwordResetAcknowledgement };
    }

    // Every branch below returns the same message. A cooldown hit, a mail
    // failure and a plain success all have to look identical from outside, or
    // the differences become the account-enumeration oracle the constant
    // wording exists to close.
    if (
      (await this.authCodes.secondsUntilResend(profile.id, 'password_reset')) >
      0
    ) {
      return { message: AuthService.passwordResetAcknowledgement };
    }

    const sent = await this.authCodes.issueAndSend(profile, 'password_reset');
    if (!sent) {
      // Mail is the primary path; the admin alert is what the flow used to be
      // and is still the backstop when the provider is unreachable or the
      // member's address bounces.
      await this.notifyAdminsOfPasswordResetRequest(profile);
    }
    return { message: AuthService.passwordResetAcknowledgement };
  }

  /**
   * Completes a reset with the mailed code.
   *
   * Entering the code proves control of the inbox, so this also settles
   * `emailVerifiedAt` for accounts that had never confirmed their address --
   * there is nothing left to prove once a code sent there has come back.
   *
   * Suspended accounts are treated like unknown ones, and are refused before
   * the code is checked, so a code issued before the suspension cannot be
   * redeemed: only an admin lifts a suspension, never the member's own reset.
   */
  async resetPassword(dto: ResetPasswordDto): Promise<{ message: string }> {
    const profile = await this.profiles.getByEmail(dto.email);
    if (!profile || profile.deletedAt || !profile.isActive) {
      // No live code can exist for an account that does not, so the answer is
      // the one a wrong code gets. Returning "no such account" here would undo
      // the anti-enumeration work done by forgot-password. A suspended account
      // gets the same answer for the same reason.
      throw new BadRequestException(
        'That code is incorrect or has expired. Request a new one.',
      );
    }

    await this.authCodes.verify(profile.id, 'password_reset', dto.code);

    if (this.mode === 'postgres') {
      await this.profiles.setPasswordHash(
        profile.id,
        await bcrypt.hash(dto.newPassword, 10),
      );
    } else {
      await this.profiles.update(profile.id, { password: dto.newPassword });
    }

    if (!profile.emailVerifiedAt) {
      await this.profiles.update(profile.id, {
        emailVerifiedAt: new Date().toISOString(),
      });
    }

    // Whoever held the old password is out. This is the whole point of a
    // reset, and it is why the caller has to log in again afterwards rather
    // than being handed a session here.
    await this.profiles.bumpTokenVersion(profile.id);

    this.notificationService.notify(
      profile.id,
      'Password changed',
      'Your password was reset using a code sent to your email. If this was ' +
        'not you, contact support immediately.',
      { profileId: profile.id },
      true,
      'account',
    );

    return {
      message: 'Password updated. Sign in with your new password.',
    };
  }

  private async notifyAdminsOfPasswordResetRequest(
    profile: Profile,
  ): Promise<void> {
    try {
      const admins = await this.profiles.listByRole('admin');
      if (admins.length === 0) {
        this.logger.warn(
          `Password reset requested by ${profile.id} but no admin exists to action it.`,
        );
        return;
      }

      for (const admin of admins) {
        this.notificationService.notify(
          admin.id,
          'Password reset requested',
          `${profile.fullName} (${profile.email}) asked to reset their password, ` +
            'but the reset code could not be emailed to them. Verify their ' +
            'identity, then set a new password from the member profile.',
          { profileId: profile.id, action: 'password_reset_request' },
          true,
          'account',
        );
      }
    } catch (error) {
      this.logger.error(
        `Could not raise a password reset request for ${profile.id}: ${String(error)}`,
      );
    }
  }

  /**
   * Admin-fulfilled password reset. Postgres-only: it writes the bcrypt hash
   * directly, which no other auth path owns.
   */
  async adminResetPassword(
    profileId: string,
    newPassword: string,
  ): Promise<{ message: string }> {
    const profile = await this.profiles.getById(profileId);
    if (profile) assertAccountNotDeleted(profile);
    if (this.mode !== 'postgres') {
      throw new BadRequestException(
        'Admin password reset requires PERSISTENCE_MODE=postgres.',
      );
    }
    if (!profile) throw new NotFoundException('Member not found');

    await this.profiles.setPasswordHash(
      profile.id,
      await bcrypt.hash(newPassword, 10),
    );
    // Anyone holding a token for this account loses it immediately — the
    // point of a reset is that the previous holder can no longer get in.
    await this.profiles.bumpTokenVersion(profile.id);

    this.notificationService.notify(
      profile.id,
      'Password reset',
      'An administrator set a new password for your account. Sign in with the ' +
        'password they gave you, then change it from Account settings.',
      { profileId: profile.id },
      true,
      'account',
    );

    return { message: 'Password reset. Give the new password to the member.' };
  }

  private async notifyAdminOfPendingRegistration(
    profile: Profile,
  ): Promise<void> {
    try {
      // Every admin, not just the first row returned: a pending registration
      // going only to an admin who is on leave means it sits unapproved.
      for (const admin of await this.profiles.listByRole('admin')) {
        this.notificationService.notify(
          admin.id,
          'New registration pending',
          `Pending member approval: ${profile.fullName}`,
          { profileId: profile.id },
          true,
          'account',
        );
      }
    } catch (error) {
      this.logger.warn(
        `Registered ${profile.email}, but could not notify admins: ${
          error instanceof Error ? error.message : String(error)
        }`,
      );
    }
  }

  private async requireUsableInvite(token: string): Promise<InviteLink> {
    const normalized = token.trim();
    const invite = await this.invites.findByToken(normalized);
    if (!invite) {
      throw new BadRequestException('Invite code is invalid');
    }
    if (invite.usedAt) {
      throw new BadRequestException('Invite code has already been used');
    }
    if (new Date(invite.expiresAt) < new Date()) {
      throw new BadRequestException('Invite code has expired');
    }
    return invite;
  }

  private static inviteStatus(
    invite: InviteLink,
    now: number,
  ): InviteCodeStatus {
    if (invite.usedAt) {
      return 'used';
    }
    return new Date(invite.expiresAt).getTime() < now ? 'expired' : 'active';
  }

  /**
   * Resolves the given profile ids to display names in one pass. Missing ids
   * (a deleted account, or an invite with no creator recorded) are simply left
   * out, so callers fall back to showing the raw id or nothing at all.
   */
  private async resolveProfileNames(
    ids: readonly (string | undefined)[],
  ): Promise<Map<string, string>> {
    const unique = [...new Set(ids.filter((id): id is string => !!id))];
    const names = new Map<string, string>();
    await Promise.all(
      unique.map(async (id) => {
        const profile = await this.profiles.getById(id);
        if (profile?.fullName) {
          names.set(id, profile.fullName);
        }
      }),
    );
    return names;
  }

  private enrichInvite(invite: InviteLink): InviteCodeResult {
    return {
      ...invite,
      code: invite.token,
      expiresInMinutes: AuthService.inviteCodeTtlMinutes,
    };
  }

  private async generateUniqueInviteCode(): Promise<string> {
    for (let attempt = 0; attempt < 50; attempt += 1) {
      const code = this.randomInviteCode();
      const existing = await this.invites.findByToken(code);
      if (!existing) {
        return code;
      }
    }

    throw new InternalServerErrorException(
      'Could not generate a unique invite code',
    );
  }

  private randomInviteCode(): string {
    while (true) {
      let code = '';
      for (let index = 0; index < AuthService.inviteCodeLength; index += 1) {
        const charIndex = randomInt(AuthService.inviteAlphabet.length);
        code += AuthService.inviteAlphabet[charIndex];
      }

      if (/[A-Z]/.test(code) && /[a-z]/.test(code) && /\d/.test(code)) {
        return code;
      }
    }
  }
}
