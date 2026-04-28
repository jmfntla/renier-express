import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { createClient, SupabaseClient } from '@supabase/supabase-js';

const serverAuthOptions = {
  auth: {
    autoRefreshToken: false,
    detectSessionInUrl: false,
    persistSession: false,
  },
};

@Injectable()
export class SupabaseService {
  readonly adminClient?: SupabaseClient;
  readonly authClient?: SupabaseClient;

  constructor(private readonly configService: ConfigService) {
    const url = this.configService.get<string>('SUPABASE_URL');
    const serviceRoleKey = this.configService.get<string>(
      'SUPABASE_SERVICE_ROLE_KEY',
    );
    const anonKey = this.configService.get<string>('SUPABASE_ANON_KEY');

    if (url && serviceRoleKey) {
      this.adminClient = createClient(url, serviceRoleKey, serverAuthOptions);
    }
    if (url && anonKey) {
      this.authClient = createClient(url, anonKey, serverAuthOptions);
    }
  }

  get client(): SupabaseClient | undefined {
    return this.adminClient;
  }
}
