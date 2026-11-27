import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_network_image/src/attempt.dart';
import 'package:flutter_network_image/src/client.dart';
import 'package:flutter_network_image/src/retry.dart';

class NetworkImageProvider extends ImageProvider<NetworkImageProvider> {
  const NetworkImageProvider(
    this.url, {
    this.scale = 1,
    this.retryAfter = const Duration(seconds: 1),
    this.retryDelay,
    this.retryWhen = NetworkImageRetry.defaultWhen,
    this.headers,
    this.maxWidth,
    this.maxHeight,
    this.httpClient = const NetworkImageClient(),
  });

  /// The URL of the image to be loaded.
  final String url;

  /// The scale factor to be applied to the image. A value of 1.0 represents the original size.
  final double scale;

  /// The fixed duration to wait before retrying a failed image load. Ignored
  /// when [retryDelay] is set.
  final Duration retryAfter;

  /// Computes the wait before each retry, e.g. [NetworkImageRetry.exponentialBackoff].
  final RetryDelay? retryDelay;

  /// Decides whether to retry after a failure. Defaults to
  /// [NetworkImageRetry.defaultWhen] (3 attempts, no retry on permanent 4xx errors).
  /// Pass `null` to never retry.
  final RetryWhen? retryWhen;

  /// Optional headers to be sent with the HTTP request.
  final Map<String, String>? headers;

  /// Optional custom client. Defaults to [NetworkImageClient], which caches
  /// images on disk. Pass `NetworkImageClient(cacheManager: ...)` to customise
  /// caching.
  final BaseNetworkImageClient httpClient;

  /// Optional maximum width the cached image is resized to.
  final int? maxWidth;

  /// Optional maximum height the cached image is resized to.
  final int? maxHeight;

  /// Removes this image from the disk cache (and from Flutter's in-memory
  /// image cache), so the next load downloads it again.
  Future<void> evictFromDisk() async {
    await httpClient.evict(url, maxWidth: maxWidth, maxHeight: maxHeight);
    await evict();
  }

  @override
  Future<NetworkImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<NetworkImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    NetworkImageProvider key,
    ImageDecoderCallback decode,
  ) {
    final StreamController<ImageChunkEvent> chunkEvents =
        StreamController<ImageChunkEvent>();

    return MultiFrameImageStreamCompleter(
      codec: _loadAndRetry(
        key,
        chunkEvents,
        decode,
      ),
      chunkEvents: chunkEvents.stream,
      scale: key.scale,
      debugLabel: key.url,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<NetworkImageProvider>('Image provider', this),
        DiagnosticsProperty<NetworkImageProvider>('Image key', key),
      ],
    );
  }

  Future<ui.Codec> _loadAndRetry(
    NetworkImageProvider key,
    StreamController<ImageChunkEvent> chunkEvents,
    ImageDecoderCallback decode,
  ) async {
    final DateTime startedAt = DateTime.now();
    int attemptsCounter = 1;
    try {
      while (true) {
        try {
          final Uint8List bytes = await key.httpClient.load(
            key.url,
            headers: key.headers,
            maxWidth: key.maxWidth,
            maxHeight: key.maxHeight,
            chunkEvents: chunkEvents,
          );
          final ui.ImmutableBuffer buffer =
              await ui.ImmutableBuffer.fromUint8List(bytes);
          return await decode(buffer);
        } catch (e, stackTrace) {
          final Attempt attempt = Attempt(
            totalDuration: DateTime.now().difference(startedAt),
            counter: attemptsCounter,
            error: e,
            stackTrace: stackTrace,
          );
          if (key.retryWhen?.call(attempt) != true) {
            rethrow;
          }
          attemptsCounter++;
          await Future<void>.delayed(
            key.retryDelay?.call(attempt) ?? key.retryAfter,
          );
        }
      }
    } finally {
      // Closed only once, after all attempts are finished.
      await chunkEvents.close();
    }
  }

  @override
  bool operator ==(Object other) {
    if (other.runtimeType != runtimeType) {
      return false;
    }
    return other is NetworkImageProvider &&
        other.url == url &&
        other.scale == scale &&
        other.maxWidth == maxWidth &&
        other.maxHeight == maxHeight &&
        mapEquals(other.headers, headers);
  }

  @override
  int get hashCode => Object.hash(
        url,
        scale,
        maxWidth,
        maxHeight,
        headers == null
            ? null
            : Object.hashAllUnordered(
                headers!.entries.map((e) => Object.hash(e.key, e.value)),
              ),
      );

  @override
  String toString() =>
      '${objectRuntimeType(this, 'NetworkImageProvider')}("$url", scale: $scale)';
}
