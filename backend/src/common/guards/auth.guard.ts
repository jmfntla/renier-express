import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { AppStore } from '../../store/app.store';

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly store: AppStore) {}

  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest();
    const authorization = request.headers.authorization as string | undefined;
    if (!authorization?.startsWith('Bearer ')) {
      throw new UnauthorizedException('Missing bearer token');
    }

    const token = authorization.replace('Bearer ', '').trim();
    const session = this.store.getSession(token);
    if (!session) {
      throw new UnauthorizedException('Invalid token');
    }

    const user = this.store.getProfile(session.profileId);
    if (!user) {
      throw new UnauthorizedException('Profile not found');
    }

    request.user = user;
    request.session = session;
    return true;
  }
}
