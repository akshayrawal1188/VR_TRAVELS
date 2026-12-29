import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

final adminDashboardProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final user = ref.watch(authProvider.select((a) => a.user));
  if (user == null || !user.isAdmin) return const {};
  return await ref.read(apiClientProvider).get('/admin/dashboard')
      as Map<String, dynamic>;
});

class AdminDashboardScreen extends ConsumerWidget {
  final void Function(int sectionIndex) onSelectSection;
  const AdminDashboardScreen({super.key, required this.onSelectSection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminDashboardProvider);
    final l10n = AppL10n(ref.watch(appLanguageProvider));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: e.toString(),
        onRetry: () => ref.invalidate(adminDashboardProvider),
      ),
      data: (data) {
        final counts = data['counts'] as Map<String, dynamic>? ?? {};
        final month = data['current_month'] as Map<String, dynamic>? ?? {};
        final trips = (data['trip_occupancy'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        final pendingAdm = (counts['pending_admissions'] as num?)?.toInt() ?? 0;

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminDashboardProvider),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              if (pendingAdm > 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.accent),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.assignment_late, color: AppColors.warning),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '$pendingAdm ${l10n.tr('pending_banner_suffix')}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => onSelectSection(1),
                        child: Text(l10n.tr('review')),
                      ),
                    ],
                  ),
                ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.32,
                children: [
                  KpiCard(
                    title: l10n.tr('pending_admissions'),
                    value: '$pendingAdm',
                    icon: Icons.assignment_ind_outlined,
                    color: pendingAdm > 0 ? AppColors.warning : AppColors.primary,
                    subtitle: l10n.tr('admission_form_intake'),
                    onTap: () => onSelectSection(1),
                  ),
                  KpiCard(
                    title: l10n.tr('approved_students'),
                    value: '${counts['approved_students'] ?? 0}',
                    icon: Icons.school_outlined,
                    color: AppColors.primary,
                    subtitle: '${counts['active_trips'] ?? 0} ${l10n.tr('trips')} · ${counts['active_buses'] ?? 0} ${l10n.tr('buses')}',
                    onTap: () => onSelectSection(2),
                  ),
                  KpiCard(
                    title: l10n.tr('month_fee_collected'),
                    value: Formatters.money((month['net_fee_collected'] as num?) ?? 0, decimals: false),
                    icon: Icons.payments_outlined,
                    color: AppColors.success,
                    subtitle: '${month['payment_count'] ?? 0} ${l10n.tr('payments')}',
                    onTap: () => onSelectSection(3),
                  ),
                  KpiCard(
                    title: l10n.tr('month_expenses'),
                    value: Formatters.money((month['total_expenses'] as num?) ?? 0, decimals: false),
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.danger,
                    subtitle: '${month['expense_count'] ?? 0} ${l10n.tr('entries')}',
                    onTap: () => onSelectSection(4),
                  ),
                  KpiCard(
                    title: l10n.tr('net_surplus'),
                    value: Formatters.money((month['net_surplus'] as num?) ?? 0, decimals: false),
                    icon: Icons.trending_up,
                    color: ((month['net_surplus'] as num?) ?? 0) >= 0
                        ? AppColors.primary
                        : AppColors.danger,
                    subtitle: l10n.tr('collected_minus_expenses'),
                    onTap: () => onSelectSection(5),
                  ),
                  KpiCard(
                    title: l10n.tr('pending_dues'),
                    value: Formatters.money((month['pending_dues'] as num?) ?? 0, decimals: false),
                    icon: Icons.notifications_active_outlined,
                    color: AppColors.warning,
                    subtitle: l10n.tr('send_reminders_hint'),
                    onTap: () => onSelectSection(6),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('trip_occupancy'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (trips.isEmpty)
                        Text(l10n.tr('no_active_trips'),
                            style: const TextStyle(color: AppColors.textSecondary))
                      else
                        for (final t in trips) ...[
                          Builder(builder: (_) {
                            final used = (t['student_count'] as num?)?.toInt() ?? 0;
                            final cap = (t['capacity'] as num?)?.toInt() ?? 50;
                            final ratio = cap > 0 ? (used / cap).clamp(0.0, 1.0) : 0.0;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(t['trip_name']?.toString() ?? 'Trip',
                                          style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text('$used / $cap ${l10n.tr('seats')}',
                                          style: const TextStyle(
                                              fontSize: 12.5,
                                              color: AppColors.textSecondary)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 8,
                                    borderRadius: BorderRadius.circular(8),
                                    backgroundColor: AppColors.cream,
                                    color: ratio >= 0.9 ? AppColors.danger : AppColors.primary,
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.tr('quick_actions'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.payments_rounded,
                      color: AppColors.success,
                      title: l10n.tr('record_fee'),
                      subtitle: l10n.tr('add_fee_payments'),
                      onTap: () => onSelectSection(3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.add_card_rounded,
                      color: AppColors.danger,
                      title: l10n.tr('log_expense'),
                      subtitle: l10n.tr('fuel_salary_bills'),
                      onTap: () => onSelectSection(4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.notifications_active_rounded,
                      color: AppColors.warning,
                      title: l10n.tr('fee_reminders'),
                      subtitle: l10n.tr('send_push_alerts'),
                      onTap: () => onSelectSection(6),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _QuickActionTile(
                      icon: Icons.campaign_rounded,
                      color: AppColors.primary,
                      title: l10n.tr('announcement'),
                      subtitle: l10n.tr('notify_all_students'),
                      onTap: () => onSelectSection(7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _QuickActionTile(
                icon: Icons.analytics_rounded,
                color: AppColors.primaryDark,
                title: l10n.tr('accounting'),
                subtitle: l10n.tr('accounting_subtitle'),
                fullWidth: true,
                onTap: () => onSelectSection(5),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool fullWidth;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.fullWidth = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, size: 32, color: color),
    );

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: fullWidth
              ? Row(
                  children: [
                    badge,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 28, color: color),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    badge,
                    const SizedBox(height: 10),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
