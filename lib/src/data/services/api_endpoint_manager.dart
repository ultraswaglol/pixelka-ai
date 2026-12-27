import 'dart:async';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Manages automatic failover between the primary backend (prochain.duckdns.org)
/// and the cloud-only Romanian VPS fallback (developer-prochain.duckdns.org).
class ApiEndpointManager {
  ApiEndpointManager._();
  static final ApiEndpointManager instance = ApiEndpointManager._();

  static const Duration fallbackCooldown = Duration(minutes: 3);
  static const Duration _probeTimeout = Duration(seconds: 4);

  /// Observable flag indicating whether requests are currently routed to fallback.
  final ValueNotifier<bool> isUsingFallback = ValueNotifier<bool>(false);

  DateTime? _fallbackUntil;
  Future<bool>? _inflightPrimaryProbe;

  String get primaryBaseUrl => AppConfig.apiBaseUrl;
  String? get fallbackBaseUrl => AppConfig.fallbackBaseUrlIfDistinct;

  bool get _inFallbackWindow {
    final until = _fallbackUntil;
    if (until == null) return false;
    return DateTime.now().isBefore(until);
  }

  /// Maps a URI built against [primaryBaseUrl] to [targetBaseUrl],
  /// preserving path suffix and query parameters.
  Uri? mapUriToBase(Uri originalUri, String targetBaseUrl) {
    final primaryStr = primaryBaseUrl;
    final originalStr = originalUri.toString();
    if (originalStr.startsWith(primaryStr)) {
      final suffix = originalStr.substring(primaryStr.length);
      return Uri.parse('$targetBaseUrl$suffix');
    }

    // Fallback path extraction for custom URLs containing /api/v1/...
    final apiIdx = originalUri.path.indexOf('/api/v1/');
    if (apiIdx >= 0) {
      final suffix = originalUri.path.substring(apiIdx);
      final baseUri = Uri.parse(targetBaseUrl);
      final normalizedBasePath = baseUri.path.endsWith('/')
          ? baseUri.path.substring(0, baseUri.path.length - 1)
          : baseUri.path;
      return baseUri.replace(
        path: '$normalizedBasePath$suffix',
        query: originalUri.hasQuery ? originalUri.query : null,
      );
    }
    return null;
  }

  Uri? toFallbackUri(Uri primaryUri) {
    final fb = fallbackBaseUrl;
    if (fb == null) return null;
    return mapUriToBase(primaryUri, fb);
  }

  /// Returns the currently active URI (fallback if in failover window, else primary).
  Uri activeUri(Uri primaryUri) {
    if (_inFallbackWindow) {
      return toFallbackUri(primaryUri) ?? primaryUri;
    }
    return primaryUri;
  }

  bool isFailoverStatusCode(int statusCode, Map<String, String> headers) {
    if (statusCode == 502 ||
        statusCode == 504 ||
        (statusCode >= 520 && statusCode <= 526)) {
      return true;
    }
    if (statusCode == 503) {
      final degraded = _headerCI(headers, 'x-pixelka-degraded');
      final mode = _headerCI(headers, 'x-pixelka-mode');
      // Never fail over on intentional degraded-mode responses from fallback itself
      if (degraded == '1' || mode == 'fallback') {
        return false;
      }
      return true;
    }
    return false;
  }

