import 'dart:async';
import 'dart:math';

import 'package:file/memory.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_network_image/flutter_network_image.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeManager extends Fake implements BaseCacheManager {
  final List<String> removed = <String>[];
  bool emptied = false;
  Stream<FileResponse> Function()? stream;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) =>
      stream!();

  @override
  Future<void> removeFile(String key) async => removed.add(key);

  @override
  Future<void> emptyCache() async => emptied = true;
}

class _FakeImageManager extends _FakeManager with ImageCacheManager {
  int? gotMaxWidth;

  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) {
    gotMaxWidth = maxWidth;
    return stream!();
  }
}

FileInfo _fileInfo(List<int> bytes) {
  final MemoryFileSystem fs = MemoryFileSystem();
  final file = fs.file('/img.png')..writeAsBytesSync(bytes);
  return FileInfo(file, FileSource.Cache, DateTime(2100), 'u');
}

void main() {
  group('NetworkImageClient', () {
    test('returns bytes and forwards progress', () async {
      final _FakeManager manager = _FakeManager()
        ..stream = () => Stream<FileResponse>.fromIterable(<FileResponse>[
              DownloadProgress('u', 10, 5),
              _fileInfo(<int>[1, 2, 3]),
            ]);
      final StreamController<ImageChunkEvent> events =
          StreamController<ImageChunkEvent>();
      final List<ImageChunkEvent> got = <ImageChunkEvent>[];
      events.stream.listen(got.add);

      final bytes = await NetworkImageClient(cacheManager: manager)
          .load('u', chunkEvents: events);

      await Future<void>.delayed(Duration.zero);
      expect(bytes, <int>[1, 2, 3]);
      expect(got.single.cumulativeBytesLoaded, 5);
      expect(got.single.expectedTotalBytes, 10);
    });

    test('uses getImageFile for image managers', () async {
      final _FakeImageManager manager = _FakeImageManager()
        ..stream = () => Stream<FileResponse>.value(_fileInfo(<int>[1]));
      await NetworkImageClient(cacheManager: manager).load(
        'u',
        maxWidth: 50,
        chunkEvents: StreamController<ImageChunkEvent>(),
      );
      expect(manager.gotMaxWidth, 50);
    });

    test('throws empty response exception when no file is produced', () {
      final _FakeManager manager = _FakeManager()
        ..stream = () => const Stream<FileResponse>.empty();
      expect(
        NetworkImageClient(cacheManager: manager)
            .load('u', chunkEvents: StreamController<ImageChunkEvent>()),
        throwsA(isA<NetworkImageEmptyResponseException>()),
      );
    });

    test('evict removes original and resized keys; clearCache empties',
        () async {
      final _FakeManager manager = _FakeManager();
      final NetworkImageClient client =
          NetworkImageClient(cacheManager: manager);
      await client.evict('u', maxWidth: 10, maxHeight: 20);
      expect(manager.removed, <String>['u', 'resized_w10_h20_u']);
      await client.clearCache();
      expect(manager.emptied, isTrue);
    });
  });

  group('retry helpers', () {
    Attempt attempt(int counter, [Object? error]) => Attempt(
          totalDuration: Duration.zero,
          counter: counter,
          error: error,
        );

    test('defaultWhen caps attempts', () {
      expect(NetworkImageRetry.defaultWhen(attempt(1)), isTrue);
      expect(NetworkImageRetry.defaultWhen(attempt(2)), isTrue);
      expect(NetworkImageRetry.defaultWhen(attempt(3)), isFalse);
    });

    test('defaultWhen skips permanent 4xx errors only', () {
      HttpExceptionWithStatus e(int c) => HttpExceptionWithStatus(c, 'x');
      expect(NetworkImageRetry.defaultWhen(attempt(1, e(404))), isFalse);
      expect(NetworkImageRetry.defaultWhen(attempt(1, e(429))), isTrue);
      expect(NetworkImageRetry.defaultWhen(attempt(1, e(408))), isTrue);
      expect(NetworkImageRetry.defaultWhen(attempt(1, e(503))), isTrue);
    });

    test('exponentialBackoff grows and is capped', () {
      final RetryDelay d = NetworkImageRetry.exponentialBackoff(
        initial: const Duration(seconds: 1),
        max: const Duration(seconds: 5),
        jitter: false,
      );
      expect(d(attempt(1)), const Duration(seconds: 1));
      expect(d(attempt(2)), const Duration(seconds: 2));
      expect(d(attempt(3)), const Duration(seconds: 4));
      expect(d(attempt(4)), const Duration(seconds: 5));
    });

    test('exponentialBackoff jitter stays within 50%-100%', () {
      final RetryDelay d =
          NetworkImageRetry.exponentialBackoff(random: Random(1));
      for (int i = 0; i < 20; i++) {
        final Duration v = d(attempt(1));
        expect(v >= const Duration(milliseconds: 500), isTrue);
        expect(v <= const Duration(seconds: 1), isTrue);
      }
    });
  });
}
