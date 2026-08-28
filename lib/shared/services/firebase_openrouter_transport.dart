import 'dart:async';
import 'dart:convert';

import 'package:agent_harness_models/agent_harness_models.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// Adds provider routing (deep-infra order/quantization) to the OpenAI-compatible
/// request body, matching the behavior the harness used when talking to
/// OpenRouter directly.
final class OpenRouterDeepInfraTransport implements OpenAiHttpTransport {
  OpenRouterDeepInfraTransport() : _delegate = PackageHttpOpenAiTransport();

  final PackageHttpOpenAiTransport _delegate;

  @override
  Future<OpenAiHttpResponse> send(OpenAiHttpRequest request) async {
    final body = request.body;
    if (request.method.toUpperCase() != 'POST' || body == null) {
      return _delegate.send(request);
    }

    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return _delegate.send(request);
      final routed = <String, Object?>{
        ...decoded.map((key, value) => MapEntry(key.toString(), value)),
        'provider': const {
          'order': ['deepinfra'],
          'quantizations': ['fp4'],
          'allow_fallbacks': false,
          'require_parameters': true,
        },
      };
      return _delegate.send(
        OpenAiHttpRequest(
          method: request.method,
          uri: request.uri,
          headers: request.headers,
          body: jsonEncode(routed),
        ),
      );
    } on Object {
      return _delegate.send(request);
    }
  }

  void close() => _delegate.close();
}

/// Wraps an [OpenAiHttpTransport] and adds retry logic with exponential backoff
/// for transient network errors (ClientException, SocketException, HttpException, TimeoutException).
///
/// Does NOT retry on HTTP error responses (4xx/5xx) — those indicate the server
/// responded, so retrying blindly would be incorrect.
final class RetryTransport implements OpenAiHttpTransport {
  RetryTransport(
    this._inner, {
    this.maxRetries = 3,
    this.baseDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 8),
    this.timeout = const Duration(seconds: 30),
  });

  final OpenAiHttpTransport _inner;
  final int maxRetries;
  final Duration baseDelay;
  final Duration maxDelay;
  final Duration timeout;

  bool _isRetryableError(Object error) {
    return error is http.ClientException ||
        error is TimeoutException ||
        error.toString().contains('SocketException') ||
        error.toString().contains('HttpException') ||
        error.toString().contains('Failed to fetch');
  }

  @override
  Future<OpenAiHttpResponse> send(OpenAiHttpRequest request) async {
    var attempt = 0;
    var delay = baseDelay;

    while (true) {
      try {
        final sendFuture = _inner.send(request);
        final response = await sendFuture.timeout(timeout);
        return response;
      } on Object catch (e) {
        if (attempt >= maxRetries || !_isRetryableError(e)) {
          rethrow;
        }

        attempt++;
        await Future<void>.delayed(delay);
        delay = Duration(
          milliseconds: (delay.inMilliseconds * 2).clamp(
            baseDelay.inMilliseconds,
            maxDelay.inMilliseconds,
          ),
        );
      }
    }
  }
}

/// Rewrites every request with a fresh Firebase ID token so the Cloud Function
/// `openRouterProxy` can authenticate the caller and forward to OpenRouter
/// using a server-side key that never appears in the client bundle.
///
/// The request URI already points at the proxy (`…/openRouterProxy/v1/…`), so
/// this transport only swaps the Authorization header. The inner transport is
/// [OpenRouterDeepInfraTransport] wrapped with [RetryTransport], which keeps
/// the deep-infra body routing and adds retry/timeout resilience.
final class FirebaseOpenRouterProxyTransport implements OpenAiHttpTransport {
  FirebaseOpenRouterProxyTransport({required this._idTokenProvider})
    : _inner = RetryTransport(OpenRouterDeepInfraTransport());

  final Future<String> Function() _idTokenProvider;
  final RetryTransport _inner;

  @override
  Future<OpenAiHttpResponse> send(OpenAiHttpRequest request) async {
    final token = await _idTokenProvider();
    final headers = <String, String>{
      ...request.headers,
      // Replaces any caller-supplied Authorization; the proxy verifies this
      // ID token and forwards its own OpenRouter key upstream.
      'Authorization': 'Bearer $token',
    };
    return _inner.send(
      OpenAiHttpRequest(
        method: request.method,
        uri: request.uri,
        headers: headers,
        body: request.body,
      ),
    );
  }
}

/// Resolves the signed-in user's current ID token or throws with a clear,
/// user-facing message when nobody is signed in.
Future<String> firebaseIdTokenForAi() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw StateError(
      'AI asistanı için giriş yapmış olmanız gerekiyor. Lütfen oturum açın.',
    );
  }
  final token = await user.getIdToken();
  if (token == null) {
    throw StateError(
      'Kimlik doğrulama bilgisi alınamadı. Lütfen tekrar giriş yapın.',
    );
  }
  return token;
}
