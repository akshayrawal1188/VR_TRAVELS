import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

final studentProfileProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final userId = ref.watch(authProvider.select((a) => a.user?.id));
  if (userId == null) return const {};
  return await ref.read(apiClientProvider).get('/student/profile')
      as Map<String, dynamic>;
});

class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(studentProfileProvider);
    final lang = ref.watch(appLanguageProvider);
    final l10n = AppL10n(lang);

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: e.toString(),
        onRetry: () => ref.invalidate(studentProfileProvider),
      ),
      data: (p) {
        if (p.isEmpty) return const SizedBox.shrink();
        final assignment = p['assignment'] as Map<String, dynamic>?;
        final fullName = (p['full_name']?.toString() ?? '').trim();
        final studentCode = (p['student_code']?.toString() ?? '').trim();
        final displayName = fullName.isNotEmpty ? fullName : 'Student';
        final qrPayload = p['qr_payload']?.toString() ?? 'VRT:$studentCode';

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(studentProfileProvider),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              // Digital Bus Pass ID Card
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primary, width: 1.8),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      color: AppColors.primary,
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.accentGold,
                            child: Icon(
                              Icons.directions_bus,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'VR TRAVELS',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                Text(
                                  '${l10n.tr('student_bus_pass')} · ${p['student_code'] ?? ''}',
                                  style: const TextStyle(
                                    color: AppColors.cream,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          StatusChip.forStatus(p['admission_status']?.toString() ?? 'APPROVED'),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: AppColors.cream,
                                child: Text(
                                  displayName.substring(0, 1).toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: const TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      p['department']?.toString() ?? '',
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          InfoRow(
                            label: l10n.tr('student_name'),
                            value: displayName,
                            icon: Icons.person_outline,
                          ),
                          InfoRow(
                            label: l10n.tr('student_id'),
                            value: studentCode,
                            icon: Icons.badge_outlined,
                          ),
                          InfoRow(
                            label: l10n.tr('phone_number'),
                            value: p['phone_number']?.toString() ?? '',
                            icon: Icons.phone_android,
                          ),
                          InfoRow(
                            label: l10n.tr('father_mobile'),
                            value: p['father_mobile_no']?.toString() ?? '',
                            icon: Icons.family_restroom,
                          ),
                          InfoRow(
                            label: l10n.tr('department'),
                            value: p['department']?.toString() ?? '',
                            icon: Icons.school_outlined,
                          ),
                          InfoRow(
                            label: l10n.tr('address'),
                            value: p['address']?.toString() ?? '',
                            icon: Icons.home_outlined,
                          ),
                          if (assignment != null) ...[
                            const Divider(height: 20),
                            InfoRow(
                              label: l10n.tr('pickup_stop_label'),
                              value: assignment['stop_label']?.toString() ?? '',
                              icon: Icons.location_on_outlined,
                            ),
                            InfoRow(
                              label: l10n.tr('trip_label'),
                              value:
                                  '${assignment['trip_name'] ?? ''} (${assignment['bus_code'] ?? 'TBD'})',
                              icon: Icons.directions_bus_outlined,
                            ),
                          ],
                          InfoRow(
                            label: l10n.tr('monthly_fee'),
                            value: Formatters.money(
                              (p['assigned_monthly_fee'] as num?)?.toDouble() ?? 0,
                              decimals: false,
                            ),
                            icon: Icons.currency_rupee,
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.canvas,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              children: [
                                QrImageView(
                                  data: qrPayload,
                                  size: 112,
                                  backgroundColor: Colors.white,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l10n.tr('qr_hint'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.translate_rounded, color: AppColors.primary),
                      title: Text(l10n.tr('language')),
                      subtitle: Text(lang.nativeName),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showLanguagePickerDialog(context, ref),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.lock_reset, color: AppColors.primary),
                      title: Text(l10n.tr('change_password')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/change-password'),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.logout, color: AppColors.danger),
                      title: Text(
                        l10n.tr('logout'),
                        style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600),
                      ),
                      onTap: () async {
                        await ref.read(authProvider.notifier).logout();
                        if (context.mounted) context.go('/login');
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
