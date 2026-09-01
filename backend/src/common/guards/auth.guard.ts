import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';

const SESSION_EXPIRED_MESSAGE =
  'Your session has expired. Please sign in again.';
import { ConfigService } from '@nestjs/config';
import { AppStore } from '../../store/app.store';
import { ProfileRepository } from '../../repositories/profile.repository';
import { verifyAuthToken } from '../auth/jwt';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../utils/persistence-mode';

@Injectable()
export class AuthGuard implements CanActivate {
  private readonly mode: PersistenceMode;

  constructor(
    private readonly store: AppStore,
    private readonly profiles: ProfileRepository,
    configService: ConfigService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context.switchToHttp().getRequest<{
      headers: { authorization?: string };
      user?: unknown;
      session?: unknown;
    }>();
    const authorization = request.headers.authorization;
    if (!authorization?.startsWith('Bearer ')) {
      throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
    }
    const token = authorization.replace('Bearer ', '').trim();

    if (this.mode === 'postgres') {
      const payload = verifyAuthToken(token);
      if (!payload) {
        throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
      }
      const profile = await this.profiles.getById(payload.sub);
      if (!profile) {
        throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
      }
      if (!profile.isActive) {
        throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
      }
      // Reject tokens issued before the last revocation event for this user.
      if (payload.tokenVersion !== (profile.tokenVersion ?? 0)) {
        throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
      }
      request.user = profile;
      request.session = { token, profileId: profile.id };
      return true;
    }

    const session = this.store.getSession(token);
    if (!session) {
      throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
    }
    const user = this.store.getProfile(session.profileId);
    if (!user) {
      throw new UnauthorizedException(SESSION_EXPIRED_MESSAGE);
    }
    request.user = user;
    request.session = session;
    return true;
  }
}
