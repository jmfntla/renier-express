import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  InternalServerErrorException,
  Logger,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomBytes, randomUUID } from 'crypto';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { InviteLinkRepository } from '../../repositories/invite-link.repository';
import { SupabaseService } from '../../supabase/supabase.service';
import { NotificationService } from '../notification/notification.service';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';

export interface LoginResult {
  accessToken: string;
  refreshToken: string | null;
  expiresAt: number | null;
  tokenType: 'Bearer';
  profile: Profile;
}

export interface RegisterResult extends LoginResult {
  nextStep: 'pending_approval' | 'login';
}

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly mode: PersistenceMode;

  constructor(
    private readonly store: AppStore,
    private readonly profiles: ProfileRepository,
    private readonly invites: InviteLinkRepository,
    private readonly supabase: SupabaseService,
    private readonly configService: ConfigService,
    private readonly notificationService: NotificationService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  async register(dto: RegisterDto): Promise<RegisterResult> {
    const existing = await this.profiles.getByEmail(dto.email);
    if (existing) {
      throw new BadRequestException('Email is already registered');
    }

    const authId =
      this.mode === 'supabase'
        ? await this.createSupabaseAuthUser(dto.email, dto.password)
        : randomUUID();

    let profile: Profile;
    try {
      profile = await this.profiles.create({
        authId,
        role: 'member',
        fullName: dto.fullName,
        contactNumber: dto.contactNumber,
        email: dto.email,
        password: this.mode === 'memory' ? dto.password : undefined,
        registrationStatus: 'pending',
        dcphIdPhotoPath: dto.dcphIdPhotoPath ?? dto.dcphIdPhotoUrl,
        isActive: true,
      });
    } catch (error) {
      await this.cleanupSupabaseAuthUser(authId);
      throw error;
    }

    await this.notifyAdminOfPendingRegistration(profile);
    const session = await this.createRegistrationSession(profile, dto);
    return { ...session, nextStep: 'pending_approval' };
  }

  async registerWithInvite(
    token: string,
    dto: RegisterDto,
  ): Promise<RegisterResult> {
    const invite = await this.invites.findByToken(token);
    if (!invite) {
      throw new BadRequestException('Invite token is invalid');
    }
    if (invite.usedAt) {
      throw new BadRequestException('Invite token has already been used');
    }
    if (new Date(invite.expiresAt) < new Date()) {
      throw new BadRequestException('Invite token has expired');
    }

    const result = await this.register(dto);
    const approved = await this.profiles.update(result.profile.id, {
      registrationStatus: 'approved',
      inviteLinkId: invite.id,
    });
    await this.invites.markUsed(invite.id, approved.id);

    return { ...result, profile: approved, nextStep: 'login' };
  }

  async login(dto: LoginDto): Promise<LoginResult> {
    if (this.mode === 'supabase') {
      return this.loginSupabase(dto);
    }
    return this.loginMemory(dto);
  }

  createInvite(createdBy: string) {
    const token = randomBytes(12).toString('hex');
    const expiresAt = new Date(Date.now() + 72 * 60 * 60 * 1000).toISOString();
    return this.invites.create({ createdBy, token, expiresAt });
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
      profile,
    });
  }

  private async loginSupabase(dto: LoginDto): Promise<LoginResult> {
    const client = this.supabase.authClient;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase auth client not configured',
      );
    }
    const { data, error } = await client.auth.signInWithPassword({
      email: dto.email,
      password: dto.password,
    });
    if (error || !data.session || !data.user) {
      throw new UnauthorizedException('Invalid credentials');
    }
    const profile = await this.profiles.getByAuthId(data.user.id);
    if (!profile) {
      throw new UnauthorizedException(
        'Profile not found for authenticated user',
      );
    }
    if (!profile.isActive) {
      throw new ForbiddenException('Your account is suspended.');
    }
    return {
      accessToken: data.session.access_token,
      refreshToken: data.session.refresh_token,
      expiresAt: data.session.expires_at ?? null,
      tokenType: 'Bearer',
      profile,
    };
  }

  private async createRegistrationSession(
    profile: Profile,
    dto: Pick<RegisterDto, 'email' | 'password'>,
  ): Promise<LoginResult> {
    if (this.mode === 'supabase') {
      const client = this.supabase.authClient;
      if (!client) {
        throw new InternalServerErrorException(
          'Supabase auth client not configured',
        );
      }
      const { data, error } = await client.auth.signInWithPassword({
        email: dto.email,
        password: dto.password,
      });
      if (error || !data.session) {
        throw new InternalServerErrorException(
          `Could not sign in newly registered user: ${
            error?.message ?? 'unknown error'
          }`,
        );
      }
      return {
        accessToken: data.session.access_token,
        refreshToken: data.session.refresh_token,
        expiresAt: data.session.expires_at ?? null,
        tokenType: 'Bearer',
        profile,
      };
    }

    const session = this.store.createSession(profile.id);
    return {
      accessToken: session.token,
      refreshToken: null,
      expiresAt: null,
      tokenType: 'Bearer',
      profile,
    };
  }

  async forgotPassword(email: string): Promise<void> {
    const profile = await this.profiles.getByEmail(email);
    if (!profile) {
      return;
    }

    if (this.mode === 'supabase') {
      const client = this.supabase.authClient;
      if (client) {
        await client.auth.resetPasswordForEmail(email);
      }
    }
  }

  private async createSupabaseAuthUser(
    email: string,
    password: string,
  ): Promise<string> {
    const client = this.supabase.adminClient;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase admin client not configured',
      );
    }
    const { data, error } = await client.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
    });
    if (error || !data.user) {
      throw new BadRequestException(
        `Could not create auth user: ${error?.message ?? 'unknown error'}`,
      );
    }
    return data.user.id;
  }

  private async cleanupSupabaseAuthUser(authId: string): Promise<void> {
    if (this.mode !== 'supabase') {
      return;
    }

    const client = this.supabase.adminClient;
    if (!client) {
      return;
    }

    const { error } = await client.auth.admin.deleteUser(authId);
    if (error) {
      this.logger.warn(
        `Failed to roll back auth user ${authId}: ${error.message}`,
      );
    }
  }

  private async notifyAdminOfPendingRegistration(
    profile: Profile,
  ): Promise<void> {
    try {
      const admins = await this.profiles.list();
      const admin = admins.find((item) => item.role === 'admin');
      if (admin) {
        this.notificationService.notify(
          admin.id,
          'New registration pending',
          `Pending member approval: ${profile.fullName}`,
          { profileId: profile.id },
          true,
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
}
