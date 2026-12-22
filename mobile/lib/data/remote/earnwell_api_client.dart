import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class CloudUserProfile {
  const CloudUserProfile({
    required this.id,
    required this.email,
    this.displayName,
    this.currencyCode = 'PHP',
  });

  final String id;
  final String email;
  final String? displayName;
  final String currencyCode;

  factory CloudUserProfile.fromJson(Map<String, Object?> json) {
    return CloudUserProfile(
      id: (json['id'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      displayName: json['display_name'] as String?,
      currencyCode: (json['currency_code'] as String?) ?? 'PHP',
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'email': email,
        'display_name': displayName,
        'currency_code': currencyCode,
      };
}

class AuthConfigResponse {
  const AuthConfigResponse({
    required this.inviteCodeRequired,
    required this.timezone,
  });

  final bool inviteCodeRequired;
  final String timezone;

  factory AuthConfigResponse.fromJson(Map<String, Object?> json) {
    return AuthConfigResponse(
      inviteCodeRequired: json['invite_code_required'] == true,
      timezone: (json['timezone'] as String?) ?? 'Asia/Manila',
    );
  }
}

class AuthResponse {
  const AuthResponse({
    required this.token,
    required this.user,
  });

  final String token;
  final CloudUserProfile user;

  factory AuthResponse.fromJson(Map<String, Object?> json) {
    final userRaw = json['user'];
    if (userRaw is! Map) {
      throw const FormatException('Missing user object in auth response.');
    }
    return AuthResponse(
      token: (json['token'] as String?) ?? '',
      user: CloudUserProfile.fromJson(userRaw.cast<String, Object?>()),
    );
  }
}

class SyncResponse {
  const SyncResponse({
    required this.serverTime,
    required this.acceptedCounts,
    required this.deltas,
  });

  final String serverTime;
  final Map<String, int> acceptedCounts;
  final Map<String, List<Map<String, Object?>>> deltas;

  factory SyncResponse.fromJson(Map<String, Object?> json) {
    final acceptedRaw = json['accepted_counts'];
    final accepted = <String, int>{};
    if (acceptedRaw is Map) {
      for (final entry in acceptedRaw.entries) {
        accepted[entry.key.toString()] = (entry.value as num?)?.toInt() ?? 0;
      }
    }

    final deltasRaw = json['deltas'];
    final deltas = <String, List<Map<String, Object?>>>{};
    if (deltasRaw is Map) {
      for (final entry in deltasRaw.entries) {
        final rows = <Map<String, Object?>>[];
        if (entry.value is List) {
          for (final item in entry.value as List) {
            if (item is Map) {
              rows.add(item.cast<String, Object?>());
            }
          }
        }
        deltas[entry.key.toString()] = rows;
      }
    }

    return SyncResponse(
      serverTime: (json['server_time'] as String?) ?? '',
      acceptedCounts: accepted,
      deltas: deltas,
    );
  }
}

class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.message,
    this.retryAfterSeconds,
    this.isTransientNetwork = false,
  });

  final int statusCode;
  final String message;
  final int? retryAfterSeconds;
  final bool isTransientNetwork;

  bool get isRetryable =>
      isTransientNetwork || statusCode == 429 || statusCode >= 500;

  @override
  String toString() =>
      isTransientNetwork ? message : 'HTTP $statusCode: $message';
}

/// REST client for the EarnWell Express backend.
///
/// Enforces an `includeAuth` guard on HTTP 401 so failed credential logins
/// never trigger session-revocation sign-out handlers.
class EarnWellApiClient {
  EarnWellApiClient({
    required String baseUrl,
    http.Client? httpClient,
    Duration requestTimeout = const Duration(seconds: 12),
    this.onSessionRevoked,
  })  : _baseUrl = _normalizeBaseUrl(baseUrl),
        _client = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _requestTimeout = requestTimeout;

  String _baseUrl;
  final http.Client _client;
  final bool _ownsClient;
  final Duration _requestTimeout;
  final FutureOr<void> Function(String reason)? onSessionRevoked;

  String get baseUrl => _baseUrl;

