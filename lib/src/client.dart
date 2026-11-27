import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

abstract class BaseNetworkImageClient {
  const BaseNetworkImageClient();

  /// Removes the cached image for [url] (and its resized variant for
  /// [maxWidth]/[maxHeight]), if the client caches. No-op by default.
  Future<void> evict(String url, {int? maxWidth, int? maxHeight}) async {}

  /// Removes every cached image, if the client caches. No-op by default.
  Future<void> clearCache() async {}

  Future<Uint8List> load(
    String url, {
    Map<String, String>? headers,
    int? maxWidth,
    int? maxHeight,
    required StreamController<ImageChunkEvent> chunkEvents,
  });
}

/// Thrown when the cache manager finishes without producing a file or an
/// error.
class NetworkImageEmptyResponseException implements Exception {
  const NetworkImageEmptyResponseException(this.url);

  final String url;

  @override
  String toString() => 'NetworkImageEmptyResponseException: no image data '
      'was returned for "$url"';
}

/// Default client. Downloads images through a [BaseCacheManager] so that
/// they are cached on disk and re-used on subsequent loads.
class NetworkImageClient implements BaseNetworkImageClient {
  /// Creates a client.
  ///
  /// [cacheManager] lets you customize caching (stale period, max number of
  /// objects, cache directory...). Defaults to [DefaultCacheManager].
  ///
  /// [maxWidth]/[maxHeight] resizing is only applied when the cache manager
  /// mixes in [ImageCacheManager] (as [DefaultCacheManager] does).
  const NetworkImageClient({
    this.cacheManager,
  });

  final BaseCacheManager? cacheManager;

  @override
  Future<Uint8List> load(
    String url, {
    Map<String, String>? headers,
    int? maxWidth,
    int? maxHeight,
    required StreamController<ImageChunkEvent> chunkEvents,
  }) async {
    final BaseCacheManager manager = cacheManager ?? DefaultCacheManager();

    final Stream<FileResponse> streamResponse = manager is ImageCacheManager
        ? manager.getImageFile(
            url,
            key: url,
            headers: headers,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            withProgress: true,
          )
        : manager.getFileStream(
            url,
            key: url,
            headers: headers,
            withProgress: true,
          );

    await for (final FileResponse response in streamResponse) {
      if (response is DownloadProgress) {
        if (!chunkEvents.isClosed) {
          chunkEvents.add(
            ImageChunkEvent(
              cumulativeBytesLoaded: response.downloaded,
              expectedTotalBytes: response.totalSize,
            ),
          );
        }
      } else if (response is FileInfo) {
        return response.file.readAsBytes();
      }
    }
    throw NetworkImageEmptyResponseException(url);
  }

  @override
  Future<void> evict(String url, {int? maxWidth, int? maxHeight}) async {
    final BaseCacheManager manager = cacheManager ?? DefaultCacheManager();
    await manager.removeFile(url);
    if (maxWidth != null || maxHeight != null) {
      // Same key format as ImageCacheManager.getImageFile.
      final String resizedKey = 'resized'
          '${maxWidth != null ? '_w$maxWidth' : ''}'
          '${maxHeight != null ? '_h$maxHeight' : ''}'
          '_$url';
      await manager.removeFile(resizedKey);
    }
  }

  @override
  Future<void> clearCache() {
    return (cacheManager ?? DefaultCacheManager()).emptyCache();
  }
}
