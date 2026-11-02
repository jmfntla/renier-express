import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

class _Api extends ApiClient {
  final patches = <Map<String, dynamic>>[];

  @override
  Future<dynamic> patch(
    String path, {
    Object? data,
    String? accessToken,
  }) async {
    final payload = Map<String, dynamic>.from(data! as Map);
    patches.add(payload);
    return {
      'id': 'a1',
      'label': payload['label'],
      'formattedAddress': payload['formattedAddress'],
      'latitude': payload['latitude'],
      'longitude': payload['longitude'],
      'personName': payload['personName'],
      'contactNumber': payload['contactNumber'],
      'notes': payload['notes'],
    };
  }
}

SavedAddress _address({String? remarks}) => SavedAddress(
  id: 'a1',
  label: 'Home',
  personName: 'Juan Dela Cruz',
  contactNumber: '09171234567',
  address: '456 Ayala Avenue, Makati',
  lat: 14.56,
  lng: 121.03,
  remarks: remarks,
);

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
  });

  test('clearing a note sends notes: null so the backend clears it', () async {
    final api = _Api();
    final repo = BackendRepository(api);
    await repo.updateSavedAddress(
      't',
      id: 'a1',
      address: _address(),
      isSender: true,
    );
    await repo.updateSavedAddress(
      't',
      id: 'a1',
      address: _address(remarks: '   '),
      isSender: true,
    );
    for (final payload in api.patches) {
      expect(payload.containsKey('notes'), isTrue);
      expect(payload['notes'], isNull);
    }
  });

  test('a note is sent trimmed', () async {
    final api = _Api();
    await BackendRepository(api).updateSavedAddress(
      't',
      id: 'a1',
      address: _address(remarks: ' Green gate '),
      isSender: false,
    );
    expect(api.patches.single['notes'], 'Green gate');
  });
}
