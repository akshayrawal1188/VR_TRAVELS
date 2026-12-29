import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../widgets/error_page.dart';
import '../../features/admin/admin_shell.dart';
import '../../features/auth/auth_provider.dart';
import '../../features/auth/change_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/student/student_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/login',
    errorBuilder: (context, state) => AppErrorScaffold(
      isNotFound: true,
      message: state.error?.toString() ?? 'Route not found: ${state.uri}',
      onGoHome: () {
        if (!auth.isAuthenticated) {
          context.go('/login');
        } else if (auth.user!.isAdmin) {
          context.go('/admin');
        } else {
          context.go('/student');
        }
      },
    ),
    redirect: (context, state) {
      if (!auth.initialized) return '/splash';
      final loc = state.matchedLocation;

      if (!auth.isAuthenticated) {
        return loc == '/login' ? null : '/login';
      }

      final user = auth.user!;
      if (user.mustChangePassword && loc != '/change-password') {
        return '/change-password';
      }

      if (loc == '/login' || loc == '/splash' || loc == '/') {
        return user.isAdmin ? '/admin' : '/student';
      }

      if (loc.startsWith('/admin') && !user.isAdmin) {
        return '/student';
      }
      if (loc.startsWith('/student') && !user.isStudent) {
        return '/admin';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      // Admin routes
      GoRoute(
        path: '/admin',
        builder: (_, _) => const AdminShell(initialSection: 0),
      ),
      GoRoute(
        path: '/admin/admissions',
        builder: (_, _) => const AdminShell(initialSection: 1),
      ),
      GoRoute(
        path: '/admin/routes',
        builder: (_, _) => const AdminShell(initialSection: 2),
      ),
      GoRoute(
        path: '/admin/fees',
        builder: (_, _) => const AdminShell(initialSection: 3),
      ),
      GoRoute(
        path: '/admin/expenses',
        builder: (_, _) => const AdminShell(initialSection: 4),
      ),
      GoRoute(
        path: '/admin/accounting',
        builder: (_, _) => const AdminShell(initialSection: 5),
      ),
      GoRoute(
        path: '/admin/reminders',
        builder: (_, _) => const AdminShell(initialSection: 6),
      ),
      GoRoute(
        path: '/admin/announcements',
        builder: (_, _) => const AdminShell(initialSection: 7),
      ),
      // Student routes
      GoRoute(
        path: '/student',
        builder: (_, _) => const StudentShell(initialIndex: 0),
      ),
      GoRoute(
        path: '/student/route',
        builder: (_, _) => const StudentShell(initialIndex: 0),
      ),
      GoRoute(
        path: '/student/fees',
        builder: (_, _) => const StudentShell(initialIndex: 1),
      ),
      GoRoute(
        path: '/student/profile',
        builder: (_, _) => const StudentShell(initialIndex: 2),
      ),
    ],
  );
});
