/**
 * Real Philippine locations, one cluster per coverage area.
 *
 * Every coordinate here is asserted against the live coverage definition by
 * geo.spec.ts, so a fixture that drifts outside its area fails the build
 * rather than producing bookings the API silently rejects at seed time.
 */

export interface SeedPlace {
  label: string;
  address: string;
  latitude: number;
  longitude: number;
  /** Coverage area this place is expected to fall inside. */
  area: string;
  /** Rider bucket that serves it, per rider-area-matching.ts keywords. */
  bucket:
    | 'bulacan'
    | 'north_metro'
    | 'central_metro'
    | 'makati_bgc'
    | 'south_metro';
}

export const SEED_PLACES: SeedPlace[] = [
  // --- Bulacan hub -------------------------------------------------------
  {
    label: 'Malolos',
    address: 'Capitol View Park, Malolos, Bulacan',
    latitude: 14.8433,
    longitude: 120.8114,
    area: 'Bulacan hub',
    bucket: 'bulacan',
  },
  {
    label: 'Meycauayan',
    address: 'Malhacan Road, Meycauayan, Bulacan',
    latitude: 14.7369,
    longitude: 120.9608,
    area: 'Bulacan hub',
    bucket: 'bulacan',
  },
  {
    label: 'Marilao',
    address: 'Governor Halili Ave, Marilao, Bulacan',
    latitude: 14.7583,
    longitude: 120.9478,
    area: 'Bulacan hub',
    bucket: 'bulacan',
  },
  {
    label: 'Guiguinto',
    address: 'Cagayan Valley Road, Guiguinto, Bulacan',
    latitude: 14.8317,
    longitude: 120.8747,
    area: 'Bulacan hub',
    bucket: 'bulacan',
  },

  // --- Pampanga ----------------------------------------------------------
  {
    label: 'San Fernando',
    address: 'Dolores, City of San Fernando, Pampanga',
    latitude: 15.0349,
    longitude: 120.6898,
    area: 'Pampanga',
    bucket: 'bulacan',
  },
  {
    label: 'Apalit',
    address: 'San Vicente, Apalit, Pampanga',
    latitude: 14.9524,
    longitude: 120.7576,
    area: 'Pampanga',
    bucket: 'bulacan',
  },
  {
    label: 'Mexico',
    address: 'San Antonio, Mexico, Pampanga',
    latitude: 15.0656,
    longitude: 120.7186,
    area: 'Pampanga',
    bucket: 'bulacan',
  },

  // --- North Metro -------------------------------------------------------
  {
    label: 'Caloocan',
    address: 'Camarin Road, Caloocan City',
    latitude: 14.7566,
    longitude: 120.9838,
    area: 'North Metro',
    bucket: 'north_metro',
  },
  {
    label: 'Valenzuela',
    address: 'Maysan Road, Valenzuela City',
    latitude: 14.7011,
    longitude: 120.983,
    area: 'North Metro',
    bucket: 'north_metro',
  },
  {
    label: 'Malabon',
    address: 'Gov. Pascual Ave, Malabon City',
    latitude: 14.6681,
    longitude: 120.9567,
    area: 'North Metro',
    bucket: 'north_metro',
  },
  {
    label: 'Navotas',
    address: 'M. Naval Street, Navotas City',
    latitude: 14.6667,
    longitude: 120.9417,
    area: 'North Metro',
    bucket: 'north_metro',
  },

  // --- Central Metro -----------------------------------------------------
  {
    label: 'Quezon City',
    address: 'Tomas Morato Ave, Quezon City',
    latitude: 14.6349,
    longitude: 121.0355,
    area: 'Central Metro',
    bucket: 'central_metro',
  },
  {
    label: 'Pasig',
    address: 'Ortigas Center, Pasig City',
    latitude: 14.5764,
    longitude: 121.0851,
    area: 'Central Metro',
    bucket: 'central_metro',
  },
  {
    label: 'Mandaluyong',
    address: 'Shaw Boulevard, Mandaluyong City',
    latitude: 14.5794,
    longitude: 121.0359,
    area: 'Central Metro',
    bucket: 'central_metro',
  },
  {
    label: 'Marikina',
    address: 'Katipunan Street, Marikina City',
    latitude: 14.6507,
    longitude: 121.1029,
    area: 'Central Metro',
    bucket: 'central_metro',
  },
  {
    label: 'Manila',
    address: 'Taft Avenue, Ermita, Manila',
    latitude: 14.5799,
    longitude: 120.9843,
    area: 'Central Metro',
    bucket: 'central_metro',
  },
  {
    label: 'San Juan',
    address: 'N. Domingo Street, San Juan City',
    latitude: 14.6019,
    longitude: 121.0355,
    area: 'Central Metro',
    bucket: 'central_metro',
  },

  // --- Makati / BGC ------------------------------------------------------
  {
    label: 'Makati CBD',
    address: 'Ayala Avenue, Makati City',
    latitude: 14.5547,
    longitude: 121.0244,
    area: 'Makati / BGC',
    bucket: 'makati_bgc',
  },
  {
    label: 'BGC',
    address: '5th Avenue, Bonifacio Global City, Taguig',
    latitude: 14.5509,
    longitude: 121.0509,
    area: 'Makati / BGC',
    bucket: 'makati_bgc',
  },
  {
    label: 'Taguig',
    address: 'Gen. Luna Street, Taguig City',
    latitude: 14.5176,
    longitude: 121.0509,
    area: 'Makati / BGC',
    bucket: 'makati_bgc',
  },
  {
    label: 'Poblacion',
    address: 'Kalayaan Ave, Poblacion, Makati City',
    latitude: 14.5657,
    longitude: 121.0294,
    area: 'Makati / BGC',
    bucket: 'makati_bgc',
  },

  // --- Laguna ------------------------------------------------------------
  {
    label: 'Santa Rosa',
    address: 'Balibago, Santa Rosa, Laguna',
    latitude: 14.3122,
    longitude: 121.1114,
    area: 'Laguna',
    bucket: 'south_metro',
  },
  {
    label: 'Binan',
    address: 'San Antonio, Binan, Laguna',
    latitude: 14.3423,
    longitude: 121.0809,
    area: 'Laguna',
    bucket: 'south_metro',
  },
  {
    label: 'Calamba',
    address: 'Real Street, Calamba, Laguna',
    latitude: 14.2117,
    longitude: 121.1653,
    area: 'Laguna',
    bucket: 'south_metro',
  },
  {
    label: 'San Pedro',
    address: 'Pacita Complex, San Pedro, Laguna',
    latitude: 14.3583,
    longitude: 121.0583,
    area: 'Laguna',
    bucket: 'south_metro',
  },

  // --- Cavite ------------------------------------------------------------
  {
    label: 'Bacoor',
    address: 'Molino Boulevard, Bacoor, Cavite',
    latitude: 14.459,
    longitude: 120.9426,
    area: 'Cavite',
    bucket: 'south_metro',
  },
  {
    label: 'Imus',
    address: 'Aguinaldo Highway, Imus, Cavite',
    latitude: 14.4297,
    longitude: 120.9367,
    area: 'Cavite',
    bucket: 'south_metro',
  },
  {
    label: 'Dasmarinas',
    address: 'Salawag, Dasmarinas, Cavite',
    latitude: 14.3294,
    longitude: 120.9367,
    area: 'Cavite',
    bucket: 'south_metro',
  },
];

/**
 * Deliberately outside every coverage circle, so the seeder can prove the
 * booking API rejects it rather than assuming the rule works.
 */
export const OUT_OF_COVERAGE_PLACE: SeedPlace = {
  label: 'Baguio',
  address: 'Session Road, Baguio City, Benguet',
  latitude: 16.4023,
  longitude: 120.596,
  area: 'none',
  bucket: 'bulacan',
};

export function placesInBucket(bucket: SeedPlace['bucket']): SeedPlace[] {
  return SEED_PLACES.filter((place) => place.bucket === bucket);
}
