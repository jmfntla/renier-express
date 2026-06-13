import {
  BadRequestException,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { SupabaseService } from '../../supabase/supabase.service';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';
import { ChangePasswordDto } from './dto/change-password.dto';
import { ChangeEmailDto } from './dto/change-email.dto';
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
    private readonly supabase: SupabaseService,
    private readonly configService: ConfigService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  async getMe(user: Profile) {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    const { password, ...safe } = profile;
    void password;
    return safe;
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
    const updated = await this.profiles.update(user.id, {
      fullName: dto.fullName.trim(),
      contactNumber: dto.contactNumber.trim(),
    });
    const { password, ...safe } = updated;
    void password;
    return safe;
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

    if (this.mode === 'supabase') {
      return this.changePasswordSupabase(user, dto);
    }
    return this.changePasswordMemory(user, dto);
  }

  async changeEmail(
    user: Profile,
    dto: ChangeEmailDto,
  ): Promise<{ message: string }> {
    const normalizedEmail = dto.newEmail.trim().toLowerCase();

    if (normalizedEmail === user.email.toLowerCase()) {
      throw new BadRequestException(
        'New email must differ from current email',
      );
    }

    if (this.mode === 'supabase') {
      return this.changeEmailSupabase(user, dto, normalizedEmail);
    }
    return this.changeEmailMemory(user, dto, normalizedEmail);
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

  private async changePasswordSupabase(
    user: Profile,
    dto: ChangePasswordDto,
  ): Promise<ChangePasswordResult> {
    const authClient = this.supabase.authClient;
    const adminClient = this.supabase.adminClient;
    if (!authClient || !adminClient) {
      throw new InternalServerErrorException('Supabase client not configured');
    }

    const { error: verifyError } = await authClient.auth.signInWithPassword({
      email: user.email,
      password: dto.currentPassword,
    });
    if (verifyError) {
      throw new UnauthorizedException('Current password is incorrect');
    }

    const { error: updateError } =
      await adminClient.auth.admin.updateUserById(user.authId, {
        password: dto.newPassword,
      });
    if (updateError) {
      throw new InternalServerErrorException(
        `Could not update password: ${updateError.message}`,
      );
    }

    const { data, error: signInError } =
      await authClient.auth.signInWithPassword({
        email: user.email,
        password: dto.newPassword,
      });
    if (signInError || !data.session) {
      throw new InternalServerErrorException(
        'Password updated but could not re-issue session',
      );
    }

    return {
      message: 'Password updated successfully',
      accessToken: data.session.access_token,
      refreshToken: data.session.refresh_token,
      expiresAt: data.session.expires_at ?? null,
    };
  }

  private async changeEmailMemory(
    user: Profile,
    dto: ChangeEmailDto,
    normalizedEmail: string,
  ): Promise<{ message: string }> {
    const profile = await this.profiles.getById(user.id);
    if (!profile || profile.password !== dto.currentPassword) {
      throw new UnauthorizedException('Current password is incorrect');
    }

    const existing = await this.profiles.getByEmail(normalizedEmail);
    if (existing && existing.id !== user.id) {
      throw new BadRequestException('Email is already registered');
    }

    await this.profiles.update(user.id, { email: normalizedEmail });
    return { message: 'Email updated successfully' };
  }

  private async changeEmailSupabase(
    user: Profile,
    dto: ChangeEmailDto,
    normalizedEmail: string,
  ): Promise<{ message: string }> {
    const authClient = this.supabase.authClient;
    const adminClient = this.supabase.adminClient;
    if (!authClient || !adminClient) {
      throw new InternalServerErrorException('Supabase client not configured');
    }

    const { error: verifyError } = await authClient.auth.signInWithPassword({
      email: user.email,
      password: dto.currentPassword,
    });
    if (verifyError) {
      throw new UnauthorizedException('Current password is incorrect');
    }

    const existing = await this.profiles.getByEmail(normalizedEmail);
    if (existing && existing.id !== user.id) {
      throw new BadRequestException('Email is already registered');
    }

    const { error: updateError } =
      await adminClient.auth.admin.updateUserById(user.authId, {
        email: normalizedEmail,
        email_confirm: true,
      });
    if (updateError) {
      throw new InternalServerErrorException(
        `Could not update email: ${updateError.message}`,
      );
    }

    await this.profiles.update(user.id, { email: normalizedEmail });
    return { message: 'Email updated successfully' };
  }
}
