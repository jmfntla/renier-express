export const CURRENT_TERMS_VERSION = '2026-11-08';

export function termsState(profile: { termsVersionAccepted?: string | null }) {
  return {
    currentTermsVersion: CURRENT_TERMS_VERSION,
    termsAcceptanceRequired:
      profile.termsVersionAccepted !== CURRENT_TERMS_VERSION,
  };
}
