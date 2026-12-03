import 'package:go_router/go_router.dart';
import 'package:logger/logger.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teditox/src/core/di/service_locator.dart';
import 'package:teditox/src/core/localization/app_localizations.dart';
import 'package:teditox/src/features/editor/presentation/editor_screen.dart';
import 'package:teditox/src/features/recent/presentation/recent_screen.dart';
import 'package:teditox/src/features/settings/presentation/about_screen.dart';
import 'package:teditox/src/features/settings/presentation/settings_screen.dart';

/// Navigator key for the root router.
///
/// Dialogs raised from outside the widget tree (an incoming file intent, for
/// example) must use a context below `MaterialApp`, or `AppLocalizations.of`
/// resolves to null and the generated `!` throws.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

/// Defines the routes for the application.
enum AppRoute {
  /// The route for the editor screen.
  editor('/', 'editor'),

  /// The route for the settings screen.
  settings('/settings', 'settings', Icons.settings),

  /// The route for the recent files screen.
  recent('/recent', 'recent', Icons.history),

  /// The route for the about screen.
  about('/about', 'about', Icons.info_outline);

  /// Constructor for [AppRoute].
  const AppRoute(this.route, this.name, [this.icon]);

  /// The path of the route.
  final String route;

  /// The name of the route.
  final String name;

  /// The icon associated with the route.
  final IconData? icon;

  /// Returns the localized title for the route.
  String title(AppLocalizations loc) {
    return switch (this) {
      .editor => loc.editor,
      .settings => loc.settings,
      .recent => loc.recent_files,
      .about => loc.about,
    };
  }
}

/// Builds the application router with defined routes.
GoRouter buildRouter() {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoute.editor.route,
    // A file-manager "open with" sets the platform route to a content:// URI.
    // Ignore that so Settings and other pushes are not relative to it.
    overridePlatformDefaultLocation: true,
    routes: [
      GoRoute(
        path: AppRoute.editor.route,
        name: AppRoute.editor.name,
        builder: (context, state) => const EditorScreen(),
      ),
      GoRoute(
        path: AppRoute.settings.route,
        name: AppRoute.settings.name,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoute.recent.route,
        name: AppRoute.recent.name,
        builder: (context, state) => const RecentScreen(),
      ),
      GoRoute(
        path: AppRoute.about.route,
        name: AppRoute.about.name,
        builder: (context, state) => const AboutScreen(),
      ),
    ],
    // Unknown locations redirect to the editor route. Returning a second
    // EditorScreen from errorBuilder would build a duplicate instance,
    // re-running session restore and registering a second key handler.
    redirect: (context, state) {
      final known = AppRoute.values.any(
        (route) => route.route == state.matchedLocation,
      );
      return known ? null : AppRoute.editor.route;
    },
    // Safety net for a route that matched but failed to build.
    errorBuilder: (context, state) {
      sl<Logger>().w('Error route detected: ${state.uri}');
      return const EditorScreen();
    },
  );
}
