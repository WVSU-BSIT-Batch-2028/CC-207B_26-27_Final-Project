import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

abstract interface class FirebaseRefreshTokenStore {
  Future<String?> readFirebaseRefreshToken();
  Future<void> writeFirebaseRefreshToken(String value);
  Future<void> clearFirebaseRefreshToken();
}

class FirebaseIdentityFailure implements Exception {
  FirebaseIdentityFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => message;
}

class FirebaseIdentityClient {
  FirebaseIdentityClient({
    required this.apiKey,
    required this.store,
    this.authEmulatorUrl,
    http.Client? client,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _clock = clock ?? DateTime.now {
    if (apiKey.isEmpty) {
      throw ArgumentError.value(
          apiKey, 'apiKey', 'Firebase API key is required.');
    }
    if (authEmulatorUrl != null) {
      final emulator = Uri.parse(authEmulatorUrl!);
      if (emulator.scheme != 'http' ||
          !const ['localhost', '127.0.0.1', '::1'].contains(emulator.host) ||
          emulator.hasQuery ||
          emulator.hasFragment ||
          emulator.userInfo.isNotEmpty) {
        throw ArgumentError.value(authEmulatorUrl, 'authEmulatorUrl',
            'Use a loopback Auth emulator URL.');
      }
    }
  }

  final String apiKey;
  final FirebaseRefreshTokenStore store;
  final String? authEmulatorUrl;
  final http.Client _client;
  final bool _ownsClient;
  final DateTime Function() _clock;
  String? _idToken;
  DateTime? _expiresAt;

  Uri _endpoint(String host, String path) {
    if (authEmulatorUrl != null) {
      final emulatorPath = switch (host) {
        'identitytoolkit.googleapis.com' =>
          '/identitytoolkit.googleapis.com$path',
        'securetoken.googleapis.com' => '/securetoken.googleapis.com$path',
        _ => throw ArgumentError.value(
            host, 'host', 'Unsupported Firebase Auth host.')
      };
      return Uri.parse(authEmulatorUrl!)
          .replace(path: emulatorPath, queryParameters: {'key': apiKey});
    }
    return Uri.https(host, path, {'key': apiKey});
  }

  Future<void> signIn(String email, String password) async {
    final result = await _post(
      _endpoint(
          'identitytoolkit.googleapis.com', '/v1/accounts:signInWithPassword'),
      {
        'email': email.trim(),
        'password': password,
        'returnSecureToken': true,
      },
    );
    final idToken = result['idToken'];
    final refreshToken = result['refreshToken'];
    final expiresIn = int.tryParse('${result['expiresIn']}');
    if (idToken is! String ||
        idToken.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty ||
        expiresIn == null ||
        expiresIn < 1) {
      throw FirebaseIdentityFailure(
          'Firebase returned an invalid sign-in response.');
    }
    await store.writeFirebaseRefreshToken(refreshToken);
    _cacheToken(idToken, expiresIn);
  }

  Future<String> idToken() async {
    if (_idToken != null &&
        _expiresAt != null &&
        _expiresAt!.isAfter(_clock().add(const Duration(seconds: 60)))) {
      return _idToken!;
    }
    final refreshToken = await store.readFirebaseRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      throw FirebaseIdentityFailure('Connect a Firebase owner account first.');
    }
    final response = await _post(
      _endpoint('securetoken.googleapis.com', '/v1/token'),
      {'grant_type': 'refresh_token', 'refresh_token': refreshToken},
    );
    final idToken = response['id_token'];
    final nextRefreshToken = response['refresh_token'];
    final expiresIn = int.tryParse('${response['expires_in']}');
    if (idToken is! String ||
        idToken.isEmpty ||
        nextRefreshToken is! String ||
        nextRefreshToken.isEmpty ||
        expiresIn == null ||
        expiresIn < 1) {
      throw FirebaseIdentityFailure(
          'Firebase returned an invalid token refresh response.');
    }
    await store.writeFirebaseRefreshToken(nextRefreshToken);
    _cacheToken(idToken, expiresIn);
    return idToken;
  }

  void _cacheToken(String token, int expiresIn) {
    _idToken = token;
    _expiresAt = _clock().add(Duration(seconds: expiresIn));
  }

  Future<Map<String, dynamic>> _post(Uri uri, Map<String, Object> body) async {
    final response = await _client
        .post(uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FirebaseIdentityFailure(
          'Firebase returned an unreadable authentication response.',
          statusCode: response.statusCode);
    }
    if (decoded is! Map<String, dynamic>) {
      throw FirebaseIdentityFailure(
          'Firebase returned an invalid authentication response.',
          statusCode: response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 400 || response.statusCode == 401) {
        throw FirebaseIdentityFailure(
            'Firebase sign-in failed. Check the Firebase account credentials and status.',
            statusCode: response.statusCode);
      }
      throw FirebaseIdentityFailure(
          'Firebase authentication is temporarily unavailable.',
          statusCode: response.statusCode);
    }
    return decoded;
  }

  Future<void> clear() async {
    _idToken = null;
    _expiresAt = null;
    await store.clearFirebaseRefreshToken();
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

class FirebaseOwnerFunctionClient {
  FirebaseOwnerFunctionClient({
    required String functionUrl,
    http.Client? client,
  })  : _uri = Uri.parse(functionUrl),
        _client = client ?? http.Client(),
        _ownsClient = client == null {
    final uri = _uri;
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' &&
            !const ['localhost', '127.0.0.1', '::1'].contains(uri.host))) {
      throw ArgumentError.value(
          functionUrl, 'functionUrl', 'Use HTTPS or a loopback emulator URL.');
    }
  }

  final Uri _uri;
  final http.Client _client;
  final bool _ownsClient;

  Future<String> verifyOwner(String idToken) async {
    final response = await _client
        .post(_uri,
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: '{}')
        .timeout(const Duration(seconds: 15));
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FirebaseIdentityFailure(
          'The owner verification service returned an unreadable response.',
          statusCode: response.statusCode);
    }
    if (decoded is! Map<String, dynamic>) {
      throw FirebaseIdentityFailure(
          'The owner verification service returned an invalid response.',
          statusCode: response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['error'];
      throw FirebaseIdentityFailure(
          message is String ? message : 'Firebase owner verification failed.',
          statusCode: response.statusCode);
    }
    if (decoded['ok'] != true ||
        decoded['uid'] is! String ||
        (decoded['uid'] as String).isEmpty) {
      throw FirebaseIdentityFailure(
          'The owner verification service returned an invalid response.');
    }
    return decoded['uid'] as String;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}

class FirebaseReceiptFunctionClient {
  FirebaseReceiptFunctionClient({
    required String functionUrl,
    http.Client? client,
  })  : _uri = Uri.parse(functionUrl),
        _client = client ?? http.Client(),
        _ownsClient = client == null {
    final uri = _uri;
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.scheme != 'https' &&
            !const ['localhost', '127.0.0.1', '::1'].contains(uri.host))) {
      throw ArgumentError.value(
          functionUrl, 'functionUrl', 'Use HTTPS or a loopback emulator URL.');
    }
  }

