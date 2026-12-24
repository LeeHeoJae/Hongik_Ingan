import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../demo/demo_mode.dart';
import '../../demo/demo_student_card_client.dart';
import '../data/heyoung_student_card_client.dart';
import '../data/student_card_device_store.dart';

final studentCardDeviceStoreProvider = Provider<StudentCardDeviceStore>(
  (ref) => StudentCardDeviceStore(),
);

final studentCardClientProvider = Provider<HeyoungStudentCardClient>((ref) {
  final deviceStore = ref.watch(studentCardDeviceStoreProvider);
  final client = ref.watch(demoModeProvider)
      ? DemoStudentCardClient(deviceStore: deviceStore)
      : HeyoungStudentCardClient(deviceStore: deviceStore);
  ref.onDispose(() {
    unawaited(client.resetSession());
  });
  return client;
});
