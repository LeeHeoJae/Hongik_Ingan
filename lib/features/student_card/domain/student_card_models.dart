class StudentCardQr {
  const StudentCardQr({
    required this.payload,
    required this.issuedAt,
    required this.expiresAt,
    required this.validFor,
  });

  final String payload;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final Duration validFor;

  int remainingSecondsAt(DateTime now) {
    final remainingMs = expiresAt.difference(now).inMilliseconds;
    if (remainingMs <= 0) return 0;
    final maxSeconds = validFor.inSeconds;
    final seconds = (remainingMs / 1000).ceil();
    if (maxSeconds <= 0) return 0;
    return seconds.clamp(0, maxSeconds);
  }
}

enum StudentCardFailureKind {
  credentialsRequired,
  authenticationFailed,
  networkError,
  protocolError,
}

class StudentCardFailure implements Exception {
  const StudentCardFailure({required this.kind, required this.message});

  final StudentCardFailureKind kind;
  final String message;

  bool get canRetry => kind != StudentCardFailureKind.credentialsRequired;

  @override
  String toString() => message;
}
