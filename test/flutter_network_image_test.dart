import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_network_image/flutter_network_image.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _FlakyClient extends BaseNetworkImageClient {
  _FlakyClient(this.failures);
  final int failures;
  int calls = 0;

  @override
  Future<Uint8List> load(
    String url, {
    Map<String, String>? headers,
    int? maxWidth,
    int? maxHeight,
    required StreamController<ImageChunkEvent> chunkEvents,
  }) async {
    calls++;
    if (calls <= failures) {
      throw Exception('fail');
    }
    return _png;
  }
}

void main() {
  testWidgets('retries failed loads until success', (tester) async {
    final _FlakyClient client = _FlakyClient(2);
    final NetworkImageProvider provider = NetworkImageProvider(
      'https://example.com/a.png',
      retryAfter: Duration.zero,
      retryWhen: (Attempt a) => a.counter < 5,
      httpClient: client,
    );

    await tester.runAsync(() {
      final Completer<void> done = Completer<void>();
      provider.resolve(ImageConfiguration.empty).addListener(
            ImageStreamListener(
              (_, __) => done.complete(),
              onError: (e, _) => done.completeError(e),
            ),
          );
      return done.future.timeout(const Duration(seconds: 5));
    });
    expect(client.calls, 3);
  });

  testWidgets('stops retrying when retryWhen returns false', (tester) async {
    final _FlakyClient client = _FlakyClient(100);
    final NetworkImageProvider provider = NetworkImageProvider(
      'https://example.com/b.png',
      retryAfter: Duration.zero,
      retryWhen: (Attempt a) => a.counter < 3,
      httpClient: client,
    );

    await tester.runAsync(() {
      final Completer<Object> failed = Completer<Object>();
      provider.resolve(ImageConfiguration.empty).addListener(
            ImageStreamListener(
              (_, __) {},
              onError: (e, _) => failed.complete(e),
            ),
          );
      return failed.future.timeout(const Duration(seconds: 5));
    });
    expect(client.calls, 3);
  });

  test('equality accounts for headers and size', () {
    const NetworkImageProvider a = NetworkImageProvider('u', maxWidth: 1);
    const NetworkImageProvider b = NetworkImageProvider('u', maxWidth: 2);
    expect(a == b, isFalse);
    expect(
      NetworkImageProvider('u', headers: const {'a': 'b'}) ==
          NetworkImageProvider('u', headers: const {'a': 'b'}),
      isTrue,
    );
  });
}