  String? _headerCI(Map<String, String> headers, String key) {
    final lower = key.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value.trim().toLowerCase();
      }
    }
    return null;
  }

  void _enterFallback(String reason) {
    _fallbackUntil = DateTime.now().add(fallbackCooldown);
    if (!isUsingFallback.value) {
      debugPrint('ApiEndpointManager: Switching to fallback VPS ($reason)');
      isUsingFallback.value = true;
    }
  }

  void _markPrimaryHealthy() {
    _fallbackUntil = null;
    if (isUsingFallback.value) {
      debugPrint('ApiEndpointManager: Primary backend recovered');
      isUsingFallback.value = false;
    }
  }

  void _syncModeFromHeaders(Map<String, String> headers, {required bool wasFallback}) {
    final mode = _headerCI(headers, 'x-pixelka-mode');
    if (mode == 'fallback' || wasFallback) {
      if (!isUsingFallback.value) {
        isUsingFallback.value = true;
      }
    } else if (mode == 'primary' || !wasFallback) {
      _markPrimaryHealthy();
    }
  }

  /// Non-blocking health check to restore primary as soon as it comes back online.
  Future<bool> probePrimaryHealth() {
    if (_inflightPrimaryProbe != null) return _inflightPrimaryProbe!;
    final future = _doProbePrimary();
    _inflightPrimaryProbe = future;
    future.whenComplete(() {
      if (_inflightPrimaryProbe == future) {
        _inflightPrimaryProbe = null;
      }
    });
    return future;
  }

  Future<bool> _doProbePrimary() async {
    try {
      final healthUri = Uri.parse('$primaryBaseUrl/health');
      final resp = await http.get(healthUri).timeout(_probeTimeout);
      if (resp.statusCode == 200) {
        _markPrimaryHealthy();
        return true;
      }
    } catch (_) {}
    _fallbackUntil = DateTime.now().add(fallbackCooldown);
    return false;
  }

  /// Executes a standard HTTP call with automatic failover from primary to fallback.
  Future<http.Response> runHttp(
    Future<http.Response> Function(Uri uri) execute,
    Uri primaryUri, {
    Duration primaryTimeout = const Duration(seconds: 12),
    Duration fallbackTimeout = const Duration(seconds: 25),
  }) async {
    final fbUri = toFallbackUri(primaryUri);
    if (fbUri == null) {
      return execute(primaryUri).timeout(primaryTimeout);
    }

    // If we are inside the fallback cooldown window, go directly to fallback
    // so the user doesn't wait 12s on a dead primary for every single tap.
    if (_inFallbackWindow) {
      try {
        final fbResp = await execute(fbUri).timeout(fallbackTimeout);
        _syncModeFromHeaders(fbResp.headers, wasFallback: true);
        return fbResp;
      } catch (fbErr) {
        debugPrint('ApiEndpointManager: Fallback HTTP error ($fbErr), trying primary');
        final primResp = await execute(primaryUri).timeout(primaryTimeout);
        if (!isFailoverStatusCode(primResp.statusCode, primResp.headers)) {
          _markPrimaryHealthy();
        }
        return primResp;
      }
    }

    // Cooldown elapsed while previously on fallback: probe primary lazily in background,
    // or just try primary directly with a crisp timeout.
    try {
      final resp = await execute(primaryUri).timeout(primaryTimeout);
      if (isFailoverStatusCode(resp.statusCode, resp.headers)) {
        _enterFallback('HTTP ${resp.statusCode}');
        final fbResp = await execute(fbUri).timeout(fallbackTimeout);
        _syncModeFromHeaders(fbResp.headers, wasFallback: true);
        return fbResp;
      }
      _syncModeFromHeaders(resp.headers, wasFallback: false);
      return resp;
    } catch (e) {
      _enterFallback(e.runtimeType.toString());
      final fbResp = await execute(fbUri).timeout(fallbackTimeout);
      _syncModeFromHeaders(fbResp.headers, wasFallback: true);
      return fbResp;
    }
  }

  /// Executes a streaming/multipart HTTP request with automatic failover.
  /// [buildRequest] is called to create a fresh request per attempt.
  Future<http.StreamedResponse> sendStream(
    Future<http.BaseRequest> Function(Uri uri) buildRequest,
    Uri primaryUri,
    http.Client client, {
    Duration primaryConnectTimeout = const Duration(seconds: 12),
    Duration fallbackConnectTimeout = const Duration(seconds: 180),
  }) async {
    final fbUri = toFallbackUri(primaryUri);
    if (fbUri == null) {
      final req = await buildRequest(primaryUri);
      return client.send(req).timeout(fallbackConnectTimeout);
    }

    if (_inFallbackWindow) {
      try {
        final fbReq = await buildRequest(fbUri);
        final fbResp = await client.send(fbReq).timeout(fallbackConnectTimeout);
        _syncModeFromHeaders(fbResp.headers, wasFallback: true);
        return fbResp;
      } catch (fbErr) {
        debugPrint('ApiEndpointManager: Fallback stream error ($fbErr), trying primary');
        final req = await buildRequest(primaryUri);
        final resp = await client.send(req).timeout(primaryConnectTimeout);
        if (!isFailoverStatusCode(resp.statusCode, resp.headers)) {
          _markPrimaryHealthy();
        }
        return resp;
      }
    }

    try {
      final req = await buildRequest(primaryUri);
      final resp = await client.send(req).timeout(primaryConnectTimeout);
      if (isFailoverStatusCode(resp.statusCode, resp.headers)) {
        await resp.stream.drain<void>().catchError((_) {});
        _enterFallback('HTTP ${resp.statusCode}');
        final fbReq = await buildRequest(fbUri);
        final fbResp = await client.send(fbReq).timeout(fallbackConnectTimeout);
        _syncModeFromHeaders(fbResp.headers, wasFallback: true);
        return fbResp;
      }
      _syncModeFromHeaders(resp.headers, wasFallback: false);
      return resp;
    } catch (e) {
      _enterFallback(e.runtimeType.toString());
      final fbReq = await buildRequest(fbUri);
      final fbResp = await client.send(fbReq).timeout(fallbackConnectTimeout);
      _syncModeFromHeaders(fbResp.headers, wasFallback: true);
      return fbResp;
    }
  }
}
