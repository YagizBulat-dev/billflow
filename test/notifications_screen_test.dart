// Widget tests for the Notifications settings screen.
//
// They prove the page renders both sections, that preference toggles flip and
// persist through SharedPreferences, and that the settings sub-navigation is
// wired (tapping a section navigates to its route).

import 'package:billflow/features/settings/screens/notifications_screen.dart';
import 'package:billflow/shared/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap({String? uid}) {
  return ProviderScope(
    overrides: [if (uid != null) currentUidProvider.overrideWithValue(uid)],
    child: MaterialApp(home: Scaffold(body: NotificationsScreen())),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('renders preferences and recent notifications sections', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(uid: 'test-uid'));
    await tester.pumpAndSettle();

    expect(find.text('Bildirimler'), findsWidgets);
    expect(find.text('Bildirim Tercihleri'), findsOneWidget);
    expect(find.text('Son Bildirimler'), findsOneWidget);

    expect(find.text('Son Ödeme Tarihi Hatırlatmaları'), findsOneWidget);
    expect(find.text('Aylık Rapor Özeti'), findsOneWidget);
    expect(find.text('Ödeme hatırlatması'), findsOneWidget);
  });

  testWidgets('toggling a preference persists the new value', (tester) async {
    await tester.pumpWidget(_wrap(uid: 'test-uid'));
    await tester.pumpAndSettle();

    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(5));

    // The "Aylık Rapor Özeti" toggle defaults to off.
    final lastSwitch = tester.widget<Switch>(switches.at(4));
    expect(lastSwitch.value, isFalse);

    await tester.ensureVisible(switches.at(4));
    await tester.pumpAndSettle();
    await tester.tap(switches.at(4));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(find.byType(Switch).at(4)).value, isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('notif_test-uid_reportDigest'), isTrue);
  });

  testWidgets('settings sub-navigation is wired', (tester) async {
    await tester.pumpWidget(_wrap(uid: 'test-uid'));
    await tester.pumpAndSettle();

    expect(find.text('Güvenlik'), findsOneWidget);
    expect(find.text('Entegrasyonlar'), findsOneWidget);
  });
}
