// Firestore rules tests run against a live emulator over its REST API.
//
// They require the emulators to be running (`firebase emulators:start`):
//   - Firestore on 127.0.0.1:8080 (rules under test)
//   - Auth on 127.0.0.1:9099 (issues real id tokens the rules evaluate)
//
// If the emulator is not reachable the whole group is skipped, so the suite
// stays green on machines without one. Everything that does not need a
// backend is covered by the model and widget tests.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

const _projectId = String.fromEnvironment(
  'FIREBASE_PROJECT',
  defaultValue: 'billflow-a2592',
);
const _firestoreHost = String.fromEnvironment(
  'FIRESTORE_EMULATOR_HOST',
  defaultValue: '127.0.0.1:8080',
);
const _authHost = String.fromEnvironment(
  'AUTH_EMULATOR_HOST',
  defaultValue: '127.0.0.1:9099',
);

final _docsBase = Uri.parse(
  'http://$_firestoreHost/v1/projects/$_projectId/databases/(default)/documents',
);

/// Builds Firestore wire-format fields from Dart values.
Map<String, Object?> _fields({
  bool addCreatedAt = true,
  Map<String, Object?> values = const {},
}) {
  final out = <String, Object?>{};
  for (final entry in values.entries) {
    final value = entry.value;
    out[entry.key] = switch (value) {
      bool() => {'booleanValue': value},
      num() => {'doubleValue': value.toDouble()},
      String() => {'stringValue': value},
      Map<String, Object?>() => {
        'mapValue': {'fields': _fields(addCreatedAt: false, values: value)},
      },
      null => {'nullValue': null},
      _ => throw ArgumentError('unmapped test value for ${entry.key}'),
    };
  }
  if (addCreatedAt) {
    out['createdAt'] = {'timestampValue': '2026-08-12T00:00:00.000Z'};
  }
  return out;
}

class _EmulatorClient {
  _EmulatorClient(this._token);

  final String? _token;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  Future<http.Response> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final uri = Uri.parse('$_docsBase$path');
    final headers = _headers;
    return switch (method) {
      'GET' => await http.get(uri, headers: headers),
      'POST' => await http.post(
        uri,
        headers: headers,
        body: body is String ? body : jsonEncode(body),
      ),
      'PATCH' => await http.patch(
        uri,
        headers: headers,
        body: body is String ? body : jsonEncode(body),
      ),
      'DELETE' => await http.delete(uri, headers: headers),
      _ => throw ArgumentError('unsupported method $method'),
    };
  }

  Future<int> status(String method, String path, [Object? body]) async {
    final response = await _send(method, path, body);
    return response.statusCode;
  }

  /// POSTs a document and returns its id (parsed from the response).
  Future<String> postId(String path, Object body) async {
    final response = await _send('POST', path, body);
    expect(
      response.statusCode,
      200,
      reason: 'POST $path failed: ${response.body}',
    );
    final name =
        (jsonDecode(response.body) as Map<String, dynamic>)['name'] as String;
    return name.split('/').last;
  }
}

/// Signs up a fresh user via the Auth emulator and returns its uid + id token.
Future<({String uid, String token})> _signUp() async {
  final uri = Uri.parse(
    'http://$_authHost/identitytoolkit.googleapis.com/v1/accounts:signUp?key=test-key',
  );
  final now = DateTime.now().microsecondsSinceEpoch;
  final response = await http.post(
    uri,
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({
      'email': 'rules_$now@test.com',
      'password': 'secret123',
      'returnSecureToken': true,
    }),
  );
  expect(
    response.statusCode,
    200,
    reason: 'auth emulator signUp: ${response.body}',
  );
  final body = jsonDecode(response.body) as Map<String, dynamic>;
  return (uid: body['localId'] as String, token: body['idToken'] as String);
}

