import { Profile } from '../../store/types';

/** Dispatch requires an active rider account; availability alone cannot undo suspension. */
export function isAssignableRider(profile: Profile | undefined): boolean {
  return profile?.role === 'rider' && profile.isActive === true;
}
