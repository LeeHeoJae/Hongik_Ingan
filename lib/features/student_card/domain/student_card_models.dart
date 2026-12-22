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

class HeyoungPushMessage {
  const HeyoungPushMessage({
    required this.messageId,
    required this.subject,
    required this.body,
    required this.sender,
    required this.senderName,
    required this.sentAtRaw,
  });

  final String messageId;
  final String subject;
  final String body;
  final String sender;
  final String senderName;
  final String sentAtRaw;
}

class StudentCardFailure implements Exception {
  const StudentCardFailure({
    required this.kind,
    required this.message,
    this.debugDetail,
  });

  final StudentCardFailureKind kind;
  final String message;

  /// Non-PII diagnostic summary (service ID, HTTP status, error code, or
  /// DioExceptionType) for troubleshooting requests without logging bodies.
  final String? debugDetail;

  bool get canRetry => kind != StudentCardFailureKind.credentialsRequired;

  @override
  String toString() => message;
}
