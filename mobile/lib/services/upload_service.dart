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

  Future<String> uploadRegistrationDcphId({
    required XFile file,
  }) async {
    final bytes = await file.readAsBytes();
    final response =
        await _apiClient.postMultipart(
              '/upload/registration/dcph-id',
              accessToken: '',
              fields: const {},
              file: () => MultipartFile.fromBytes(
                bytes,
                filename: _filename(file.name, fallback: 'dcph-id.jpg'),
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
