import { HubId } from '../../store/types';
import { haversineKm } from './haversine';

export function assignNearestHub(
  latitude: number,
  longitude: number,
  hubs: Record<HubId, { latitude: number; longitude: number }>,
): HubId {
  const bulacanDistance = haversineKm(
    latitude,
    longitude,
    hubs.bulacan.latitude,
    hubs.bulacan.longitude,
  );
  const makatiDistance = haversineKm(
    latitude,
    longitude,
    hubs.makati.latitude,
    hubs.makati.longitude,
  );

  return bulacanDistance <= makatiDistance ? 'bulacan' : 'makati';
}
