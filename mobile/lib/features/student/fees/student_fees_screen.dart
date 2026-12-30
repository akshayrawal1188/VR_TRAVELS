import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_downloader.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

final studentFeesProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final userId = ref.watch(authProvider.select((a) => a.user?.id));
  if (userId == null) return const {};
  return await ref.read(apiClientProvider).get('/student/fees')
      as Map<String, dynamic>;
});

class StudentFeesScreen extends ConsumerWidget {
  const StudentFeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(studentFeesProvider);
    final l10n = AppL10n(ref.watch(appLanguageProvider));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: e.toString(),
        onRetry: () => ref.invalidate(studentFeesProvider),
      ),
      data: (data) {
        if (data.isEmpty) return const SizedBox.shrink();
        final studentInfo = data['student'] as Map<String, dynamic>? ?? {};
        final studentName = (studentInfo['full_name']?.toString() ?? '').trim();
        final studentCode = (studentInfo['student_code']?.toString() ?? '').trim();
        final summary = (data['summary'] as Map<String, dynamic>? ?? {});
        final dues = (data['dues'] as List<dynamic>? ?? [])
            .map((e) => FeeDue.fromJson(e as Map<String, dynamic>))
            .toList();
        final payments = (data['payments'] as List<dynamic>? ?? [])
            .map((e) => FeePayment.fromJson(e as Map<String, dynamic>))
            .toList();

        final pending = (summary['pending_balance'] as num?)?.toDouble() ?? 0;
        final paid = (summary['net_paid'] as num?)?.toDouble() ?? 0;
        final monthly =
            (summary['assigned_monthly_fee'] as num?)?.toDouble() ?? 0;
        final nextDue = summary['next_due_date']?.toString();

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(studentFeesProvider),
          child: DefaultTabController(
            length: 2,
            child: NestedScrollView(
              headerSliverBuilder: (_, _) => [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        if (studentName.isNotEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.cream,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.person_outline, size: 17, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    studentCode.isNotEmpty ? '$studentName ($studentCode)' : studentName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: KpiCard(
                                title: l10n.tr('pending_balance'),
                                value: Formatters.money(
                                  pending,
                                  decimals: false,
                                ),
                                icon: Icons.pending_actions,
                                color: pending > 0
                                    ? AppColors.danger
                                    : AppColors.success,
                                subtitle: nextDue != null
                                    ? '${l10n.tr('due_date')}: ${Formatters.date(nextDue)}'
                                    : l10n.tr('all_clear'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: KpiCard(
                                title: l10n.tr('total_paid'),
                                value: Formatters.money(paid, decimals: false),
                                icon: Icons.verified_outlined,
                                color: AppColors.success,
                                subtitle:
                                    '${l10n.tr('monthly_label')}: ${Formatters.money(monthly, decimals: false)}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: TabBar(
                            indicatorColor: AppColors.accent,
                            labelColor: AppColors.primary,
                            unselectedLabelColor: AppColors.textSecondary,
                            tabs: [
                              Tab(text: l10n.tr('payments_receipts_tab')),
                              Tab(text: l10n.tr('monthly_dues_tab')),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              body: TabBarView(
                children: [
                  payments.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            EmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: l10n.tr('no_payments_student'),
                              message: l10n.tr('no_payments_student_msg'),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                          itemCount: payments.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final p = payments[idx];
                            final voided = p.status == 'VOIDED';
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            p.receiptNo,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                        ),
                                        StatusChip.forStatus(p.status),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        const Icon(Icons.person_outline, size: 14, color: AppColors.textSecondary),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            '${l10n.tr('student_label')}: ${p.studentName?.isNotEmpty == true ? p.studentName : studentName}${(p.studentCode ?? studentCode).isNotEmpty ? " (${p.studentCode ?? studentCode})" : ""}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Text(
                                          Formatters.money(p.amount),
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: voided
                                                ? AppColors.textSecondary
                                                : AppColors.success,
                                            decoration: voided
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          '${l10n.paymentModeLabel(p.paymentMode)} · ${Formatters.date(p.paymentDate)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (p.billingMonth != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '${l10n.tr('for_month')}: ${Formatters.monthLabel(p.billingMonth)}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    if (p.voidReason != null &&
                                        p.voidReason!.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '${l10n.tr('void_reason')}: ${p.voidReason}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.danger,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () => downloadAndOpenFile(
                                            context: context,
                                            api: ref.read(apiClientProvider),
                                            path:
                                                '/student/receipts/${p.id}/pdf',
                                          ),
                                          icon: const Icon(
                                            Icons.picture_as_pdf,
                                            size: 17,
                                          ),
                                          label: Text(l10n.tr('view_receipt')),
                                        ),
                                        const SizedBox(width: 8),
                                        IconButton.outlined(
                                          onPressed: () => downloadAndOpenFile(
                                            context: context,
                                            api: ref.read(apiClientProvider),
                                            path:
                                                '/student/receipts/${p.id}/pdf',
                                            shareInstead: true,
                                          ),
                                          icon: const Icon(
                                            Icons.share,
                                            size: 18,
                                          ),
                                          tooltip: l10n.tr('share_receipt'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                  dues.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 80),
                            EmptyState(
                              icon: Icons.event_note_outlined,
                              title: l10n.tr('no_monthly_dues'),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                          itemCount: dues.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, idx) {
                            final d = dues[idx];
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          Formatters.monthLabel(d.billingMonth),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                        const Spacer(),
                                        StatusChip.forStatus(d.status),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${l10n.tr('base_label')}: ${Formatters.money(d.baseAmount, decimals: false)}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                          ),
                                        ),
                                        if (d.additionsAmount > 0)
                                          Text(
                                            '+${Formatters.money(d.additionsAmount, decimals: false)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.danger,
                                            ),
                                          ),
                                        if (d.deductionsAmount > 0)
                                          Text(
                                            '-${Formatters.money(d.deductionsAmount, decimals: false)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.success,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const Divider(height: 16),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${l10n.tr('paid_label')}: ${Formatters.money(d.paidAmount, decimals: false)}',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: AppColors.success,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          '${l10n.tr('pending_label')}: ${Formatters.money(d.pendingAmount, decimals: false)}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: d.pendingAmount > 0
                                                ? AppColors.danger
                                                : AppColors.textSecondary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${l10n.tr('due_date')}: ${Formatters.date(d.dueDate)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
