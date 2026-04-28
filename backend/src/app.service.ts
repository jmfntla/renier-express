import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { resolvePersistenceMode } from './common/utils/persistence-mode';

@Injectable()
export class AppService {
  constructor(private readonly configService: ConfigService) {}

  getHello(): string {
    return 'Hello World!';
  }

  getHealth() {
    const persistence =
      resolvePersistenceMode(this.configService) === 'supabase'
        ? 'supabase'
        : 'in_memory';
    return {
      status: 'ok',
      timestamp: new Date().toISOString(),
      mode: 'thin_slice',
      persistence,
    };
  }
}
