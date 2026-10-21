import '../models/app_models.dart';

class DemoRepository {
  SessionUser? _currentUser;

  final List<BookingSummary> _memberBookings = const [
    BookingSummary(
      id: 'booking-1',
      referenceCode: 'RE-20260423-0001',
      recipientName: 'Ana Cruz',
      pickupDate: '2026-04-24',
      deliveryDate: '2026-04-25',
      status: 'confirmed',
    ),
  ];

  final List<BatchSummary> _batches = const [
    BatchSummary(
      id: 'BATCH-001',
      hub: 'Bulacan',
      stopCount: 6,
      status: 'Generated',
      batchDate: '2026-04-24',
      isConfirmed: false,
      isRouteOptimized: false,
    ),
    BatchSummary(
      id: 'BATCH-002',
      hub: 'Makati',
      stopCount: 4,
      status: 'Confirmed',
      batchDate: '2026-04-24',
      isConfirmed: true,
      isRouteOptimized: true,
    ),
  ];

  final List<RouteStop> _routeStops = const [
    RouteStop(
      stopId: 'stop-1',
      orderId: 'order-1',
      sequence: 1,
      type: 'PICKUP',
      contactName: 'Juan Dela Cruz',
      address: 'Muntinlupa City',
      status: 'Pending',
      orderStatus: 'assigned',
      referenceCode: 'RE-20260423-0001',
      batchId: 'BATCH-001',
      scheduledDate: '2026-04-24',
      isCompleted: false,
      latitude: 14.4081,
      longitude: 121.0415,
      hub: 'makati',
      batchCode: 'RE-20260424-MKT-01',
    ),
    RouteStop(
      stopId: 'stop-2',
      orderId: 'order-1',
      sequence: 2,
      type: 'DELIVERY',
      contactName: 'Ana Cruz',
      address: 'Paranaque City',
      status: 'Out for delivery',
      orderStatus: 'out_for_delivery',
      referenceCode: 'RE-20260423-0001',
      batchId: 'BATCH-001',
      scheduledDate: '2026-04-24',
      isCompleted: false,
      latitude: 14.4793,
      longitude: 121.0198,
      hub: 'makati',
      batchCode: 'RE-20260424-MKT-01',
    ),
  ];

  SessionUser? get currentUser => _currentUser;

  Future<SessionUser> login(String email, String password) async {
    if (email == 'admin@renierexpress.local' && password == 'admin123') {
      return _currentUser = const SessionUser(
        id: 'admin-1',
        email: 'admin@renierexpress.local',
        fullName: 'Admin User',
        role: UserRole.admin,
        registrationStatus: RegistrationStatus.approved,
        isActive: true,
      );
    }

    if (email == 'rider@renierexpress.local' && password == 'rider123') {
      return _currentUser = const SessionUser(
        id: 'rider-1',
        email: 'rider@renierexpress.local',
        fullName: 'Rider User',
        role: UserRole.rider,
        registrationStatus: RegistrationStatus.approved,
        isActive: true,
      );
    }

    if (email == 'member@renierexpress.local' && password == 'member123') {
      return _currentUser = const SessionUser(
        id: 'member-1',
        email: 'member@renierexpress.local',
        fullName: 'Member User',
        role: UserRole.member,
        registrationStatus: RegistrationStatus.approved,
        isActive: true,
      );
    }

    throw Exception('Invalid credentials');
  }

  Future<SessionUser> register(String fullName, String email) async {
    return _currentUser = SessionUser(
      id: 'pending-1',
      email: email,
      fullName: fullName,
      role: UserRole.member,
      registrationStatus: RegistrationStatus.pending,
      isActive: true,
    );
  }

  void logout() {
    _currentUser = null;
  }

  List<BookingSummary> memberBookings() => _memberBookings;

  List<BatchSummary> batches() => _batches;

  List<RouteStop> routeStops() => _routeStops;
}
