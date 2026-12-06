import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:dakghori/core/database/app_database.dart';
import 'package:dakghori/core/providers/core_providers.dart';
import 'package:dakghori/features/settings/providers/settings_provider.dart';
import 'package:dakghori/main.dart';

void main() {
  testWidgets('DakGhoriApp smoke test renders HomeScreen', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsStorageProvider.overrideWithValue(InMemorySettingsStorage()),
        ],
        child: const DakGhoriApp(
          initializeAlarmsOnStart: false,
          showSplash: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DakGhori'), findsOneWidget);
    expect(find.text('ডাকঘড়ি'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    // Unmount and flush Drift's zero-duration StreamQueryStore cleanup timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });

  testWidgets('DakGhoriApp shows animated SplashScreen then transitions to HomeScreen', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          settingsStorageProvider.overrideWithValue(InMemorySettingsStorage()),
        ],
        child: const DakGhoriApp(
          initializeAlarmsOnStart: false,
          showSplash: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Splash screen brand content is visible
    expect(find.text('ডাকঘড়ি'), findsOneWidget);
    expect(find.text('DAKGHORI'), findsOneWidget);
    expect(find.text('মুখে বলো, ঠিক সময়ে ডাকবে।'), findsOneWidget);

    // Advance past splash duration -> transitions into HomeScreen
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
