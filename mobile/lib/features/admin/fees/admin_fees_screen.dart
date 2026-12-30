import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_downloader.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';
import '../widgets/edit_student_sheet.dart';

const List<({int month, String name})> _feeAyMonths = [
  (month: 4, name: 'April'),
  (month: 5, name: 'May'),
  (month: 6, name: 'June'),
  (month: 7, name: 'July'),
  (month: 8, name: 'August'),
  (month: 9, name: 'September'),
  (month: 10, name: 'October'),
  (month: 11, name: 'November'),
  (month: 12, name: 'December'),
  (month: 1, name: 'January'),
  (month: 2, name: 'February'),
  (month: 3, name: 'March'),
];

int _feeAyStart(DateTime dt) => dt.month >= 4 ? dt.year : dt.year - 1;
String _feeAyLabel(int startYear) =>
    '$startYear-${((startYear + 1) % 100).toString().padLeft(2, '0')}';
String _feeYmForAy(int startYear, int month) =>
    '${month >= 4 ? startYear : startYear + 1}-${month.toString().padLeft(2, '0')}';

class AdminFeesScreen extends ConsumerStatefulWidget {
  const AdminFeesScreen({super.key});

  @override
  ConsumerState<AdminFeesScreen> createState() => _AdminFeesScreenState();
}

