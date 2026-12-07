import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ApiClient {
  static const defaultBaseUrl = 'https://nonluminous-cliffier-leann.ngrok-free.dev/api';
  static const _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const _prefsBaseUrlKey = 'api_base_url';
  static String? _cachedBaseUrl;

  static Future<SharedPreferences> get prefs async => SharedPreferences.getInstance();

  /// Normalizes a user-supplied or environment URL so it always ends with `/api`.
  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = trimmed.contains('ngrok') ? 'https://$trimmed' : 'http://$trimmed';
    }
    if (!trimmed.endsWith('/api')) {
      trimmed = '$trimmed/api';
    }
    return trimmed;
  }

  static List<String> _candidateBaseUrls() {
    final candidates = <String>[];
    if (_envBaseUrl.isNotEmpty) {
      candidates.add(normalizeBaseUrl(_envBaseUrl));
    }
    candidates.add(defaultBaseUrl);
    if (kIsWeb) {
      final origin = Uri.base.origin;
      if (origin.startsWith('http')) {
        candidates.add(normalizeBaseUrl(origin));
      }
      candidates.addAll([
        'http://127.0.0.1:8000/api',
        'http://localhost:8000/api',
      ]);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      candidates.addAll([
        'http://10.0.2.2:8000/api',
        'http://127.0.0.1:8000/api',
        'http://localhost:8000/api',
      ]);
    } else {
      candidates.addAll([
        'http://127.0.0.1:8000/api',
        'http://localhost:8000/api',
        'http://10.0.2.2:8000/api',
      ]);
    }
    return candidates.toSet().toList();
  }

  /// Dynamically resolves the reachable API base URL (saved custom/ngrok URL,
  /// `--dart-define=API_BASE_URL`, web origin, Android emulator `10.0.2.2`, or localhost).
  static Future<String> resolveBaseUrl({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedBaseUrl != null) {
      return _cachedBaseUrl!;
    }

    final preferences = await prefs;
    final saved = preferences.getString(_prefsBaseUrlKey);
    if (saved != null && saved.trim().isNotEmpty) {
      _cachedBaseUrl = normalizeBaseUrl(saved);
      return _cachedBaseUrl!;
    }

    final candidates = _candidateBaseUrls();
    for (final candidate in candidates) {
      try {
        final probe = await http
            .get(
              Uri.parse('$candidate/schema/'),
              headers: const {'ngrok-skip-browser-warning': 'true'},
            )
            .timeout(const Duration(seconds: 2));
        if (probe.statusCode < 500) {
          _cachedBaseUrl = candidate;
          return candidate;
        }
      } catch (_) {
        // Try next candidate.
      }
    }

    _cachedBaseUrl = candidates.first;
    return _cachedBaseUrl!;
  }

  static Future<void> setCustomBaseUrl(String? url) async {
    final preferences = await prefs;
    if (url == null || url.trim().isEmpty) {
      await preferences.remove(_prefsBaseUrlKey);
      _cachedBaseUrl = null;
    } else {
      final normalized = normalizeBaseUrl(url);
      await preferences.setString(_prefsBaseUrlKey, normalized);
      _cachedBaseUrl = normalized;
    }
  }

  static Future<String?> getSavedCustomBaseUrl() async {
    final preferences = await prefs;
    return preferences.getString(_prefsBaseUrlKey);
  }

  static Future<Map<String, String>> headers() async {
    final preferences = await prefs;
    final token = preferences.getString('token');
    return {
      'Content-Type': 'application/json',
      'ngrok-skip-browser-warning': 'true',
      if (token != null) 'Authorization': 'Token $token',
    };
  }

  static Future<http.Response> get(String path) async {
    final baseUrl = await resolveBaseUrl();
    return http.get(Uri.parse('$baseUrl$path'), headers: await headers());
  }

  static Future<http.Response> post(String path, Map<String, dynamic> body) async {
    final baseUrl = await resolveBaseUrl();
    return http.post(
      Uri.parse('$baseUrl$path'),
      headers: await headers(),
      body: jsonEncode(body),
    );
  }

  static String extractErrorMessage(
    int statusCode,
    String body, {
    String fallback = 'Request failed',
  }) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['detail'] != null) return decoded['detail'].toString();
        if (decoded['non_field_errors'] is List && (decoded['non_field_errors'] as List).isNotEmpty) {
          return (decoded['non_field_errors'] as List).first.toString();
        }
        for (final value in decoded.values) {
          if (value is List && value.isNotEmpty) return value.first.toString();
          if (value is String && value.isNotEmpty) return value;
        }
      }
    } catch (_) {}
    return '$fallback (HTTP $statusCode)';
  }
}

String formatDisplayDate(String? raw) {
  if (raw == null || raw.isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return DateFormat('MMM d, y').format(parsed.toLocal());
}

String formatApiDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
