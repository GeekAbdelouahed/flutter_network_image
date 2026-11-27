import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_network_image/src/attempt.dart';

/// Decides whether a failed load should be retried.
typedef RetryWhen = bool Function(Attempt attempt);

/// Computes how long to wait before the next attempt.
typedef RetryDelay = Duration Function(Attempt attempt);

/// Ready-made retry policies for [NetworkImageProvider].
///
/// ```dart
/// NetworkImageProvider(
///   url,
///   retryWhen: NetworkImageRetry.defaultWhen,
///   retryDelay: NetworkImageRetry.exponentialBackoff(),
/// )
/// ```
abstract final class NetworkImageRetry {
  /// Default [RetryWhen]: up to 3 attempts, and no retry for errors that will
  /// not go away by themselves (see [isPermanentError]).
  static bool defaultWhen(Attempt attempt) {
    return attempt.counter < 3 && !isPermanentError(attempt.error);
  }

  /// Whether [error] is an HTTP client error that retrying cannot fix
  /// (4xx, except 408 Request Timeout and 429 Too Many Requests).
  static bool isPermanentError(Object? error) {
    final int? status = switch (error) {
      HttpExceptionWithStatus(:final int statusCode) => statusCode,
      NetworkImageLoadException(:final int statusCode) => statusCode,
      _ => null,
    };
    if (status == null) {
      return false;
    }
    return status >= 400 && status < 500 && status != 408 && status != 429;
  }

  /// Returns a [RetryDelay] with exponential backoff:
  /// `initial * factor^(counter - 1)`, capped at [max].
  ///
  /// With [jitter] the delay is randomised between 50% and 100% of that
  /// value, which avoids many clients retrying at the same instant.
  static RetryDelay exponentialBackoff({
    Duration initial = const Duration(seconds: 1),
    Duration max = const Duration(seconds: 30),
    double factor = 2,
    bool jitter = true,
    Random? random,
  }) {
    final Random rng = random ?? Random();
    return (Attempt attempt) {
      final double raw =
          initial.inMilliseconds * pow(factor, attempt.counter - 1).toDouble();
      final double capped = min(raw, max.inMilliseconds.toDouble());
      final double ms = jitter ? capped * (0.5 + rng.nextDouble() / 2) : capped;
      return Duration(milliseconds: ms.round());
    };
  }
}