class _AdminFeesScreenState extends ConsumerState<AdminFeesScreen> {
  final _uuid = const Uuid();
  int _activeSection = 0; // 0 = Fee Entry, 1 = Other Income
  bool _loading = true;
  bool _loadingOtherIncome = false;
  String? _error;
  String? _otherIncomeError;
  String _search = '';
  List<StudentRecord> _students = [];
  List<FeePayment> _recentPayments = [];
  List<OtherIncomeItem> _otherIncomeItems = [];
  double _otherIncomeTotal = 0;
  int _otherIncomeCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _loadOtherIncome();
  }

  Future<void> _loadOtherIncome() async {
    setState(() {
      _loadingOtherIncome = true;
      _otherIncomeError = null;
    });
    try {
      final data = await ref.read(apiClientProvider).get('/admin/other-income')
          as Map<String, dynamic>;
      _otherIncomeItems = (data['items'] as List<dynamic>? ?? [])
          .map((e) => OtherIncomeItem.fromJson(e as Map<String, dynamic>))
          .toList();
      _otherIncomeTotal = (data['total_posted'] as num?)?.toDouble() ?? 0;
      _otherIncomeCount = (data['posted_count'] as num?)?.toInt() ?? 0;
    } catch (e) {
      _otherIncomeError = e.toString();
    } finally {
      if (mounted) setState(() => _loadingOtherIncome = false);
    }
  }

  Future<void> _openAddOtherIncomeSheet() async {
    final saved = await showModalBottomSheet<OtherIncomeItem>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _AddOtherIncomeSheet(idempotencyKey: _uuid.v4()),
    );
    if (saved != null && mounted) {
      await _loadOtherIncome();
      if (!mounted) return;
      showAppSnack(
        context,
        'Other income added: ${Formatters.money(saved.amount, decimals: false)}',
      );
    }
  }

  Future<void> _openOtherIncomeDetail(OtherIncomeItem item) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _OtherIncomeDetailSheet(
        item: item,
        onVoid: item.status == 'POSTED' ? () => _voidOtherIncome(item) : null,
      ),
    );
  }

  Future<void> _voidOtherIncome(OtherIncomeItem item) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Void Other Income?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item.tripDescription} (${Formatters.money(item.amount, decimals: false)})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason for voiding (required)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              final reason = reasonCtrl.text.trim();
              if (reason.isEmpty) {
                showAppSnack(ctx, 'Enter a reason to void.', isError: true);
                return;
              }
              try {
                await ref.read(apiClientProvider).post(
                  '/admin/other-income/${item.id}/void',
                  data: {'reason': reason},
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Void Entry'),
          ),
        ],
      ),
    );
    if (ok == true) _loadOtherIncome();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ref.read(apiClientProvider).get('/admin/students',
            query: {if (_search.isNotEmpty) 'q': _search}),
        ref.read(apiClientProvider).get('/admin/fees/payments', query: {'limit': 50}),
      ]);
      final stData = results[0] as Map<String, dynamic>;
      final payData = results[1] as Map<String, dynamic>;
      _students = (stData['items'] as List<dynamic>? ?? [])
          .map((e) => StudentRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      _recentPayments = (payData['items'] as List<dynamic>? ?? [])
          .map((e) => FeePayment.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generateMonthlyDues() async {
    final monthCtrl = TextEditingController(text: Formatters.ym(DateTime.now()));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generate Monthly Fee Dues'),
        content: TextField(
          controller: monthCtrl,
          decoration: const InputDecoration(
            labelText: 'Billing Month (YYYY-MM)',
            hintText: '2026-12',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                final res = await ref.read(apiClientProvider).post(
                  '/admin/fees/dues/generate',
                  data: {'billing_month': monthCtrl.text.trim()},
                ) as Map<String, dynamic>;
                if (ctx.mounted) {
                  Navigator.pop(ctx, true);
                  showAppSnack(ctx, 'Created ${res['created']} due(s), skipped ${res['skipped']}.');
                }
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Generate'),
          ),
        ],
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _openManualFeeSheet({StudentRecord? preselectedStudent}) async {
    if (_students.isEmpty) {
      showAppSnack(context, 'Approve at least one student before adding fees.', isError: true);
      return;
    }

    final savedResult = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _RecordMultiMonthFeeSheet(
        students: _students,
        initialStudent: preselectedStudent ?? _students.first,
        idempotencyKey: _uuid.v4(),
      ),
    );

    if (savedResult != null && mounted) {
      await _load();
      if (!mounted) return;
      // Show crisp View Mode immediately after saving fee details!
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _FeeDetailsViewSheet(
          studentName: savedResult['student_name']?.toString() ?? '',
          totalAmount: (savedResult['total_amount'] as num?)?.toDouble() ?? 0,
          paymentMode: savedResult['payment_mode']?.toString() ?? 'CASH',
          entryKind: savedResult['entry_kind']?.toString() ?? 'PAYMENT',
          referenceNo: savedResult['reference_no']?.toString(),
          remarks: savedResult['remarks']?.toString(),
          payments: (savedResult['payments'] as List<dynamic>? ?? [])
              .map((e) => FeePayment.fromJson(e as Map<String, dynamic>))
              .toList(),
          isJustSaved: true,
        ),
      );
    }
  }

  Future<void> _openPaymentViewSheet(FeePayment p) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FeeDetailsViewSheet(
        studentName: p.studentName ?? 'Student',
        totalAmount: p.amount,
        paymentMode: p.paymentMode,
        entryKind: p.entryKind,
        referenceNo: p.referenceNo,
        remarks: p.remarks,
        payments: [p],
        isJustSaved: false,
        onVoid: p.status == 'POSTED' ? () => _voidPayment(p) : null,
      ),
    );
  }

  Future<void> _openAdjustment(StudentRecord student) async {
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    String type = 'DEDUCTION_CONCESSION';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Adjustment — ${student.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'ADDITION_FINE', child: Text('Addition: Late Fine')),
                    DropdownMenuItem(value: 'ADDITION_OTHER', child: Text('Addition: Extra Charge')),
                    DropdownMenuItem(value: 'DEDUCTION_CONCESSION', child: Text('Deduction: Concession')),
                    DropdownMenuItem(value: 'DEDUCTION_DISCOUNT', child: Text('Deduction: Discount')),
                    DropdownMenuItem(value: 'DEDUCTION_WAIVER', child: Text('Deduction: Waiver')),
                  ],
                  onChanged: (v) => setS(() => type = v ?? 'DEDUCTION_CONCESSION'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Amount (₹)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(labelText: 'Reason (required)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ref.read(apiClientProvider).post('/admin/fees/adjustments', data: {
                    'student_id': student.id,
                    'adjustment_type': type,
                    'amount': double.tryParse(amountCtrl.text.trim()) ?? 0,
                    'reason': reasonCtrl.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
                }
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) {
      showAppSnack(context, 'Fee adjustment applied for ${student.fullName}');
    }
  }

  Future<void> _voidPayment(FeePayment p) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void ${p.receiptNo}?'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(labelText: 'Reason for voiding (required)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).post(
                  '/admin/fees/payments/${p.id}/void',
                  data: {'reason': reasonCtrl.text.trim()},
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Void Entry'),
          ),
        ],
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final showFeeFab = _activeSection == 0 && _students.isNotEmpty;
    final showOtherFab = _activeSection == 1;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: showFeeFab
          ? FloatingActionButton.extended(
              onPressed: () => _openManualFeeSheet(),
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(l10n.tr('add_fee')),
            )
          : (showOtherFab
              ? FloatingActionButton.extended(
                  onPressed: _openAddOtherIncomeSheet,
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.tr('add_trip_income')),
                )
              : null),
      body: Column(
        children: [
          // Top 2-section switcher: Fee Entry | Other Income
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment<int>(
                  value: 0,
                  icon: const Icon(Icons.school_outlined, size: 18),
                  label: Text(l10n.tr('fee_entry')),
                ),
                ButtonSegment<int>(
                  value: 1,
                  icon: const Icon(Icons.directions_bus_outlined, size: 18),
                  label: Text(l10n.tr('other_income')),
                ),
              ],
              selected: {_activeSection},
              onSelectionChanged: (sel) {
                final next = sel.first;
                setState(() => _activeSection = next);
                if (next == 1) _loadOtherIncome();
              },
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? AppColors.primary
                      : AppColors.canvas,
                ),
                foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? Colors.white
                      : AppColors.primaryDark,
                ),
              ),
            ),
          ),
          Expanded(
            child: _activeSection == 1
                ? _buildOtherIncomeSection()
                : DefaultTabController(
                    length: 2,
                    child: Column(
                      children: [
                        Container(
                          color: Colors.white,
                          child: TabBar(
                            indicatorColor: AppColors.accent,
                            labelColor: AppColors.primary,
                            tabs: [
                              Tab(text: l10n.tr('approved_students')),
                              Tab(text: l10n.tr('recent_payments')),
                            ],
                          ),
                        ),
                        Expanded(
                          child: _loading
                              ? const Center(child: CircularProgressIndicator())
                              : _error != null
                                  ? ErrorState(message: _error!, onRetry: _load)
                                  : TabBarView(
                                      children: [
                                        Column(
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                                              child: Row(
                                                children: [
                                                  Expanded(
                                                    child: TextField(
                                                      decoration: InputDecoration(
                                                        hintText: l10n.tr('search_approved_students'),
                                                        prefixIcon: const Icon(Icons.search),
                                                        isDense: true,
                                                      ),
                                                      onChanged: (v) {
                                                        _search = v.trim();
                                                        _load();
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  FilledButton.tonalIcon(
                                                    onPressed: _generateMonthlyDues,
                                                    icon: const Icon(Icons.event_repeat, size: 17),
                                                    label: Text(l10n.tr('gen_dues')),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                                              child: Row(
                                                children: [
                                                  const Icon(Icons.verified_user, size: 14, color: AppColors.success),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      l10n.tr('only_approved_shown'),
                                                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              child: _students.isEmpty
                                                  ? EmptyState(
                                                      icon: Icons.school_outlined,
                                                      title: l10n.tr('no_approved_students'),
                                                      message: l10n.tr('approve_first_for_fees'),
                                                    )
                                                  : RefreshIndicator(
                                                      onRefresh: _load,
                                                      child: ListView.separated(
                                                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
                                                        itemCount: _students.length,
                                                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                                                        itemBuilder: (_, idx) {
                                                          final s = _students[idx];
                                                          return Card(
                                                            child: Padding(
                                                              padding: const EdgeInsets.all(12),
                                                              child: Column(
                                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                                children: [
                                                                  Row(
                                                                    children: [
                                                                      Expanded(
                                                                        child: Text(
                                                                          s.fullName,
                                                                          style: const TextStyle(
                                                                            fontWeight: FontWeight.w800,
                                                                            fontSize: 15,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                      Text(
                                                                        '${Formatters.money(s.assignedMonthlyFee, decimals: false)}/mo',
                                                                        style: const TextStyle(
                                                                          fontWeight: FontWeight.w700,
                                                                          color: AppColors.primary,
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                                  const SizedBox(height: 4),
                                                                  Text(
                                                                    '${s.department} · ${s.tripName ?? "No Trip"} · ${s.stopLabel ?? ""}',
                                                                    style: const TextStyle(
                                                                      fontSize: 12,
                                                                      color: AppColors.textSecondary,
                                                                    ),
                                                                  ),
                                                                  const SizedBox(height: 10),
                                                                  Row(
                                                                    children: [
                                                                      Expanded(
                                                                        child: ElevatedButton.icon(
                                                                          onPressed: () => _openManualFeeSheet(preselectedStudent: s),
                                                                          icon: const Icon(Icons.payments_outlined, size: 17),
                                                                          label: Text(l10n.tr('record_fee')),
                                                                        ),
                                                                      ),
                                                                      const SizedBox(width: 8),
                                                                      OutlinedButton.icon(
                                                                        onPressed: () => _openAdjustment(s),
                                                                        icon: const Icon(Icons.tune, size: 16),
                                                                        label: Text(l10n.tr('adjust')),
                                                                      ),
                                                                      PopupMenuButton<String>(
                                                                        tooltip: l10n.tr('edit_student'),
                                                                        icon: const Icon(Icons.more_vert),
                                                                        onSelected: (action) async {
                                                                          if (action == 'edit') {
                                                                            final saved = await showEditStudentSheet(
                                                                              context,
                                                                              student: s,
                                                                            );
                                                                            if (saved && mounted) _load();
                                                                          } else if (action == 'resend_login') {
                                                                            await confirmAndResendStudentLogin(
                                                                              context,
                                                                              ref,
                                                                              studentId: s.id,
                                                                              studentName: s.fullName,
                                                                              studentCode: s.studentCode,
                                                                            );
                                                                          } else if (action == 'inactive') {
                                                                            final changed = await confirmAndMarkStudentInactive(
                                                                              context,
                                                                              ref,
                                                                              studentId: s.id,
                                                                              studentName: s.fullName,
                                                                              studentCode: s.studentCode,
                                                                            );
                                                                            if (changed && mounted) _load();
                                                                          } else if (action == 'delete') {
                                                                            final deleted = await confirmAndDeleteStudent(
                                                                              context,
                                                                              ref,
                                                                              studentId: s.id,
                                                                              studentName: s.fullName,
                                                                              studentCode: s.studentCode,
                                                                            );
                                                                            if (deleted && mounted) _load();
                                                                          }
                                                                        },
                                                                        itemBuilder: (_) => [
                                                                          PopupMenuItem(
                                                                            value: 'edit',
                                                                            child: Row(
                                                                              children: [
                                                                                const Icon(Icons.edit_outlined, size: 18),
                                                                                const SizedBox(width: 8),
                                                                                Text(l10n.tr('edit_student')),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                          PopupMenuItem(
                                                                            value: 'resend_login',
                                                                            child: Row(
                                                                              children: [
                                                                                const Icon(Icons.chat, size: 18, color: AppColors.success),
                                                                                const SizedBox(width: 8),
                                                                                Text(
                                                                                  l10n.tr('resend_login'),
                                                                                  style: const TextStyle(color: AppColors.success),
                                                                                ),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                          PopupMenuItem(
                                                                            value: 'inactive',
                                                                            child: Row(
                                                                              children: [
                                                                                const Icon(Icons.person_off_outlined, size: 18, color: AppColors.warning),
                                                                                const SizedBox(width: 8),
                                                                                Text(
                                                                                  l10n.tr('mark_inactive'),
                                                                                  style: const TextStyle(color: AppColors.warning),
                                                                                ),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                          PopupMenuItem(
                                                                            value: 'delete',
                                                                            child: Row(
                                                                              children: [
                                                                                const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                                                                                const SizedBox(width: 8),
                                                                                Text(
                                                                                  l10n.tr('delete_student'),
                                                                                  style: const TextStyle(color: AppColors.danger),
                                                                                ),
                                                                              ],
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    ],
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                    ),
                                            ),
                                          ],
                                        ),
                                        _recentPayments.isEmpty
                                            ? EmptyState(
                                                icon: Icons.receipt_long_outlined,
                                                title: l10n.tr('no_fee_payments'),
                                              )
                                            : RefreshIndicator(
                                                onRefresh: _load,
                                                child: ListView.separated(
                                                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 88),
                                                  itemCount: _recentPayments.length,
                                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                                  itemBuilder: (context, idx) {
                                                    final p = _recentPayments[idx];
                                                    return Card(
                                                      child: ListTile(
                                                        title: Text(
                                                          p.studentName ?? 'Student',
                                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                                                        ),
                                                        subtitle: Text(
                                                          '${p.billingMonth != null ? "${Formatters.monthLabel(p.billingMonth)} · " : ""}${p.paymentMode} · ${Formatters.date(p.paymentDate)}\n${p.receiptNo}',
                                                          style: const TextStyle(fontSize: 12),
                                                        ),
                                                        isThreeLine: true,
                                                        trailing: Column(
                                                          mainAxisAlignment: MainAxisAlignment.center,
                                                          crossAxisAlignment: CrossAxisAlignment.end,
                                                          children: [
                                                            Text(
                                                              Formatters.money(p.amount, decimals: false),
                                                              style: TextStyle(
                                                                fontWeight: FontWeight.w800,
                                                                color: p.status == 'VOIDED'
                                                                    ? AppColors.textSecondary
                                                                    : AppColors.success,
                                                              ),
                                                            ),
                                                            StatusChip.forStatus(p.status),
                                                          ],
                                                        ),
                                                        onTap: () => _openPaymentViewSheet(p),
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                      ],
                                    ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtherIncomeSection() {
    if (_loadingOtherIncome) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_otherIncomeError != null) {
      return ErrorState(
        message: _otherIncomeError!,
        onRetry: _loadOtherIncome,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadOtherIncome,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 92),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.accentGold,
                  child: Icon(Icons.directions_bus, color: AppColors.primaryDark),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Other Income',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        Formatters.money(_otherIncomeTotal, decimals: false),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$_otherIncomeCount trip(s)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_otherIncomeItems.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: EmptyState(
                icon: Icons.directions_bus_outlined,
                title: 'No other trip income added yet',
                message: 'Tap "Add Trip Income" below to log extra or private trip income.',
              ),
            )
          else
            for (final item in _otherIncomeItems)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openOtherIncomeDetail(item),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                item.tripDescription,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              Formatters.money(item.amount, decimals: false),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: item.status == 'VOIDED'
                                    ? AppColors.textSecondary
                                    : AppColors.success,
                                decoration: item.status == 'VOIDED'
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              '${Formatters.date(item.incomeDate)} · ${item.paymentMode}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            StatusChip.forStatus(item.status),
                          ],
                        ),
                        if ((item.vehicleNumber?.isNotEmpty ?? false) ||
                            item.tripKms != null ||
                            (item.driverName?.isNotEmpty ?? false)) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (item.vehicleNumber?.isNotEmpty ?? false)
                                _miniMetaChip(Icons.directions_bus, item.vehicleNumber!),
                              if (item.tripKms != null)
                                _miniMetaChip(
                                  Icons.route,
                                  '${item.tripKms!.toStringAsFixed(item.tripKms! % 1 == 0 ? 0 : 1)} km',
                                ),
                              if (item.driverName?.isNotEmpty ?? false)
                                _miniMetaChip(Icons.person_outline, item.driverName!),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _miniMetaChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppColors.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ),
    );
  }
}

/// Multi-month checkbox Fee Entry sheet:
/// - Displays Student Name (never ID code)
/// - All month checkboxes can be freely selected or deselected by Admin
/// - Shows existing due status badge (PAID / PARTIAL / UNPAID / WAIVED) as a guide
class _RecordMultiMonthFeeSheet extends ConsumerStatefulWidget {
  final List<StudentRecord> students;
  final StudentRecord initialStudent;
  final String idempotencyKey;

  const _RecordMultiMonthFeeSheet({
    required this.students,
    required this.initialStudent,
    required this.idempotencyKey,
  });

  @override
  ConsumerState<_RecordMultiMonthFeeSheet> createState() =>
      _RecordMultiMonthFeeSheetState();
}

class _RecordMultiMonthFeeSheetState
    extends ConsumerState<_RecordMultiMonthFeeSheet> {
  late StudentRecord _student;
  late int _ayStartYear;
  final Set<String> _selectedNewMonths = {};
  Map<String, String> _dueStatusByYm = {};
  bool _loadingDues = false;
  bool _saving = false;
  String _mode = 'CASH';
  String _kind = 'PAYMENT';
  String _amountMode = 'PER_MONTH'; // PER_MONTH or TOTAL
  late final TextEditingController _amountCtrl;
  final _refCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _student = widget.initialStudent;
    _ayStartYear = _feeAyStart(now);
    _amountCtrl = TextEditingController(
      text: _student.assignedMonthlyFee > 0
          ? _student.assignedMonthlyFee.toStringAsFixed(0)
          : '',
    );
    _fetchStudentDueStatuses(_student.id);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _refCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchStudentDueStatuses(int studentId) async {
    setState(() {
      _loadingDues = true;
      _selectedNewMonths.clear();
      _dueStatusByYm = {};
    });
    try {
      final data = await ref
          .read(apiClientProvider)
          .get('/admin/fees/students/$studentId') as Map<String, dynamic>;
      final dues = (data['dues'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      final map = <String, String>{};
      for (final d in dues) {
        final rawMonth = d['billing_month']?.toString() ?? '';
        if (rawMonth.length >= 7) {
          final ym = rawMonth.substring(0, 7);
          final status = d['status']?.toString() ?? 'UNPAID';
          map[ym] = status;
        }
      }
      if (mounted) {
        final currentYm = Formatters.ym(DateTime.now());
        setState(() {
          _dueStatusByYm = map;
          // Pre-check current month only if not already paid; Admin can toggle any month freely.
          if (map[currentYm] != 'PAID') {
            _selectedNewMonths.add(currentYm);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        _selectedNewMonths.add(Formatters.ym(DateTime.now()));
      }
    } finally {
      if (mounted) setState(() => _loadingDues = false);
    }
  }

  void _changeAcademicYear(int delta) {
    final nextStart = _ayStartYear + delta;
    // Remap selected months to the new Academic Year so prior-year months never leak over!
    final remapped = <String>{};
    for (final ym in _selectedNewMonths) {
      final parts = ym.split('-');
      if (parts.length == 2) {
        final m = int.tryParse(parts[1]);
        if (m != null && m >= 1 && m <= 12) {
          remapped.add(_feeYmForAy(nextStart, m));
        }
      }
    }
    setState(() {
      _ayStartYear = nextStart;
      _selectedNewMonths
        ..clear()
        ..addAll(remapped);
    });
  }

  String _ymKey(int ayIndex) =>
      _feeYmForAy(_ayStartYear, _feeAyMonths[ayIndex].month);

  Color _statusColor(String? status) => switch (status) {
        'PAID' => AppColors.success,
        'PARTIAL' => AppColors.warning,
        'UNPAID' => AppColors.danger,
        'WAIVED' => AppColors.info,
        _ => AppColors.textSecondary,
      };

  Future<void> _submit() async {
    if (_selectedNewMonths.isEmpty) {
      showAppSnack(context, 'Select at least one month.', isError: true);
      return;
    }
    final amt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amt <= 0) {
      showAppSnack(context, 'Enter a valid fee amount.', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final sortedMonths = _selectedNewMonths.toList()..sort();
      final res = await ref.read(apiClientProvider).post(
        '/admin/fees/payments',
        idempotencyKey: widget.idempotencyKey,
        data: {
          'student_id': _student.id,
          'entry_kind': _kind,
          'amount': amt,
          'amount_mode': _amountMode,
          'billing_months': sortedMonths,
          'payment_mode': _mode,
          'reference_no': _refCtrl.text.trim(),
          'remarks': _remarksCtrl.text.trim(),
        },
      ) as Map<String, dynamic>;

      if (mounted) {
        Navigator.pop(context, {
          'student_name': _student.fullName,
          'total_amount': res['total_amount'] ?? amt,
          'payment_mode': _mode,
          'entry_kind': _kind,
          'reference_no': _refCtrl.text.trim(),
          'remarks': _remarksCtrl.text.trim(),
          'payments': res['payments'] ?? (res['payment'] != null ? [res['payment']] : []),
        });
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final enteredAmt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final newCount = _selectedNewMonths.length;
    final totalPreview =
        _amountMode == 'TOTAL' ? enteredAmt : (enteredAmt * newCount);
    final sortedNames =
        (_selectedNewMonths.toList()..sort()).map(Formatters.monthLabel).join(', ');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.90,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.tr('add_fee'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: _student.id,
                decoration: InputDecoration(labelText: l10n.tr('student_name')),
                items: widget.students
                    .map((s) => DropdownMenuItem(
                          value: s.id,
                          child: Text(s.fullName),
                        ))
                    .toList(),
                onChanged: (id) {
                  final match = widget.students.where((s) => s.id == id).firstOrNull;
                  if (match != null) {
                    setState(() {
                      _student = match;
                      _amountCtrl.text = match.assignedMonthlyFee > 0
                          ? match.assignedMonthlyFee.toStringAsFixed(0)
                          : '';
                    });
                    _fetchStudentDueStatuses(match.id);
                  }
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _kind,
                      decoration: InputDecoration(labelText: l10n.tr('entry_type')),
                      items: [
                        DropdownMenuItem(value: 'PAYMENT', child: Text(l10n.tr('student_fee'))),
                        DropdownMenuItem(value: 'REFUND', child: Text(l10n.tr('fee_refund'))),
                      ],
                      onChanged: (v) => setState(() => _kind = v ?? 'PAYMENT'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _mode,
                      decoration: InputDecoration(labelText: l10n.tr('mode_label')),
                      items: [
                        DropdownMenuItem(value: 'CASH', child: Text(l10n.tr('mode_cash'))),
                        DropdownMenuItem(value: 'UPI', child: Text(l10n.tr('mode_upi'))),
                        DropdownMenuItem(value: 'BANK_TRANSFER', child: Text(l10n.tr('mode_bank_transfer'))),
                        DropdownMenuItem(value: 'CHEQUE', child: Text(l10n.tr('mode_cheque'))),
                      ],
                      onChanged: (v) => setState(() => _mode = v ?? 'CASH'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    l10n.tr('ay_and_months'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppColors.primaryDark),
                  ),
                  if (_loadingDues) ...[
                    const SizedBox(width: 8),
                    const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _changeAcademicYear(-1),
                  ),
                  Text('AY ${_feeAyLabel(_ayStartYear)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _changeAcademicYear(1),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: Text(l10n.tr('all_unpaid'), style: const TextStyle(fontSize: 11.5)),
                    onPressed: () => setState(() {
                      for (int i = 0; i < _feeAyMonths.length; i++) {
                        final k = _ymKey(i);
                        if (_dueStatusByYm[k] != 'PAID' && _dueStatusByYm[k] != 'WAIVED') {
                          _selectedNewMonths.add(k);
                        }
                      }
                    }),
                  ),
                  ActionChip(
                    label: Text(l10n.tr('clear'), style: const TextStyle(fontSize: 11.5)),
                    onPressed: () => setState(() => _selectedNewMonths.clear()),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // 2-column Checkbox grid — Academic Year scoped (Apr–Mar), freely selectable!
              Container(
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _feeAyMonths.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 2.9,
                    crossAxisSpacing: 2,
                    mainAxisSpacing: 2,
                  ),
                  itemBuilder: (_, idx) {
                    final m = _feeAyMonths[idx];
                    final ym = _ymKey(idx);
                    final calYear = m.month >= 4 ? _ayStartYear : _ayStartYear + 1;
                    final status = _dueStatusByYm[ym];
                    final isPaid = status == 'PAID';
                    final checked = _selectedNewMonths.contains(ym);
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() {
                        if (checked) {
                          _selectedNewMonths.remove(ym);
                        } else {
                          _selectedNewMonths.add(ym);
                        }
                      }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: checked
                              ? AppColors.primary.withValues(alpha: 0.08)
                              : (isPaid
                                  ? AppColors.successBg.withValues(alpha: 0.45)
                                  : Colors.transparent),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              visualDensity: VisualDensity.compact,
                              fillColor: WidgetStateProperty.resolveWith((states) {
                                if (states.contains(WidgetState.selected)) {
                                  return AppColors.primary;
                                }
                                return null;
                              }),
                              checkColor: Colors.white,
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  _selectedNewMonths.add(ym);
                                } else {
                                  _selectedNewMonths.remove(ym);
                                }
                              }),
                            ),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m.name} $calYear',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: checked ? FontWeight.w800 : FontWeight.w600,
                                      color: isPaid ? AppColors.success : AppColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (status != null)
                                    Text(
                                      status,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: _statusColor(status),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _amountMode == 'TOTAL'
                            ? 'Total Amount (₹)'
                            : 'Amount per Month (₹)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'PER_MONTH', label: Text('Per Mo', style: TextStyle(fontSize: 11.5))),
                      ButtonSegment(value: 'TOTAL', label: Text('Total', style: TextStyle(fontSize: 11.5))),
                    ],
                    selected: {_amountMode},
                    onSelectionChanged: (s) => setState(() => _amountMode = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.accent),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$newCount month(s) selected · Total: ${Formatters.money(totalPreview)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                    if (newCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          sortedNames,
                          style: const TextStyle(fontSize: 11.5, color: AppColors.warning),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _refCtrl,
                decoration: const InputDecoration(labelText: 'Reference / UTR / Cheque No.'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _remarksCtrl,
                decoration: const InputDecoration(labelText: 'Remarks (optional)'),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: (_saving || _selectedNewMonths.isEmpty) ? null : _submit,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(_saving ? 'Saving...' : 'Save Fee & View Details'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Clean View Mode shown immediately after saving a fee payment (and when tapping any Recent Payment)
class _FeeDetailsViewSheet extends ConsumerWidget {
  final String studentName;
  final double totalAmount;
  final String paymentMode;
  final String entryKind;
  final String? referenceNo;
  final String? remarks;
  final List<FeePayment> payments;
  final bool isJustSaved;
  final VoidCallback? onVoid;

  const _FeeDetailsViewSheet({
    required this.studentName,
    required this.totalAmount,
    required this.paymentMode,
    required this.entryKind,
    this.referenceNo,
    this.remarks,
    required this.payments,
    this.isJustSaved = false,
    this.onVoid,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Banner header
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isJustSaved ? AppColors.successBg : AppColors.cream,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isJustSaved ? AppColors.success : AppColors.accent,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: isJustSaved ? AppColors.success : AppColors.primary,
                        child: Icon(
                          isJustSaved ? Icons.check : Icons.receipt_long,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isJustSaved ? 'Fee Details Saved' : 'Fee Payment Details',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: isJustSaved ? AppColors.success : AppColors.primaryDark,
                              ),
                            ),
                            Text(
                              studentName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        InfoRow(label: 'Student Name', value: studentName, icon: Icons.person_outline),
                        InfoRow(
                          label: 'Total Amount',
                          value: Formatters.money(totalAmount),
                          icon: Icons.currency_rupee,
                        ),
                        InfoRow(label: 'Entry Type', value: entryKind, icon: Icons.swap_horiz),
                        InfoRow(label: 'Payment Mode', value: paymentMode, icon: Icons.payments_outlined),
                        if (referenceNo != null && referenceNo!.isNotEmpty)
                          InfoRow(label: 'Reference / UTR', value: referenceNo!, icon: Icons.tag),
                        if (remarks != null && remarks!.isNotEmpty)
                          InfoRow(label: 'Remarks', value: remarks!, icon: Icons.notes),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Receipts (${payments.length})',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 8),
                for (final p in payments)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.billingMonth != null
                                      ? Formatters.monthLabel(p.billingMonth)
                                      : 'On Account',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                ),
                              ),
                              StatusChip.forStatus(p.status),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                '${p.receiptNo} · ${Formatters.date(p.paymentDate)}',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                              const Spacer(),
                              Text(
                                Formatters.money(p.amount),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.success,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => downloadAndOpenFile(
                                  context: context,
                                  api: ref.read(apiClientProvider),
                                  path: '/admin/fees/receipts/${p.id}/pdf',
                                ),
                                icon: const Icon(Icons.picture_as_pdf, size: 16),
                                label: const Text('View PDF'),
                              ),
                              const SizedBox(width: 8),
                              IconButton.outlined(
                                tooltip: 'Share Receipt',
                                onPressed: () => downloadAndOpenFile(
                                  context: context,
                                  api: ref.read(apiClientProvider),
                                  path: '/admin/fees/receipts/${p.id}/pdf',
                                  shareInstead: true,
                                ),
                                icon: const Icon(Icons.share, size: 17),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (onVoid != null) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          onVoid!();
                        },
                        icon: const Icon(Icons.cancel_outlined, size: 17),
                        label: const Text('Void'),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddOtherIncomeSheet extends ConsumerStatefulWidget {
  final String idempotencyKey;
  const _AddOtherIncomeSheet({required this.idempotencyKey});

  @override
  ConsumerState<_AddOtherIncomeSheet> createState() =>
      _AddOtherIncomeSheetState();
}

class _AddOtherIncomeSheetState extends ConsumerState<_AddOtherIncomeSheet> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _dateCtrl = TextEditingController(text: Formatters.ymd(DateTime.now()));
  final _vehicleCtrl = TextEditingController();
  final _kmsCtrl = TextEditingController();
  final _driverCtrl = TextEditingController();
  final _partyCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _mode = 'CASH';
  bool _saving = false;

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _dateCtrl.dispose();
    _vehicleCtrl.dispose();
    _kmsCtrl.dispose();
    _driverCtrl.dispose();
    _partyCtrl.dispose();
    _refCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_dateCtrl.text.trim()) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null && mounted) {
      setState(() => _dateCtrl.text = Formatters.ymd(picked));
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final kmsText = _kmsCtrl.text.trim();
    final kms = kmsText.isNotEmpty ? double.tryParse(kmsText) : null;

    setState(() => _saving = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/admin/other-income',
        idempotencyKey: widget.idempotencyKey,
        data: {
          'trip_description': _descCtrl.text.trim(),
          'amount': amount,
          'income_date': _dateCtrl.text.trim(),
          'payment_mode': _mode,
          if (_vehicleCtrl.text.trim().isNotEmpty)
            'vehicle_number': _vehicleCtrl.text.trim(),
          'trip_kms': ?kms,
          if (_driverCtrl.text.trim().isNotEmpty)
            'driver_name': _driverCtrl.text.trim(),
          if (_partyCtrl.text.trim().isNotEmpty)
            'party_name': _partyCtrl.text.trim(),
          if (_refCtrl.text.trim().isNotEmpty)
            'reference_no': _refCtrl.text.trim(),
          if (_notesCtrl.text.trim().isNotEmpty)
            'notes': _notesCtrl.text.trim(),
        },
      ) as Map<String, dynamic>;
      final item = OtherIncomeItem.fromJson(res['item'] as Map<String, dynamic>);
      if (mounted) Navigator.pop(context, item);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, e.toString(), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          14,
          18,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9,
          ),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.tr('add_trip_income'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: _saving ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Text(
                    'Trip description and income amount are required. All other fields are optional.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descCtrl,
                    enabled: !_saving,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: l10n.tr('trip_description_req'),
                      hintText: 'e.g. Marriage Charter — Surat to Vadodara',
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? l10n.tr('required_field')
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _amountCtrl,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: l10n.tr('income_amount_req'),
                            hintText: 'e.g. 5000',
                          ),
                          validator: (v) {
                            final n = double.tryParse((v ?? '').trim());
                            if (n == null || n <= 0) {
                              return l10n.tr('required_field');
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _dateCtrl,
                          enabled: !_saving,
                          readOnly: true,
                          onTap: _saving ? null : _pickDate,
                          decoration: InputDecoration(
                            labelText: l10n.tr('trip_date'),
                            suffixIcon: const Icon(Icons.calendar_today, size: 17),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _mode,
                    decoration: InputDecoration(labelText: l10n.tr('payment_mode')),
                    items: [
                      DropdownMenuItem(value: 'CASH', child: Text(l10n.tr('mode_cash'))),
                      DropdownMenuItem(value: 'UPI', child: Text(l10n.tr('mode_upi'))),
                      DropdownMenuItem(value: 'BANK_TRANSFER', child: Text(l10n.tr('mode_bank_transfer'))),
                      DropdownMenuItem(value: 'CHEQUE', child: Text(l10n.tr('mode_cheque'))),
                    ],
                    onChanged: _saving
                        ? null
                        : (v) => setState(() => _mode = v ?? 'CASH'),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.tr('other_income'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _vehicleCtrl,
                          enabled: !_saving,
                          decoration: InputDecoration(
                            labelText: l10n.tr('vehicle_number'),
                            hintText: 'GJ-05-XX-1234',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _kmsCtrl,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: l10n.tr('trip_kms'),
                            hintText: 'e.g. 120',
                          ),
                          validator: (v) {
                            final t = (v ?? '').trim();
                            if (t.isEmpty) return null;
                            final n = double.tryParse(t);
                            if (n == null || n < 0) return l10n.tr('required_field');
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _driverCtrl,
                          enabled: !_saving,
                          decoration: InputDecoration(
                            labelText: l10n.tr('driver_name'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _partyCtrl,
                          enabled: !_saving,
                          decoration: InputDecoration(
                            labelText: l10n.tr('party_client_name'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: l10n.tr('reference_utr'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesCtrl,
                    enabled: !_saving,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: l10n.tr('notes'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(_saving ? 'Saving...' : 'Save Other Income'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OtherIncomeDetailSheet extends StatelessWidget {
  final OtherIncomeItem item;
  final VoidCallback? onVoid;

  const _OtherIncomeDetailSheet({required this.item, this.onVoid});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.tripDescription,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                StatusChip.forStatus(item.status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              Formatters.money(item.amount),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: item.status == 'VOIDED'
                    ? AppColors.textSecondary
                    : AppColors.success,
              ),
            ),
            const Divider(height: 20),
            InfoRow(label: 'Date', value: Formatters.date(item.incomeDate)),
            InfoRow(label: 'Payment Mode', value: item.paymentMode),
            if (item.vehicleNumber?.isNotEmpty ?? false)
              InfoRow(label: 'Vehicle No.', value: item.vehicleNumber!),
            if (item.tripKms != null)
              InfoRow(
                label: 'Trip Kms',
                value: '${item.tripKms!.toStringAsFixed(item.tripKms! % 1 == 0 ? 0 : 1)} km',
              ),
            if (item.driverName?.isNotEmpty ?? false)
              InfoRow(label: 'Driver Name', value: item.driverName!),
            if (item.partyName?.isNotEmpty ?? false)
              InfoRow(label: 'Party / Client', value: item.partyName!),
            if (item.referenceNo?.isNotEmpty ?? false)
              InfoRow(label: 'Reference No.', value: item.referenceNo!),
            if (item.notes?.isNotEmpty ?? false)
              InfoRow(label: 'Notes', value: item.notes!),
            if (item.voidReason?.isNotEmpty ?? false)
              InfoRow(label: 'Void Reason', value: item.voidReason!),
            const SizedBox(height: 14),
            Row(
              children: [
                if (onVoid != null) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      onVoid!();
                    },
                    icon: const Icon(Icons.cancel_outlined, size: 17),
                    label: const Text('Void'),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