Future<void> main() async {
  // Availability must be known before the group is registered (setUpAll runs
  // too late to drive the group's `skip` flag).
  final emulatorAvailable = await _emulatorReachable();

  group(
    'firestore.rules',
    () {
      test('accounts and integrations are readable by their owner', () async {
        final user = await _signUp();
        final client = _EmulatorClient(user.token);
        expect(await client.status('GET', '/users/${user.uid}/accounts'), 200);
        expect(
          await client.status('GET', '/users/${user.uid}/integrations'),
          200,
        );
      });

      test('anonymous reads are denied', () async {
        final client = _EmulatorClient(null);
        expect(await client.status('GET', '/users/me/accounts'), 403);
        expect(await client.status('GET', '/users/me/integrations'), 403);
      });

      test('users cannot read or write another user\'s collections', () async {
        final userA = await _signUp();
        final userB = await _signUp();
        final clientA = _EmulatorClient(userA.token);
        final clientB = _EmulatorClient(userB.token);

        expect(
          await clientB.status('GET', '/users/${userA.uid}/accounts'),
          403,
        );

        final forged = await clientA.status(
          'POST',
          '/users/${userA.uid}/accounts',
          {
            'fields': _fields(
              values: {
                'userId': userB.uid,
                'name': 'x',
                'bank': 'x',
                'balance': 1,
                'isConnected': true,
                'type': 'checking',
              },
            ),
          },
        );
        expect(forged, 403, reason: 'forged ownership must be rejected');
      });

      test(
        'account create is validated (type, blank name, balance, createdAt)',
        () async {
          final user = await _signUp();
          final uid = user.uid;
          final client = _EmulatorClient(user.token);
          final ok = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'Vadesiz',
                'bank': 'Garanti BBVA',
                'balance': 12.5,
                'isConnected': true,
                'type': 'checking',
              },
            ),
          };

          expect(await client.status('POST', '/users/$uid/accounts', ok), 200);

          final badType = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'x',
                'bank': 'x',
                'balance': 1,
                'isConnected': true,
                'type': 'savingsx',
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/accounts', badType),
            403,
          );

          final blankName = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': '',
                'bank': 'x',
                'balance': 1,
                'isConnected': true,
                'type': 'checking',
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/accounts', blankName),
            403,
          );

          final noCreatedAt = {
            'fields': _fields(
              addCreatedAt: false,
              values: {
                'userId': uid,
                'name': 'x',
                'bank': 'x',
                'balance': 1,
                'isConnected': true,
                'type': 'checking',
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/accounts', noCreatedAt),
            403,
          );
        },
      );

      test(
        'account update validates present fields and keeps ownership',
        () async {
          final user = await _signUp();
          final uid = user.uid;
          final client = _EmulatorClient(user.token);
          final id = await client.postId('/users/$uid/accounts', {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'Vadesiz',
                'bank': 'Garanti BBVA',
                'balance': 12.5,
                'isConnected': true,
                'type': 'checking',
              },
            ),
          });
          final path = '/users/$uid/accounts/$id';

          expect(
            await client.status('PATCH', path, {
              'fields': {
                'isConnected': {'booleanValue': false},
              },
            }),
            200,
          );
          expect(
            await client.status('PATCH', path, {
              'fields': {
                'name': {'stringValue': ''},
              },
            }),
            403,
          );
          expect(
            await client.status('PATCH', path, {
              'fields': {
                'userId': {'stringValue': 'someone-else'},
              },
            }),
            403,
          );
        },
      );

      test(
        'integration create is validated (type, iconName, config, createdAt)',
        () async {
          final user = await _signUp();
          final uid = user.uid;
          final client = _EmulatorClient(user.token);

          final ok = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'Netflix',
                'type': 'streaming',
                'iconName': 'play',
                'isConnected': false,
                'config': <String, Object?>{},
                'connectedAt': null,
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/integrations', ok),
            200,
          );

          final badIcon = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'x',
                'type': 'streaming',
                'iconName': 'not-an-icon',
                'isConnected': false,
                'config': <String, Object?>{},
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/integrations', badIcon),
            403,
          );

          final badType = {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'x',
                'type': 'weird',
                'iconName': 'plug',
                'isConnected': false,
                'config': <String, Object?>{},
              },
            ),
          };
          expect(
            await client.status('POST', '/users/$uid/integrations', badType),
            403,
          );
        },
      );

      test(
        'setConnected-style partial update and delete are allowed',
        () async {
          final user = await _signUp();
          final uid = user.uid;
          final client = _EmulatorClient(user.token);
          final id = await client.postId('/users/$uid/integrations', {
            'fields': _fields(
              values: {
                'userId': uid,
                'name': 'Akbank',
                'type': 'bank',
                'iconName': 'building',
                'isConnected': false,
                'config': <String, Object?>{},
              },
            ),
          });
          final path = '/users/$uid/integrations/$id';

          // Mimic IntegrationRepository.setConnected().
          expect(
            await client.status('PATCH', path, {
              'fields': {
                'isConnected': {'booleanValue': true},
                'connectedAt': {'timestampValue': '2026-08-12T01:00:00.000Z'},
              },
            }),
            200,
          );

          expect(await client.status('DELETE', path), 200);
        },
      );
    },
    skip: emulatorAvailable
        ? false
        : 'Firestore/Auth emulators are not running',
  );
}

/// Returns true when the Firestore emulator root is reachable, false when a
/// probe fails or this test process forbids the network.
Future<bool> _emulatorReachable() async {
  try {
    final root = await http.get(Uri.parse('http://$_firestoreHost/'));
    return root.statusCode == 200;
  } on Object {
    return false;
  }
}
