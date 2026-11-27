/// Describes a failed attempt to load an image.
///
/// Passed to [RetryWhen] and [RetryDelay] so callers can decide whether, and
/// when, to try again.
class Attempt {
  const Attempt({
    required this.totalDuration,
    required this.counter,
    this.error,
    this.stackTrace,
  });

  /// The total duration spent trying to load the image, including all delays
  /// between attempts.
  final Duration totalDuration;

  /// The number of attempts made so far (starts at 1).
  final int counter;

  /// The error that made this attempt fail, if known.
  final Object? error;

  /// The stack trace of [error], if known.
  final StackTrace? stackTrace;

  @override
  String toString() {
    return '"totalDuration": $totalDuration, "counter": $counter, '
        '"error": $error';
  }
}
