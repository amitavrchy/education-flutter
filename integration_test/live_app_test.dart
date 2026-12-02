import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shikkhaai_mobile/app/app.dart';
import 'package:shikkhaai_mobile/app/router/app_router.dart';
import 'package:shikkhaai_mobile/app/router/app_routes.dart';
import 'package:shikkhaai_mobile/core/network/network_providers.dart';
import 'package:shikkhaai_mobile/core/notifications/push_messaging.dart';
import 'package:shikkhaai_mobile/core/storage/local_store.dart';
import 'package:shikkhaai_mobile/features/auth/application/auth_controller.dart';

/// The real app on a device/emulator against a running backend (API mode):
///   flutter test integration_test/live_app_test.dart -d emulator-5554 \
///     --dart-define=USE_MOCK_API=false --dart-define=API_BASE_URL=http://10.0.2.2:4000/api/v1
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int seconds = 8]) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  Future<void> waitFor(WidgetTester t, Finder f, {int seconds = 40}) async {
    for (var i = 0; i < seconds * 4; i++) {
      await t.pump(const Duration(milliseconds: 250));
      if (f.evaluate().isNotEmpty) return;
    }
    fail('Timed out waiting for $f');
  }

  testWidgets('student: sign in, read the real NCTB book, security, achievements, planner', (t) async {
    await Hive.initFlutter();
    await PushMessaging.instance.init();
    final store = await HiveLocalStore.open();
    await store.clearAll();
    late ProviderContainer container;
    await t.pumpWidget(
      ProviderScope(
        retry: (retryCount, error) => null,
        overrides: [
          localStoreProvider.overrideWithValue(store),
          unauthorizedHandlerProvider.overrideWith((ref) => () => ref.read(authControllerProvider.notifier).onUnauthorized()),
          refreshHandlerProvider.overrideWith((ref) => () => ref.read(authControllerProvider.notifier).refreshSession()),
        ],
        child: Consumer(builder: (context, ref, _) {
          container = ProviderScope.containerOf(context);
          return const ShikkhaApp();
        }),
      ),
    );
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await settle(t, 6);
    // Sign out of any earlier session, then sign in.
    await container.read(authControllerProvider.notifier).logout();
    await settle(t, 3);
    await waitFor(t, find.byKey(const Key('login.identifier')));
    await t.enterText(find.byKey(const Key('login.identifier')), 'student@shikkha.ai');
    await t.enterText(find.byKey(const Key('login.password')), 'demo-password-123');
    await t.tap(find.byKey(const Key('login.submit')));
    await settle(t, 10);
    expect(container.read(authControllerProvider), isA<Authenticated>());
    await binding.takeScreenshot('01-home');

    // Library → the real physics book.
    final router = container.read(routerProvider);
    router.go(AppRoutes.book('book-ssc-physics'));
    await waitFor(t, find.textContaining('NCTB'));
    await binding.takeScreenshot('02-book');
    unawaited(router.push(AppRoutes.bookReader('book-ssc-physics', page: 45)));
    await waitFor(t, find.byKey(const Key('reader.pageLabel')));
    await waitFor(t, find.textContaining('দ্রুতি'));
    await settle(t, 2);
    await binding.takeScreenshot('03-reader-page-45');

    // Security: real sessions from the server.
    router.go(AppRoutes.settings);
    await settle(t, 3);
    await t.tap(find.byKey(const Key('settings.security')));
    await waitFor(t, find.byKey(const Key('sec.twoStep')));
    await waitFor(t, find.textContaining('এই ডিভাইস'));
    await binding.takeScreenshot('04-security');

    // Achievements: live leaderboard and challenges.
    router.go(AppRoutes.achievements);
    await settle(t, 10);
    // A first visit may celebrate new badges: close the dialog, then scroll to the live social part.
    if (find.byType(Dialog).evaluate().isNotEmpty) {
      await t.tapAt(const Offset(10, 10));
      await settle(t, 2);
    }
    final weekly = find.textContaining('সাপ্তাহিক লিডারবোর্ড');
    await t.scrollUntilVisible(weekly, 400, scrollable: find.byType(Scrollable).first, maxScrolls: 40);
    await settle(t, 4);
    await binding.takeScreenshot('05-achievements');

    // Planner.
    router.go(AppRoutes.planner);
    await settle(t, 6);
    await binding.takeScreenshot('06-planner');
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
