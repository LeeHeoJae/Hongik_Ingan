import 'package:flutter_test/flutter_test.dart';
import 'package:hongik_ingan/core/theme/theme.dart';
import 'package:hongik_ingan/features/update/domain/release_changelog.dart';
import 'package:hongik_ingan/features/update/presentation/whats_new_dialog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('changelogForUpdate skips first install and already seen versions', () {
    expect(
      changelogForUpdate(currentVersion: '1.7.0', lastSeenVersion: null),
      isNull,
    );
    expect(
      changelogForUpdate(currentVersion: '1.7.0', lastSeenVersion: ''),
      isNull,
    );
    expect(
      changelogForUpdate(currentVersion: '1.7.0', lastSeenVersion: '1.7.0'),
      isNull,
    );
    final entry = changelogForUpdate(
      currentVersion: '1.7.0',
      lastSeenVersion: '1.6.0',
    );
    expect(entry, isNotNull);
    expect(entry!.version, '1.7.0');
    expect(entry.items, isNotEmpty);
  });

  testWidgets('WhatsNewDialog renders title, items, and close button', (
    tester,
  ) async {
    final entry = releaseChangelogs['1.7.0']!;
    await tester.pumpWidget(
      MaterialApp(
        theme: themeData,
        home: Scaffold(body: WhatsNewDialog(entry: entry)),
      ),
    );

    expect(find.text('v1.7.0 달라진 점'), findsOneWidget);
    for (final item in entry.items) {
      expect(find.text(item), findsOneWidget);
    }
    expect(find.text('닫기'), findsOneWidget);
  });
}
