import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiEndpointManager', () {
    final mgr = ApiEndpointManager.instance;

    test('maps primary API URI to fallback base preserving path and query', () {
      final original = Uri.parse(
        'https://prochain.duckdns.org/pixelka-api/api/v1/lists?list_name=%D0%BF%D0%BE%D0%BA%D1%83%D0%BF%D0%BA%D0%B8',
      );
      final mapped = mgr.mapUriToBase(
        original,
        'https://developer-prochain.duckdns.org/pixelka-api',
      );
      expect(
        mapped.toString(),
        'https://developer-prochain.duckdns.org/pixelka-api/api/v1/lists?list_name=%D0%BF%D0%BE%D0%BA%D1%83%D0%BF%D0%BA%D0%B8',
      );
    });

    test('detects failover status codes accurately', () {
      expect(mgr.isFailoverStatusCode(502, const {}), isTrue);
      expect(mgr.isFailoverStatusCode(504, const {}), isTrue);
      expect(mgr.isFailoverStatusCode(522, const {}), isTrue);
      expect(mgr.isFailoverStatusCode(503, const {}), isTrue);

      // Intentional degraded response from fallback must NOT trigger failover
      expect(
        mgr.isFailoverStatusCode(503, const {'x-pixelka-degraded': '1'}),
        isFalse,
      );
      expect(
        mgr.isFailoverStatusCode(503, const {'X-Pixelka-Mode': 'fallback'}),
        isFalse,
      );

      // Client/application errors must NOT trigger failover
      expect(mgr.isFailoverStatusCode(400, const {}), isFalse);
      expect(mgr.isFailoverStatusCode(401, const {}), isFalse);
      expect(mgr.isFailoverStatusCode(403, const {}), isFalse);
      expect(mgr.isFailoverStatusCode(404, const {}), isFalse);
      expect(mgr.isFailoverStatusCode(429, const {}), isFalse);
      expect(mgr.isFailoverStatusCode(500, const {}), isFalse);
    });
  });
}