  final Uri _uri;
  final http.Client _client;
  final bool _ownsClient;

  Future<Map<String, dynamic>> extractReceipt({
    required String idToken,
    required Uint8List image,
    required String mimeType,
  }) async {
    if (image.isEmpty || image.length > 5 * 1024 * 1024) {
      throw ArgumentError.value(
          image.length, 'image', 'Image must be 5 MB or smaller.');
    }
    if (!const ['image/jpeg', 'image/png', 'image/webp'].contains(mimeType)) {
      throw ArgumentError.value(
          mimeType, 'mimeType', 'Use a JPEG, PNG, or WebP image.');
    }
    final response = await _client
        .post(
          _uri,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode({
            'mimeType': mimeType,
            'imageBase64': base64Encode(image),
          }),
        )
        .timeout(const Duration(seconds: 60));
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw FirebaseIdentityFailure(
          'The receipt service returned an unreadable response.',
          statusCode: response.statusCode);
    }
    if (decoded is! Map<String, dynamic>) {
      throw FirebaseIdentityFailure(
          'The receipt service returned an invalid response.',
          statusCode: response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['error'];
      throw FirebaseIdentityFailure(
          message is String ? message : 'Receipt extraction failed.',
          statusCode: response.statusCode);
    }
    final receipt = decoded['receipt'];
    if (decoded['ok'] != true || receipt is! Map<String, dynamic>) {
      throw FirebaseIdentityFailure(
          'The receipt service returned an invalid response.');
    }
    return Map<String, dynamic>.from(receipt);
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
