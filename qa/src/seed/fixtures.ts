/**
 * Booking fixtures for seeding a test environment.
 *
 * Coordinates are real places inside the live coverage areas served by
 * GET /settings, grouped so the batching stage has something meaningful to do:
 * three tight neighbourhood groups plus a deliberate far-flung one.
 *
 * The live DBSCAN tuning is eps = 2 km, minSamples = 2. Points inside a group
 * here sit well under a kilometre apart, and the groups sit tens of kilometres
 * apart, so the grouping the batcher produces should be obvious on a map -
 * which is the point when a human has to eyeball the result during a defense.
 *
 * This is seed data for the API layer, NOT the clustering correctness fixture.
 * Objective 3 asserts against cluster.py directly with synthetic geometry,
 * where the expected answer can be stated exactly instead of inferred.
 */

export interface BookingFixture {
  group: string;
  dropoffAddress: string;
  dropoffLat: number;
  dropoffLng: number;
  recipientName: string;
  recipientContact: string;
  itemDescription: string;
  timeWindowPreference: 'morning' | 'afternoon' | 'evening';
  /** Which seeded member books this one. */
  owner: 'member' | 'member2';
  paymentOnDelivery?: boolean;
  codAmount?: number;
}

/** Consolidation point every fixture is picked up from: the Bulacan hub. */
export const PICKUP = {
  pickupAddress: 'Renier Express Hub, MacArthur Highway, Guiguinto, Bulacan',
  pickupLat: 14.7946,
  pickupLng: 120.8799,
};

export const BOOKING_FIXTURES: BookingFixture[] = [
  // --- Malolos cluster -----------------------------------------------------
  {
    group: 'malolos',
    dropoffAddress: 'Capitol View Park, Malolos, Bulacan',
    dropoffLat: 14.8433,
    dropoffLng: 120.8114,
    recipientName: 'Maria Santos',
    recipientContact: '09171000101',
    itemDescription: 'Small parcel - documents and a laptop charger',
    timeWindowPreference: 'morning',
    owner: 'member',
  },
  {
    group: 'malolos',
    dropoffAddress: 'Paseo del Congreso, Malolos, Bulacan',
    dropoffLat: 14.8471,
    dropoffLng: 120.8156,
    recipientName: 'Andres Bonifacio',
    recipientContact: '09171000102',
    itemDescription: 'Boxed kitchen appliance, handle with care',
    timeWindowPreference: 'morning',
    owner: 'member',
    paymentOnDelivery: true,
    codAmount: 1450,
  },
  {
    group: 'malolos',
    dropoffAddress: 'Bulihan, Malolos, Bulacan',
    dropoffLat: 14.8398,
    dropoffLng: 120.8189,
    recipientName: 'Corazon Reyes',
    recipientContact: '09171000103',
    itemDescription: 'Two sealed shoe boxes',
    timeWindowPreference: 'morning',
    owner: 'member2',
  },

  // --- Meycauayan cluster --------------------------------------------------
  {
    group: 'meycauayan',
    dropoffAddress: 'Calvario, Meycauayan, Bulacan',
    dropoffLat: 14.7369,
    dropoffLng: 120.96,
    recipientName: 'Jose Rizal',
    recipientContact: '09171000104',
    itemDescription: 'Refrigerated goods, keep upright',
    timeWindowPreference: 'afternoon',
    owner: 'member',
  },
  {
    group: 'meycauayan',
    dropoffAddress: 'Banga, Meycauayan, Bulacan',
    dropoffLat: 14.7402,
    dropoffLng: 120.9641,
    recipientName: 'Gabriela Silang',
    recipientContact: '09171000105',
    itemDescription: 'Flat pack furniture, one carton',
    timeWindowPreference: 'afternoon',
    owner: 'member2',
  },
  {
    group: 'meycauayan',
    dropoffAddress: 'Malhacan, Meycauayan, Bulacan',
    dropoffLat: 14.7331,
    dropoffLng: 120.9558,
    recipientName: 'Emilio Aguinaldo',
    recipientContact: '09171000106',
    itemDescription: 'Assorted dry goods in a sealed sack',
    timeWindowPreference: 'afternoon',
    owner: 'member',
    paymentOnDelivery: true,
    codAmount: 780,
  },

  // --- Makati / BGC cluster ------------------------------------------------
  {
    group: 'makati',
    dropoffAddress: 'Ayala Avenue, Makati City',
    dropoffLat: 14.5547,
    dropoffLng: 121.0244,
    recipientName: 'Melchora Aquino',
    recipientContact: '09171000107',
    itemDescription: 'Legal documents, signature required',
    timeWindowPreference: 'morning',
    owner: 'member2',
  },
  {
    group: 'makati',
    dropoffAddress: 'Rockwell Center, Makati City',
    dropoffLat: 14.5658,
    dropoffLng: 121.0364,
    recipientName: 'Apolinario Mabini',
    recipientContact: '09171000108',
    itemDescription: 'Fragile glassware, double boxed',
    timeWindowPreference: 'morning',
    owner: 'member',
  },
  {
    group: 'makati',
    dropoffAddress: 'Poblacion, Makati City',
    dropoffLat: 14.5654,
    dropoffLng: 121.0296,
    recipientName: 'Juan Luna',
    recipientContact: '09171000109',
    itemDescription: 'Framed artwork, do not stack',
    timeWindowPreference: 'evening',
    owner: 'member2',
  },

  // --- Deliberate outlier --------------------------------------------------
  // Inside coverage (Pampanga, 38 km radius) but tens of kilometres from every
  // other stop. A batcher that groups this with anything else is wrong.
  {
    group: 'outlier-pampanga',
    dropoffAddress: 'San Fernando, Pampanga',
    dropoffLat: 15.0343,
    dropoffLng: 120.684,
    recipientName: 'Gregoria de Jesus',
    recipientContact: '09171000110',
    itemDescription: 'Single envelope, priority handling',
    timeWindowPreference: 'afternoon',
    owner: 'member',
  },
];
