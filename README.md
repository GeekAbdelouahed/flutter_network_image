# flutter_network_image

flutter_network_image is a flutter package that provides an ImageProvider that automatically retries failed network image loads, ensuring smooth image loading on mobile and web platforms.

## Usage

```dart
Image(
  image: NetworkImageProvider('https://image.com/avatar.png'),
)
```

By default a failed load is retried up to 3 times, except for permanent HTTP errors (4xx other than 408/429).

## Retrying

```dart
NetworkImageProvider(
  url,
  // Decide when to retry. `attempt` has counter, totalDuration, error, stackTrace.
  retryWhen: (Attempt attempt) =>
      attempt.counter < 10 && !NetworkImageRetry.isPermanentError(attempt.error),
  // Exponential backoff with jitter (or use a fixed `retryAfter`).
  retryDelay: NetworkImageRetry.exponentialBackoff(
    initial: const Duration(seconds: 1),
    max: const Duration(seconds: 30),
  ),
)
```

Pass `retryWhen: null` to disable retries.

## Caching

Images are cached on disk via [flutter_cache_manager](https://pub.dev/packages/flutter_cache_manager). To customise it, pass your own cache manager:

```dart
final cacheManager = CacheManager(
  Config('myImages', stalePeriod: const Duration(days: 7), maxNrOfCacheObjects: 100),
);

NetworkImageProvider(
  url,
  httpClient: NetworkImageClient(cacheManager: cacheManager),
);
```

Remove images from the cache:

```dart
await provider.evictFromDisk();              // one image
await const NetworkImageClient().clearCache(); // everything
```

You can also implement `BaseNetworkImageClient` for full control.

## LICENSE

```legal
MIT License

Copyright (c) 2023 Abdelouahed Medjoudja

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
