import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'stores/auth.dart';
import 'widgets/mobile_shell.dart';
import 'pages/plaza_page.dart';
import 'pages/open_page.dart';
import 'pages/about_page.dart';
import 'pages/auth_page.dart';
import 'pages/create_page.dart';
import 'pages/capsule_by_code_page.dart';
import 'pages/not_found_page.dart';
import 'pages/me/me_home_page.dart';
import 'pages/me/me_created_page.dart';
import 'pages/me/me_favorites_page.dart';
import 'pages/me/me_profile_page.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider.select((s) => s.revision), (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  Page<void> page(GoRouterState s, Widget child, {bool scroll = true}) =>
      NoTransitionPage(
        key: s.pageKey,
        child: scroll ? ScrollPage(child: child) : child,
      );
  GoRoute detail({String path = 'c/:code'}) => GoRoute(
    path: path,
    pageBuilder: (context, state) {
      final handoff = state.extra;
      return page(
        state,
        CapsuleByCodePage(
          code: state.pathParameters['code'] ?? '',
          handoff: handoff is CapsuleHandoff ? handoff : null,
        ),
      );
    },
  );

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final path = state.uri.path;
      final protected =
          path == '/create' ||
          path == '/me' ||
          (path.startsWith('/me/') && !path.startsWith('/me/c/'));
      if (protected && !ref.read(authProvider).isAuthenticated) {
        return loginLocation(path);
      }
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (c, s, nav) =>
            MobileShell(location: s.uri.path, navigation: nav, child: nav),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                pageBuilder: (c, s) =>
                    page(s, const PlazaPage(), scroll: false),
                routes: [detail()],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/open',
                pageBuilder: (c, s) => page(s, const OpenPage()),
                routes: [detail()],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/create',
                pageBuilder: (c, s) => page(s, const CreatePage()),
                routes: [detail()],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/me',
                pageBuilder: (c, s) => page(s, const MeHomePage()),
                routes: [
                  GoRoute(
                    path: 'created',
                    pageBuilder: (c, s) =>
                        page(s, const MeCreatedPage(), scroll: false),
                  ),
                  GoRoute(
                    path: 'favorites',
                    pageBuilder: (c, s) =>
                        page(s, const MeFavoritesPage(), scroll: false),
                  ),
                  GoRoute(
                    path: 'profile',
                    pageBuilder: (c, s) => page(s, const MeProfilePage()),
                  ),
                  detail(),
                ],
              ),
            ],
          ),
        ],
      ),
      ShellRoute(
        builder: (c, s, child) =>
            MobileShell(location: s.uri.path, child: child),
        routes: [
          GoRoute(
            path: '/about',
            pageBuilder: (c, s) => page(s, const AboutPage()),
          ),
          GoRoute(
            path: '/login',
            pageBuilder: (c, s) =>
                page(s, AuthPage(redirect: s.uri.queryParameters['redirect'])),
          ),
          GoRoute(
            path: '/register',
            pageBuilder: (c, s) => page(
              s,
              AuthPage(
                register: true,
                redirect: s.uri.queryParameters['redirect'],
              ),
            ),
          ),
          GoRoute(
            path: '/capsules/:code',
            redirect: (c, s) => '/c/${s.pathParameters['code']}',
          ),
        ],
      ),
    ],
    errorBuilder: (c, s) => const MobileShell(
      location: '/404',
      child: ScrollPage(child: NotFoundPage()),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
