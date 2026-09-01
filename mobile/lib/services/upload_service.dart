import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import 'api_client.dart';

class UploadService {
  UploadService(this._apiClient);

  final ApiClient _apiClient;

  Future<String> uploadImage({
    required String accessToken,
    required String bucket,
    required XFile file,
    String? orderId,
    String? stopId,
  }) async {
    final bytes = await file.readAsBytes();
    final response =
        await _apiClient.postMultipart(
              '/upload/image',
              accessToken: accessToken,
              fields: {
                'bucket': bucket,
                if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
                if (stopId != null && stopId.isNotEmpty) 'stopId': stopId,
              },
              file: () => MultipartFile.fromBytes(
                bytes,
                filename: _filename(file.name, fallback: 'pod-photo.jpg'),
                contentType: DioMediaType('image', 'jpeg'),
              ),
            )
            as Map<String, dynamic>;

    return _objectPath(response);
  }

  /// Uploads the ID photo taken during registration, before an account exists.
  ///
  /// The endpoint cannot use the auth guard, so it requires a short-lived
  /// ticket instead — otherwise it is an open write into object storage for
  /// anyone on the internet.
  Future<String> uploadRegistrationDcphId({
    required XFile file,
  }) async {
    final ticketResponse =
        await _apiClient.post('/upload/registration/ticket')
            as Map<String, dynamic>;
    final ticket = ticketResponse['ticket'] as String?;
    if (ticket == null || ticket.isEmpty) {
      throw StateError('Could not start the ID photo upload. Try again.');
    }

    final bytes = await file.readAsBytes();
    final response =
        await _apiClient.postMultipart(
              '/upload/registration/dcph-id',
              accessToken: '',
              fields: const {},
              extraHeaders: {'x-registration-upload-ticket': ticket},
              file: () => MultipartFile.fromBytes(
                bytes,
                filename: _filename(file.name, fallback: 'dcph-id.jpg'),
                contentType: DioMediaType('image', 'jpeg'),
              ),
            )
            as Map<String, dynamic>;

    return _objectPath(response);
  }

  /// Uploads image bytes already held in memory.
  ///
  /// The outbox replays a delivery from bytes it persisted at capture time,
  /// long after the original `XFile` is gone.
  Future<String> uploadImageBytes({
    required String accessToken,
    required String bucket,
    required Uint8List bytes,
    required String filename,
    String? orderId,
    String? stopId,
  }) async {
    final response =
        await _apiClient.postMultipart(
              '/upload/image',
              accessToken: accessToken,
              fields: {
                'bucket': bucket,
                if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
                if (stopId != null && stopId.isNotEmpty) 'stopId': stopId,
              },
              file: () => MultipartFile.fromBytes(
                bytes,
                filename: filename,
                contentType: DioMediaType('image', 'jpeg'),
              ),
            )
            as Map<String, dynamic>;

    return _objectPath(response);
  }

  Future<String> uploadSignature({
    required String accessToken,
    required Uint8List pngBytes,
    String? orderId,
    String? stopId,
  }) async {
    final response =
        await _apiClient.postMultipart(
              '/upload/signature',
              accessToken: accessToken,
              fields: {
                if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
                if (stopId != null && stopId.isNotEmpty) 'stopId': stopId,
              },
              file: () => MultipartFile.fromBytes(
                pngBytes,
                filename: 'signature.png',
                contentType: DioMediaType('image', 'png'),
              ),
            )
            as Map<String, dynamic>;

    return _objectPath(response);
  }

  String _objectPath(Map<String, dynamic> response) {
    final objectPath = response['objectPath'] as String?;
    if (objectPath == null || objectPath.trim().isEmpty) {
      throw Exception('Upload response did not include an object path.');
    }
    return objectPath;
  }

  String _filename(String name, {required String fallback}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return fallback;
    }
    return trimmed.toLowerCase().endsWith('.jpg') ||
            trimmed.toLowerCase().endsWith('.jpeg')
        ? trimmed
        : '$trimmed.jpg';
  }
}