  void updateBaseUrl(String newBaseUrl) {
    _baseUrl = _normalizeBaseUrl(newBaseUrl);
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  Future<Map<String, Object?>> getHealth() {
    return _requestJson(
      method: 'GET',
      path: '/api/system/health',
      includeAuth: false,
    );
  }

  Future<AuthConfigResponse> getAuthConfig() async {
    final json = await _requestJson(
      method: 'GET',
      path: '/api/auth/config',
      includeAuth: false,
    );
    return AuthConfigResponse.fromJson(json);
  }

  Future<AuthResponse> register({
    required String email,
    required String password,
    String? displayName,
    String currencyCode = 'PHP',
    String? inviteCode,
  }) async {
    final body = <String, Object?>{
      'email': email.trim().toLowerCase(),
      'password': password,
      'currency_code': currencyCode.trim().toUpperCase(),
      if (displayName != null && displayName.trim().isNotEmpty)
        'display_name': displayName.trim(),
      if (inviteCode != null && inviteCode.trim().isNotEmpty)
        'invite_code': inviteCode.trim(),
    };
    final json = await _requestJson(
      method: 'POST',
      path: '/api/auth/register',
      body: body,
      includeAuth: false,
    );
    return AuthResponse.fromJson(json);
  }

  Future<AuthResponse> login({
    required String email,
    required String password,
  }) async {
    final json = await _requestJson(
      method: 'POST',
      path: '/api/auth/login',
      body: <String, Object?>{
        'email': email.trim().toLowerCase(),
        'password': password,
      },
      includeAuth: false,
    );
    return AuthResponse.fromJson(json);
  }

  Future<CloudUserProfile> getMe({required String token}) async {
    final json = await _requestJson(
      method: 'GET',
      path: '/api/auth/me',
      token: token,
      includeAuth: true,
    );
    final userRaw = json['user'];
    if (userRaw is! Map) {
      throw const FormatException('Missing user object in /api/auth/me response.');
    }
    return CloudUserProfile.fromJson(userRaw.cast<String, Object?>());
  }

  Future<SyncResponse> sync({
    required String token,
    required String? since,
    required Map<String, List<Map<String, Object?>>> changes,
  }) async {
    final json = await _requestJson(
      method: 'POST',
      path: '/api/sync',
      token: token,
      includeAuth: true,
      body: <String, Object?>{
        'since': since,
        'changes': changes,
      },
    );
    return SyncResponse.fromJson(json);
  }

  Future<void> reportTelemetry({
    required String level,
    required String code,
    required String message,
    Map<String, Object?>? metadata,
    String? token,
  }) async {
    await _requestJson(
      method: 'POST',
      path: '/api/telemetry/report',
      token: token,
      includeAuth: false,
      body: <String, Object?>{
        'source': 'mobile',
        'level': level,
        'code': code,
        'message': message,
        if (metadata != null) 'metadata': metadata,
      },
    );
  }

  Future<Map<String, Object?>> _requestJson({
    required String method,
    required String path,
    Map<String, Object?>? body,
    String? token,
    required bool includeAuth,
  }) async {
    if (_baseUrl.isEmpty) {
      throw const ApiException(
        statusCode: 0,
        message: 'Cloud server URL is empty.',
      );
    }

    final uri = Uri.parse('$_baseUrl$path');
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };

    http.Response response;
    try {
      final encodedBody = body != null ? jsonEncode(body) : null;
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: headers)
              .timeout(_requestTimeout);
        case 'POST':
          response = await _client
              .post(uri, headers: headers, body: encodedBody)
              .timeout(_requestTimeout);
        default:
          throw UnsupportedError('Unsupported HTTP method: $method');
      }
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message: 'Request timed out. Check your connection and try again.',
        isTransientNetwork: true,
      );
    } on SocketException catch (err) {
      throw ApiException(
        statusCode: 0,
        message: 'Unable to reach server: ${err.message}',
        isTransientNetwork: true,
      );
    } on http.ClientException catch (err) {
      throw ApiException(
        statusCode: 0,
        message: 'Network error: ${err.message}',
        isTransientNetwork: true,
      );
    }

    Map<String, Object?> parsed = <String, Object?>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          parsed = decoded.cast<String, Object?>();
        }
      } catch (_) {
        // Non-JSON error body handled below via status code fallback.
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return parsed;
    }

    final serverMessage = (parsed['message'] as String?) ??
        (parsed['error'] as String?) ??
        'Request failed with status ${response.statusCode}.';

    if (response.statusCode == 401 && includeAuth) {
      await onSessionRevoked?.call('Session expired. Please sign in again.');
    }

    int? retryAfter;
    final retryHeader = response.headers['retry-after'];
    if (retryHeader != null) {
      retryAfter = int.tryParse(retryHeader.trim());
    }

    throw ApiException(
      statusCode: response.statusCode,
      message: serverMessage,
      retryAfterSeconds: retryAfter,
    );
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
