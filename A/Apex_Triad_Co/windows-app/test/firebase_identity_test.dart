import 'dart:convert';
import 'dart:typed_data';

import 'package:clinch_owner/data/firebase_identity.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemoryRefreshTokenStore implements FirebaseRefreshTokenStore {
  String? value;

  @override
  Future<String?> readFirebaseRefreshToken() async => value;

  @override
  Future<void> writeFirebaseRefreshToken(String value) async {
    this.value = value;
  }

  @override
  Future<void> clearFirebaseRefreshToken() async {
    value = null;
  }
}

void main() {
  test(
      'signs in, sends the ID token to the owner Function, and stores refresh token',
      () async {
    final store = MemoryRefreshTokenStore();
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('accounts:signInWithPassword')) {
        expect(jsonDecode(request.body), {
          'email': 'owner@example.test',
          'password': 'secret',
          'returnSecureToken': true
        });
        return http.Response(
            jsonEncode({
              'localId': 'firebase-owner-1',
              'idToken': 'owner-id-token',
              'refreshToken': 'owner-refresh-token',
              'expiresIn': '3600'
            }),
            200);
      }
      if (request.url.path.endsWith('/verifyOwnerAccess')) {
        expect(request.headers['authorization'], 'Bearer owner-id-token');
        return http.Response(
            jsonEncode({'ok': true, 'uid': 'firebase-owner-1'}), 200);
      }
      return http.Response('Not found', 404);
    });
    final identity = FirebaseIdentityClient(
        apiKey: 'public-test-key', store: store, client: client);
    final function = FirebaseOwnerFunctionClient(
        functionUrl:
            'http://127.0.0.1:5001/clinch-demo/asia-southeast1/verifyOwnerAccess',
        client: client);

    await identity.signIn(' owner@example.test ', 'secret');
    final uid = await function.verifyOwner(await identity.idToken());

    expect(uid, 'firebase-owner-1');
    expect(store.value, 'owner-refresh-token');
    expect(requests, hasLength(2));
  });

  test('refreshes a saved ID token and rotates the refresh token', () async {
    final store = MemoryRefreshTokenStore()..value = 'old-refresh-token';
    final client = MockClient((request) async {
      expect(request.url.path, '/securetoken.googleapis.com/v1/token');
      expect(jsonDecode(request.body), {
        'grant_type': 'refresh_token',
        'refresh_token': 'old-refresh-token'
      });
      return http.Response(
          jsonEncode({
            'id_token': 'refreshed-id-token',
            'refresh_token': 'rotated-refresh-token',
            'expires_in': '3600'
          }),
          200);
    });
    final identity = FirebaseIdentityClient(
        apiKey: 'public-test-key',
        store: store,
        client: client,
        authEmulatorUrl: 'http://127.0.0.1:9099');

    expect(await identity.idToken(), 'refreshed-id-token');
    expect(store.value, 'rotated-refresh-token');
    expect(await identity.idToken(), 'refreshed-id-token');
  });

  test(
      'surfaces a non-owner response and rejects insecure remote Function URLs',
      () async {
    final function = FirebaseOwnerFunctionClient(
        functionUrl: 'http://127.0.0.1:5001/verifyOwnerAccess',
        client: MockClient((_) async => http.Response(
            jsonEncode({'error': 'Owner access is required.'}), 403)));

    await expectLater(
        function.verifyOwner('customer-token'),
        throwsA(isA<FirebaseIdentityFailure>()
            .having((error) => error.statusCode, 'statusCode', 403)));
    expect(
        () => FirebaseOwnerFunctionClient(
            functionUrl: 'http://example.test/verifyOwnerAccess'),
        throwsArgumentError);
  });

  test('sends receipt images to the configured owner Function', () async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      expect(request.url.path,
          '/clinch-demo/asia-southeast1/extractPurchaseReceipt');
      expect(request.headers['authorization'], 'Bearer owner-id-token');
      expect(jsonDecode(request.body), {
        'mimeType': 'image/png',
        'imageBase64': base64Encode(Uint8List.fromList([1, 2, 3]))
      });
      return http.Response(
          jsonEncode({
            'ok': true,
            'receipt': {
              'merchant': 'Cafe',
              'date': '2026-11-30',
              'currency': 'PHP',
              'subtotal': '100.00',
              'tax': '12.00',
              'total': '112.00',
              'lineItems': <dynamic>[]
            }
          }),
          200);
    });
    final function = FirebaseReceiptFunctionClient(
        functionUrl:
            'http://127.0.0.1:5001/clinch-demo/asia-southeast1/extractPurchaseReceipt',
        client: client);
    final result = await function.extractReceipt(
        idToken: 'owner-id-token',
        image: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/png');

    expect(result['merchant'], 'Cafe');
    expect(requests, hasLength(1));
  });
}
