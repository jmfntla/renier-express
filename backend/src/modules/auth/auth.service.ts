import {
  BadRequestException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { randomBytes } from 'crypto';
import { AppStore } from '../../store/app.store';
import { NotificationService } from '../notification/notification.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';

@Injectable()
export class AuthService {
  constructor(
    private readonly store: AppStore,
    private readonly notificationService: NotificationService,
  ) {}

  register(dto: RegisterDto) {
    if (this.store.getProfileByEmail(dto.email)) {
      throw new BadRequestException('Email is already registered');
    }

    const profile = this.store.createProfile({
      role: 'member',
      fullName: dto.fullName,
      contactNumber: dto.contactNumber,
      email: dto.email,
      password: dto.password,
      registrationStatus: 'pending',
      dcphIdPhotoPath: dto.dcphIdPhotoPath ?? dto.dcphIdPhotoUrl,
      isActive: true,
    });

    const admin = this.store.listProfiles().find((item) => item.role === 'admin');
    if (admin) {
      this.notificationService.notify(
        admin.id,
        'New registration pending',
        `Pending member approval: ${profile.fullName}`,
        { profileId: profile.id },
        true,
      );
    }

    return {
      profile,
      nextStep: 'pending_approval',
    };
  }

  registerWithInvite(token: string, dto: RegisterDto) {
    const invite = this.store.findInviteByToken(token);
    if (!invite) {
      throw new BadRequestException('Invite token is invalid');
    }

    if (invite.usedAt) {
      throw new BadRequestException('Invite token has already been used');
    }

    const now = new Date();
    if (new Date(invite.expiresAt) < now) {
      throw new BadRequestException('Invite token has expired');
    }

    const result = this.register(dto);
    result.profile.registrationStatus = 'approved';
    result.profile.inviteLinkId = invite.id;
    this.store.saveProfile(result.profile);

    invite.usedBy = result.profile.id;
    invite.usedAt = now.toISOString();
    this.store.saveInvite(invite);

    return {
      ...result,
      nextStep: 'login',
    };
  }

  login(dto: LoginDto) {
    const profile = this.store.getProfileByEmail(dto.email);
    if (!profile || profile.password !== dto.password) {
      throw new UnauthorizedException('Invalid credentials');
    }

    const session = this.store.createSession(profile.id);
    return {
      accessToken: session.token,
      tokenType: 'Bearer',
      profile,
    };
  }

  createInvite(createdBy: string) {
    const token = randomBytes(12).toString('hex');
    const expiresAt = new Date(Date.now() + 72 * 60 * 60 * 1000).toISOString();
    return this.store.createInviteLink({
      createdBy,
      token,
      expiresAt,
    });
  }
}
