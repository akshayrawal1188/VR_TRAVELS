import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/widgets/common_widgets.dart';
import '../auth/auth_provider.dart';
import '../notifications/notifications_provider.dart';
import 'fees/student_fees_screen.dart';
import 'profile/student_profile_screen.dart';
import 'route/student_route_screen.dart';

class StudentShell extends ConsumerStatefulWidget {
  final int initialIndex;
  const StudentShell({super.key, this.initialIndex = 0});

  @override
  ConsumerState<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends ConsumerState<StudentShell> {
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
  }

  @override
  void didUpdateWidget(covariant StudentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      _index = widget.initialIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider.select((a) => a.user?.id));
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final titles = [
      l10n.tr('my_bus_route'),
      l10n.tr('fee_details_receipts'),
      l10n.tr('student_profile_card'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_index]),
        actions: [
          const LanguagePickerButton(),
          NotificationBellButton(
            unreadCount: unread,
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      body: IndexedStack(
        key: ValueKey('student_shell_${userId ?? 0}'),
        index: _index,
        children: const [
          StudentRouteScreen(),
          StudentFeesScreen(),
          StudentProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          if (i == 0) ref.invalidate(studentRouteProvider);
          if (i == 1) ref.invalidate(studentFeesProvider);
          if (i == 2) ref.invalidate(studentProfileProvider);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.directions_bus_outlined),
            selectedIcon: const Icon(Icons.directions_bus),
            label: l10n.tr('bus_route'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: l10n.tr('fees'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.badge_outlined),
            selectedIcon: const Icon(Icons.badge),
            label: l10n.tr('profile_card'),
          ),
        ],
      ),
    );
  }
}
