import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teditox/src/app/router.dart';
import 'package:teditox/src/core/localization/app_localizations.dart';
import 'package:teditox/src/core/services/file_service.dart';
import 'package:teditox/src/core/widgets/file_open_error_dialog.dart';

/// Coverage for the navigator context used by dialogs raised outside the widget
/// tree (an incoming file intent, for example).
///
/// `_AppContentState` builds `MaterialApp.router`, so its own context sits
/// *above* `Localizations`; `AppLocalizations.of` there returns null and the
/// generated `!` throws. These tests pin the contract the fix relies on:
/// `rootNavigatorKey` is wired into the router and resolves localizations.
///
/// The full `TeditoxApp` is not pumped here. Booting it pulls in GoogleFonts,
/// whose system-font notifier leaves a transient frame callback behind and
/// fails the test at teardown ("An animation is still running even after the
/// widget tree was disposed") — a harness artifact, not an app defect.
void main() {
  Widget host(Widget child) => MaterialApp(
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  );

  testWidgets('a context above MaterialApp cannot resolve localizations', (
    tester,
  ) async {
    // Documents the failure mode: this is the context `_navigatorContext` used
    // to return, and using it for a dialog throws.
    late BuildContext outer;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          outer = context;
          return host(const Scaffold(body: Text('x')));
        },
      ),
    );

    expect(() => AppLocalizations.of(outer), throwsA(isA<TypeError>()));
  });

  testWidgets('rootNavigatorKey is attached to the router and resolves', (
    tester,
  ) async {
    final router = GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: '/probe',
      overridePlatformDefaultLocation: true,
      routes: [
        GoRoute(path: '/probe', builder: (context, state) => const SizedBox()),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pump();

    final context = rootNavigatorKey.currentContext;
    expect(context, isNotNull, reason: 'the router never mounted');
    expect(AppLocalizations.of(context!).app_name, isNotEmpty);
  });

  testWidgets('an open-failure dialog renders on the navigator context', (
    tester,
  ) async {
    final router = GoRouter(
      navigatorKey: rootNavigatorKey,
      initialLocation: '/probe',
      overridePlatformDefaultLocation: true,
      routes: [
        GoRoute(
          path: '/probe',
          builder: (context, state) => const Scaffold(body: Text('editor')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    );
    await tester.pump();

    final context = rootNavigatorKey.currentContext!;

    // Before the fix this threw "Null check operator used on a null value"
    // whenever a file opened from a file manager was missing or too large.
    // Not awaited: showDialog only completes once the dialog is dismissed.
    unawaited(
      showFileOpenError(
        context,
        const FileOpenException(FileOpenFailure.tooLarge, limitBytes: 1024),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Error opening file'), findsOneWidget);
    // The limit is interpolated into a sentence, not shown on its own.
    expect(find.textContaining('1.0 KB'), findsOneWidget);
    // The too-large case offers a shortcut into Settings.
    expect(find.text('Settings'), findsOneWidget);

    // Dismissing keeps teardown clean.
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Error opening file'), findsNothing);
  });
}
