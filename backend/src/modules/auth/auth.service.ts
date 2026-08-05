import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  InternalServerErrorException,
  Logger,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomInt, randomUUID } from 'crypto';
import * as bcrypt from 'bcryptjs';
import { signAuthToken } from '../../common/auth/jwt';
import { AppStore } from '../../store/app.store';
import { InviteLink, Profile } from '../../store/types';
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

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private readonly mode: PersistenceMode;
  private static readonly inviteCodeLength = 10;
  private static readonly inviteCodeTtlMinutes = 20;
  private static readonly inviteAlphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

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
    return { ...session, profile, nextStep: 'pending_approval' };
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

    const authId =
      this.mode === 'supabase'
        ? await this.createSupabaseAuthUser(dto.email, dto.password)
        : randomUUID();
    const passwordHash =
      this.mode === 'postgres' ? await bcrypt.hash(dto.password, 10) : undefined;

    let profile: Profile;
    try {
      profile = await this.profiles.create({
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
      });
    } catch (error) {
      await this.cleanupSupabaseAuthUser(authId);
      throw error;
    }

    const session = await this.createRegistrationSession(profile, dto);
    return { profile, session };
  }

  async registerWithInvite(
    token: string,
    dto: RegisterDto,
  ): Promise<RegisterResult> {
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

    return { ...session, profile, nextStep: 'login' };
  }

  async login(dto: LoginDto): Promise<LoginResult> {
    if (this.mode === 'supabase') {
      return this.loginSupabase(dto);
    }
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
    const { token, expiresAt } = signAuthToken(found.profile.id);
    return {
      accessToken: token,
      refreshToken: null,
      expiresAt,
      tokenType: 'Bearer',
      profile: found.profile,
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

    if (this.mode === 'postgres') {
      const { token, expiresAt } = signAuthToken(profile.id);
      return {
        accessToken: token,
        refreshToken: null,
        expiresAt,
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
      for (
        let index = 0;
        index < AuthService.inviteCodeLength;
        index += 1
      ) {
        const charIndex = randomInt(AuthService.inviteAlphabet.length);
        code += AuthService.inviteAlphabet[charIndex];
      }

      if (
        /[A-Z]/.test(code) &&
        /[a-z]/.test(code) &&
        /\d/.test(code)
      ) {
        return code;
      }
    }
  }
}
