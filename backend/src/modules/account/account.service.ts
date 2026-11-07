import {
  BadRequestException,
  ConflictException,
  Injectable,
  NotFoundException,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as bcrypt from 'bcryptjs';
import { signAuthToken } from '../../common/auth/jwt';
import { CURRENT_TERMS_VERSION, termsState } from '../../common/legal/terms';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';
import { AuthCodeService } from '../auth/auth-code.service';
import { UploadService } from '../upload/upload.service';
import { ChangePasswordDto } from './dto/change-password.dto';
import { ChangeEmailDto } from './dto/change-email.dto';
import { EmailCodeDto } from './dto/email-code.dto';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpdateNotificationPreferencesDto } from './dto/update-notification-preferences.dto';

export interface ChangePasswordResult {
  message: string;
  accessToken: string;
  refreshToken: string | null;
  expiresAt: number | null;
}

@Injectable()
export class AccountService {
  private readonly mode: PersistenceMode;

  constructor(
    private readonly store: AppStore,
    private readonly profiles: ProfileRepository,
    private readonly configService: ConfigService,
    private readonly uploadService: UploadService,
    private readonly authCodes: AuthCodeService,
    private readonly unitOfWork: UnitOfWork,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  private async withAvatarUrl(profile: Profile) {
    const { password, ...safe } = profile;
    void password;
    const avatarUrl = profile.avatarPath
      ? await this.uploadService.createSignedUrl('avatars', profile.avatarPath)
      : undefined;
    return { ...safe, avatarUrl, ...termsState(profile) };
  }

  async getMe(user: Profile) {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    return this.withAvatarUrl(profile);
  }

  async acceptTerms(user: Profile, version: string) {
    if (version !== CURRENT_TERMS_VERSION) {
      throw new ConflictException({
        code: 'terms_version_outdated',
        currentVersion: CURRENT_TERMS_VERSION,
        message: 'These terms have changed. Please review the latest version.',
      });
    }
    return this.unitOfWork.run(async () => {
      await this.unitOfWork.lock(`profile-terms:${user.id}`);
      const profile = await this.profiles.getById(user.id);
      if (!profile) {
        throw new NotFoundException('Profile not found');
      }
      if (profile.termsVersionAccepted === version) {
        return this.withAvatarUrl(profile);
      }
      return this.withAvatarUrl(await this.profiles.update(user.id, {
        termsVersionAccepted: version,
        termsAcceptedAt: new Date().toISOString(),
      }));
    });
  }

  async completeOnboarding(user: Profile) {
    return this.unitOfWork.run(async () => {
      // Two devices may complete together; serialize the read and first write.
      await this.unitOfWork.lock(`profile-onboarding:${user.id}`);
      const profile = await this.profiles.getById(user.id);
      if (!profile) {
        throw new NotFoundException('Profile not found');
      }
      // Completion is permanent, so retries must preserve the original time.
      const alreadyCompleted = profile.onboardingCompletedAt != null;
      if (alreadyCompleted) {
        return this.withAvatarUrl(profile);
      }
      const updated = await this.profiles.update(user.id, {
        onboardingCompletedAt: new Date().toISOString(),
      });
      return this.withAvatarUrl(updated);
    });
  }

  getNotificationPreferences(user: Profile) {
    return this.store.getNotificationPreferences(user.id);
  }

  updateNotificationPreferences(
    user: Profile,
    dto: UpdateNotificationPreferencesDto,
  ) {
    return this.store.setNotificationPreferences(user.id, dto);
  }

  async updateMyProfile(user: Profile, dto: UpdateProfileDto) {
    const patch: Record<string, string> = {};
    if (dto.fullName !== undefined) patch.fullName = dto.fullName.trim();
    if (dto.contactNumber !== undefined) {
      patch.contactNumber = dto.contactNumber.trim();
    }
    if (dto.avatarPath !== undefined) patch.avatarPath = dto.avatarPath.trim();

    const updated = await this.profiles.update(user.id, patch);
    return this.withAvatarUrl(updated);
  }

  async changePassword(
    user: Profile,
    dto: ChangePasswordDto,
  ): Promise<ChangePasswordResult> {
    if (dto.newPassword === dto.currentPassword) {
      throw new BadRequestException(
        'New password must differ from current password',
      );
    }

    if (this.mode === 'postgres') {
      return this.changePasswordPostgres(user, dto);
    }
    return this.changePasswordMemory(user, dto);
  }

  /**
   * Starts a change of address. The new email is parked in `pendingEmail` and
   * a code goes to it; `confirmEmailChange` is what actually moves it.
   *
   * This used to write the new address straight through, so a typo silently
   * pointed the account at an inbox nobody owned -- and with password reset
   * now running through that inbox, that mistake would have locked the member
   * out for good.
   */
  async changeEmail(
    user: Profile,
    dto: ChangeEmailDto,
  ): Promise<{ message: string; pendingEmail: string }> {
    const normalizedEmail = dto.newEmail.trim().toLowerCase();

    if (normalizedEmail === user.email.toLowerCase()) {
      throw new BadRequestException('New email must differ from current email');
    }

    await this.verifyPassword(user, dto.currentPassword);

    const existing = await this.profiles.getByEmail(normalizedEmail);
    if (existing && existing.id !== user.id) {
      throw new BadRequestException('Email is already registered');
    }

    await this.authCodes.assertCanResend(user.id, 'email_change');

    // Mail first: parking `pendingEmail` for a code that never left would
    // leave the account showing a change it cannot finish.
    const sent = await this.authCodes.issueAndSend(
      user,
      'email_change',
      normalizedEmail,
    );
    if (!sent) {
      throw new ServiceUnavailableException(
        'We could not send the confirmation code right now. Try again in a few minutes.',
      );
    }

    await this.profiles.update(user.id, { pendingEmail: normalizedEmail });

    return {
      message: `Enter the 6-digit code we sent to ${normalizedEmail} to finish the change.`,
      pendingEmail: normalizedEmail,
    };
  }

  /**
   * Finishes the change begun by {@link changeEmail}. Entering a code that was
   * mailed to the new address is the proof that the address exists and belongs
   * to whoever asked, so the account lands verified.
   */
  async confirmEmailChange(
    user: Profile,
    dto: EmailCodeDto,
  ): Promise<{ message: string; email: string }> {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    const pending = profile.pendingEmail;
    if (!pending) {
      throw new BadRequestException(
        'There is no email change waiting to be confirmed.',
      );
    }

    const code = await this.authCodes.verify(user.id, 'email_change', dto.code);

    // The code has to belong to the address being adopted. Without this a code
    // issued for an earlier, abandoned request could be spent on a later one.
    if (code.targetEmail.toLowerCase() !== pending.toLowerCase()) {
      throw new BadRequestException(
        'That code was sent to a different address. Request a new one.',
      );
    }

    // Re-checked here, not just at request time: the address was free when the
    // code went out, and someone else may have registered it since.
    const existing = await this.profiles.getByEmail(pending);
    if (existing && existing.id !== user.id) {
      await this.profiles.update(user.id, { pendingEmail: null });
      throw new BadRequestException(
        'That email was registered by someone else while your request was waiting. Start again with a different address.',
      );
    }

    await this.profiles.update(user.id, {
      email: pending,
      pendingEmail: null,
      emailVerifiedAt: new Date().toISOString(),
    });

    return { message: 'Email updated successfully', email: pending };
  }

  /** Abandons a pending change so the member can start over. */
  async cancelEmailChange(user: Profile): Promise<{ message: string }> {
    await this.profiles.update(user.id, { pendingEmail: null });
    await this.authCodes.invalidate(user.id, 'email_change');
    return { message: 'Email change cancelled.' };
  }

  /**
   * Confirms the address already on the account, which is what registration
   * mails a code for. Unverified accounts still work -- admin approval is the
   * gate that matters -- so this is prompted, never forced.
   */
  async verifyEmail(
    user: Profile,
    dto: EmailCodeDto,
  ): Promise<{ message: string; emailVerifiedAt: string }> {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    if (profile.emailVerifiedAt) {
      return {
        message: 'Your email is already confirmed.',
        emailVerifiedAt: profile.emailVerifiedAt,
      };
    }

    await this.authCodes.verify(user.id, 'email_verify', dto.code);
    const updated = await this.profiles.update(user.id, {
      emailVerifiedAt: new Date().toISOString(),
    });

    return {
      message: 'Email confirmed.',
      emailVerifiedAt: updated.emailVerifiedAt ?? new Date().toISOString(),
    };
  }

  /** Sends another confirmation code for the address on the account. */
  async resendVerification(user: Profile): Promise<{ message: string }> {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    if (profile.emailVerifiedAt) {
      return { message: 'Your email is already confirmed.' };
    }

    await this.authCodes.assertCanResend(user.id, 'email_verify');
    const sent = await this.authCodes.issueAndSend(profile, 'email_verify');
    if (!sent) {
      throw new ServiceUnavailableException(
        'We could not send the code right now. Try again in a few minutes.',
      );
    }

    return { message: `Enter the 6-digit code we sent to ${profile.email}.` };
  }

  /**
   * Re-checks the caller's own password before a sensitive change. Holding a
   * session is not enough for these: a borrowed phone should not be able to
   * move the account to another inbox.
   */
  async verifyPassword(user: Profile, currentPassword: string): Promise<void> {
    if (this.mode === 'postgres') {
      return this.verifyPostgresPassword(user, currentPassword);
    }
    const profile = await this.profiles.getById(user.id);
    if (!profile || profile.password !== currentPassword) {
      throw new UnauthorizedException('Current password is incorrect');
    }
  }

  private async verifyPostgresPassword(
    user: Profile,
    currentPassword: string,
  ): Promise<void> {
    const found = await this.profiles.getByEmailWithHash(user.email);
    if (
      !found ||
      !found.passwordHash ||
      !(await bcrypt.compare(currentPassword, found.passwordHash))
    ) {
      throw new UnauthorizedException('Current password is incorrect');
    }
  }

  private async changePasswordPostgres(
    user: Profile,
    dto: ChangePasswordDto,
  ): Promise<ChangePasswordResult> {
    await this.verifyPostgresPassword(user, dto.currentPassword);
    await this.profiles.setPasswordHash(
      user.id,
      await bcrypt.hash(dto.newPassword, 10),
    );
    // Bump first, then mint: every other device's token becomes invalid while
    // the caller keeps a working session.
    const tokenVersion = await this.profiles.bumpTokenVersion(user.id);
    const { token, expiresAt } = signAuthToken(user.id, tokenVersion);
    return {
      message: 'Password updated successfully',
      accessToken: token,
      refreshToken: null,
      expiresAt,
    };
  }

  private async changePasswordMemory(
    user: Profile,
    dto: ChangePasswordDto,
  ): Promise<ChangePasswordResult> {
    const profile = await this.profiles.getById(user.id);
    if (!profile || profile.password !== dto.currentPassword) {
      throw new UnauthorizedException('Current password is incorrect');
    }

    await this.profiles.update(user.id, { password: dto.newPassword });

    const session = this.store.createSession(user.id);
    return {
      message: 'Password updated successfully',
      accessToken: session.token,
      refreshToken: null,
      expiresAt: null,
    };
  }
}
