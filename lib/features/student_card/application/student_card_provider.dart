import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/heyoung_student_card_client.dart';
import '../data/student_card_device_store.dart';

final studentCardDeviceStoreProvider = Provider<StudentCardDeviceStore>(
  (ref) => StudentCardDeviceStore(),
);

final studentCardClientProvider = Provider<HeyoungStudentCardClient>((ref) {
  final client = HeyoungStudentCardClient(
    deviceStore: ref.watch(studentCardDeviceStoreProvider),
  );
  ref.onDispose(() {
    unawaited(client.resetSession());
  });
  return client;
});
