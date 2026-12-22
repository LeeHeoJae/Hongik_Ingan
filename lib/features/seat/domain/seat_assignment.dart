enum SeatAssignmentStatus { assigned, unassigned }

enum SeatUnassignedReason { none, expired, returnedDetected, dismissedByUser }

class SeatAssignmentRecord {
  const SeatAssignmentRecord({
    required this.roomName,
    required this.seatNumber,
    required this.checkInAt,
    required this.checkOutAt,
    this.serverUrl,
    this.roomNo,
  });

  final String roomName;
  final String seatNumber;
  final DateTime checkInAt;
  final DateTime checkOutAt;
  final String? serverUrl;
  final String? roomNo;

  String get assignmentKey =>
      '$roomName|$seatNumber|${checkInAt.toIso8601String()}|${checkOutAt.toIso8601String()}';

  SeatAssignmentRecord copyWithRoomMatch({String? serverUrl, String? roomNo}) {
    return SeatAssignmentRecord(
      roomName: roomName,
      seatNumber: seatNumber,
      checkInAt: checkInAt,
      checkOutAt: checkOutAt,
      serverUrl: serverUrl ?? this.serverUrl,
      roomNo: roomNo ?? this.roomNo,
    );
  }
}

class SeatAssignment {
  const SeatAssignment({
    required this.status,
    required this.fetchedAt,
    this.current,
    this.lastRecord,
    this.unassignedReason = SeatUnassignedReason.none,
  });

  const SeatAssignment.unassigned({
    required this.fetchedAt,
    this.lastRecord,
    this.unassignedReason = SeatUnassignedReason.none,
  }) : status = SeatAssignmentStatus.unassigned,
       current = null;

  final SeatAssignmentStatus status;
  final SeatAssignmentRecord? current;
  final SeatAssignmentRecord? lastRecord;
  final SeatUnassignedReason unassignedReason;
  final DateTime fetchedAt;

  bool get isAssigned =>
      status == SeatAssignmentStatus.assigned && current != null;
}

enum SeatAssignmentFailureKind {
  credentialsRequired,
  authRejected,
  networkError,
  parseError,
}

class SeatAssignmentException implements Exception {
  const SeatAssignmentException({
    required this.kind,
    required this.message,
    this.debugDetail,
  });

  final SeatAssignmentFailureKind kind;
  final String message;
  final String? debugDetail;

  bool get canRetry => kind != SeatAssignmentFailureKind.credentialsRequired;

  @override
  String toString() => message;
}
