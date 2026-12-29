import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import '../auth/auth_provider.dart';
import '../notifications/notifications_provider.dart';
import 'accounting/admin_accounting_screen.dart';
import 'admissions/admin_admissions_screen.dart';
import 'announcements/admin_announcements_screen.dart';
import 'dashboard/admin_dashboard_screen.dart';
import 'expenses/admin_expenses_screen.dart';
import 'fees/admin_fees_screen.dart';
import 'reminders/admin_reminders_screen.dart';
import 'routes/admin_routes_screen.dart';

class AdminSection {
  final String label;
  final IconData icon;
  final Widget widget;
  const AdminSection(this.label, this.icon, this.widget);
}

class AdminShell extends ConsumerStatefulWidget {
  final int initialSection;
  const AdminShell({super.key, this.initialSection = 0});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  late int _sectionIndex;

  @override
  void initState() {
    super.initState();
    _sectionIndex = widget.initialSection;
  }

  void _navigateTo(int idx) {
    setState(() => _sectionIndex = idx);
  }

  @override
  Widget build(BuildContext context) {
    final unread = ref.watch(unreadNotificationsProvider).value ?? 0;
    final user = ref.watch(authProvider).user;
    final lang = ref.watch(appLanguageProvider);
    final l10n = AppL10n(lang);

    final sections = <AdminSection>[
      AdminSection(l10n.tr('dashboard'), Icons.dashboard_outlined, AdminDashboardScreen(onSelectSection: _navigateTo)),
      AdminSection(l10n.tr('admission_forms'), Icons.assignment_ind_outlined, const AdminAdmissionsScreen()),
      AdminSection(l10n.tr('bus_routes_trips'), Icons.directions_bus_outlined, const AdminRoutesScreen()),
      AdminSection(l10n.tr('fee_entry'), Icons.payments_outlined, const AdminFeesScreen()),
      AdminSection(l10n.tr('expense_entry'), Icons.account_balance_wallet_outlined, const AdminExpensesScreen()),
      AdminSection(l10n.tr('accounting'), Icons.analytics_outlined, const AdminAccountingScreen()),
      AdminSection(l10n.tr('fee_reminders'), Icons.notifications_active_outlined, const AdminRemindersScreen()),
      AdminSection(l10n.tr('announcements'), Icons.campaign_outlined, const AdminAnnouncementsScreen()),
    ];

    final current = sections[_sectionIndex.clamp(0, sections.length - 1)];

    return Scaffold(
      appBar: AppBar(
        title: Text(current.label),
        actions: [
          const LanguagePickerButton(),
          NotificationBellButton(
            unreadCount: unread,
            onPressed: () => context.push('/notifications'),
          ),
        ],
      ),
      drawer: Drawer(
        child: Column(
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(color: AppColors.primary),
              currentAccountPicture: const CircleAvatar(
                backgroundColor: AppColors.accentGold,
                child: Icon(Icons.directions_bus, color: AppColors.primaryDark, size: 30),
              ),
              accountName: Text(
                user?.displayName ?? 'VR Travels Admin',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              accountEmail: Text(
                '${l10n.tr('admin_role')} · ${user?.phone ?? ''}',
                style: const TextStyle(color: AppColors.cream),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  for (int i = 0; i < sections.length; i++)
                    ListTile(
                      leading: Icon(
                        sections[i].icon,
                        color: i == _sectionIndex ? AppColors.primary : AppColors.textSecondary,
                      ),
                      title: Text(
                        sections[i].label,
                        style: TextStyle(
                          fontWeight: i == _sectionIndex ? FontWeight.w700 : FontWeight.w500,
                          color: i == _sectionIndex ? AppColors.primary : AppColors.textPrimary,
                        ),
                      ),
                      selected: i == _sectionIndex,
                      selectedTileColor: AppColors.cream.withValues(alpha: 0.7),
                      onTap: () {
                        Navigator.pop(context);
                        _navigateTo(i);
                      },
                    ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.translate_rounded, color: AppColors.primary),
                    title: Text(l10n.tr('language')),
                    subtitle: Text(lang.nativeName),
                    onTap: () {
                      Navigator.pop(context);
                      showLanguagePickerDialog(context, ref);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.lock_reset, color: AppColors.textSecondary),
                    title: Text(l10n.tr('change_password')),
                    onTap: () {
                      Navigator.pop(context);
                      context.push('/change-password');
                    },
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.danger),
              title: Text(
                l10n.tr('logout'),
                style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
              ),
              onTap: () async {
                Navigator.pop(context);
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      body: current.widget,
    );
  }
}
