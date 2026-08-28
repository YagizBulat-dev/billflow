import 'package:flutter/foundation.dart';

/// Build-time configuration for the AI assistant.
///
/// No secret may ever be compiled into the Flutter bundle from source. The
/// OpenRouter API key lives only in the Cloud Functions runtime environment
/// (`OPENROUTER_API_KEY`); the client talks to the authenticated
/// `openRouterProxy` function instead. The `BILLFLOW_AI_PROXY_URL` value is a
/// public HTTPS endpoint (not a secret) and can be overridden per build with
/// `--dart-define=BILLFLOW_AI_PROXY_URL=...`.
abstract final class AiConfig {
  /// Base URL of the deployed Cloud Functions host. Empty only when the
  /// caller explicitly disables the proxy by defining an empty value.
  static const String proxyBaseUrl = String.fromEnvironment(
    'BILLFLOW_AI_PROXY_URL',
    defaultValue: 'https://us-central1-billflow-a2592.cloudfunctions.net',
  );

  /// Development-only fallback used when the proxy is disabled. Never read
  /// from source; must be supplied with
  /// `--dart-define=OPENROUTER_API_KEY=...`.
  static const String openRouterApiKey = String.fromEnvironment(
    'OPENROUTER_API_KEY',
  );

  /// Default model id. This is a public model identifier, not a secret.
  static const String defaultModel = 'deepseek/deepseek-v4-flash-0731';

  /// Whether to use the Firebase Functions emulator for local development.
  /// Can be enabled via `--dart-define=BILLFLOW_USE_EMULATOR=true` or automatically in debug mode.
  static bool get useEmulator {
    const fromDartDefine = bool.fromEnvironment('BILLFLOW_USE_EMULATOR');
    return fromDartDefine || kDebugMode;
  }

  /// The local emulator base URL when [useEmulator] is true.
  static const String emulatorBaseUrl =
      'http://127.0.0.1:5001/billflow-a2592/us-central1';

  static bool get proxyEnabled => proxyBaseUrl.trim().isNotEmpty;

  /// Full OpenAI-compatible base URI for the authenticated proxy.
  ///
  /// The proxy function serves at `/{functionName}/v1/...`, so the client
  /// resolves `/v1/chat/completions` against this root.
  static Uri get proxyBaseUri {
    if (useEmulator) {
      return Uri.parse('$emulatorBaseUrl/openRouterProxy/v1');
    }
    return Uri.parse('${trimTrailingSlash(proxyBaseUrl)}/openRouterProxy/v1');
  }

  /// Returns the effective proxy base URL for logging/debugging.
  static String get effectiveProxyBaseUrl =>
      useEmulator ? emulatorBaseUrl : proxyBaseUrl;

  /// Throws with a clear, actionable message when no AI backend is configured.
  static void ensureConfigured() {
    if (proxyEnabled || openRouterApiKey.trim().isNotEmpty) return;
    throw StateError(
      'AI yapılandırması eksik. `flutter run`a şu tanımlardan birini ekleyin: '
      '--dart-define=BILLFLOW_AI_PROXY_URL='
      'https://us-central1-billflow-a2592.cloudfunctions.net '
      '(önerilen; anahtar Functions tarafında kalır) veya geliştirme için '
      '--dart-define=OPENROUTER_API_KEY=<key> '
      'veya emülatör için --dart-define=BILLFLOW_USE_EMULATOR=true',
    );
  }

  static String trimTrailingSlash(String value) {
    var result = value;
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}

/// Debug-only logging that is stripped from the hot path in release builds.
void aiDebugLog(String message) {
  if (kDebugMode) debugPrint(message);
}
