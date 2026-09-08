import { RiderAreaBucket } from '../../batch/rider-area-matching';

/**
 * Six riders spanning all five rider buckets and all seven coverage areas.
 *
 * Zone strings are chosen to land in exactly one bucket via the keyword table
 * in rider-area-matching.ts — riders.spec.ts asserts that, so a keyword change
 * that silently re-buckets a rider fails the build.
 *
 * Three riders lean toward the Bulacan hub and three toward Makati, matching
 * HUB_AFFINITY, so batch generation has a real choice to make for each hub
 * instead of one obvious candidate.
 */
export interface SeedRider {
  key: string;
  fullName: string;
  contactNumber: string;
  vehiclePlate: string;
  coverageZone: string[];
  expectedBucket: RiderAreaBucket;
}

export const SEED_RIDERS: SeedRider[] = [
  {
    key: 'r1',
    fullName: 'Ariel Bautista',
    contactNumber: '09990000101',
    vehiclePlate: 'SIM 1001',
    coverageZone: ['Bulacan'],
    expectedBucket: 'bulacan',
  },
  {
    key: 'r2',
    fullName: 'Noel Villanueva',
    contactNumber: '09990000102',
    vehiclePlate: 'SIM 1002',
    coverageZone: ['Bulacan', 'Pampanga'],
    expectedBucket: 'bulacan',
  },
  {
    key: 'r3',
    fullName: 'Dennis Ramos',
    contactNumber: '09990000103',
    vehiclePlate: 'SIM 1003',
    coverageZone: ['North Metro', 'Caloocan', 'Valenzuela'],
    expectedBucket: 'north_metro',
  },
  {
    key: 'r4',
    fullName: 'Joel Mercado',
    contactNumber: '09990000104',
    vehiclePlate: 'SIM 1004',
    coverageZone: ['Central Metro', 'Quezon', 'Pasig'],
    expectedBucket: 'central_metro',
  },
  {
    key: 'r5',
    fullName: 'Ramon Salazar',
    contactNumber: '09990000105',
    vehiclePlate: 'SIM 1005',
    coverageZone: ['Makati', 'BGC', 'Taguig'],
    expectedBucket: 'makati_bgc',
  },
  {
    key: 'r6',
    fullName: 'Elmer Aquino',
    contactNumber: '09990000106',
    vehiclePlate: 'SIM 1006',
    coverageZone: ['South Metro', 'Laguna', 'Cavite'],
    expectedBucket: 'south_metro',
  },
];
