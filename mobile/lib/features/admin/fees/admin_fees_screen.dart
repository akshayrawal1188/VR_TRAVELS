import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_downloader.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

const List<String> _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class AdminFeesScreen extends ConsumerStatefulWidget {
  const AdminFeesScreen({super.key});

  @override
  ConsumerState<AdminFeesScreen> createState() => _AdminFeesScreenState();
}

class _AdminFeesScreenState extends ConsumerState<AdminFeesScreen> {
  final _uuid = const Uuid();
  bool _loading = true;
  String? _error;
  String _search = '';
  List<StudentRecord> _students = [];
  List<FeePayment> _recentPayments = [];

  @override
  void initState() {
    super.initState();
    _load();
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
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _students.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _openManualFeeSheet(),
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Fee'),
            )
          : null,
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            Container(
              color: Colors.white,
              child: const TabBar(
                indicatorColor: AppColors.accent,
                labelColor: AppColors.primary,
                tabs: [
                  Tab(text: 'Approved Students'),
                  Tab(text: 'Recent Payments'),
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
                                          decoration: const InputDecoration(
                                            hintText: 'Search approved students...',
                                            prefixIcon: Icon(Icons.search),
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
                                        label: const Text('Gen Dues'),
                                      ),
                                    ],
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                                  child: Row(
                                    children: [
                                      Icon(Icons.verified_user, size: 14, color: AppColors.success),
                                      SizedBox(width: 6),
                                      Text(
                                        'Only students with APPROVED admissions are shown here.',
                                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: _students.isEmpty
                                      ? const EmptyState(
                                          icon: Icons.school_outlined,
                                          title: 'No approved students yet',
                                          message: 'Approve an admission form first to record fees.',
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
                                                              label: const Text('Record Fee'),
                                                            ),
                                                          ),
                                                          const SizedBox(width: 8),
                                                          OutlinedButton.icon(
                                                            onPressed: () => _openAdjustment(s),
                                                            icon: const Icon(Icons.tune, size: 16),
                                                            label: const Text('Adjust'),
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
                                ? const EmptyState(
                                    icon: Icons.receipt_long_outlined,
                                    title: 'No fee payments yet',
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
    );
  }
}

/// Multi-month checkbox Fee Entry sheet:
/// - Displays Student Name (never ID code)
/// - Already-PAID months stay CHECKED & LOCKED (cannot be unchecked!)
/// - New selected unpaid months are submitted cleanly to the backend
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
  late int _year;
  final Set<String> _paidMonths = {}; // LOCKED checked — cannot be unchecked!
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
    _year = now.year;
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
      _paidMonths.clear();
      _selectedNewMonths.clear();
      _dueStatusByYm = {};
    });
    try {
      final data = await ref
          .read(apiClientProvider)
          .get('/admin/fees/students/$studentId') as Map<String, dynamic>;
      final dues = (data['dues'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      final map = <String, String>{};
      final paidSet = <String>{};
      for (final d in dues) {
        final rawMonth = d['billing_month']?.toString() ?? '';
        if (rawMonth.length >= 7) {
          final ym = rawMonth.substring(0, 7);
          final status = d['status']?.toString() ?? 'UNPAID';
          map[ym] = status;
          if (status == 'PAID') {
            paidSet.add(ym);
          }
        }
      }
      if (mounted) {
        final currentYm = Formatters.ym(DateTime.now());
        setState(() {
          _dueStatusByYm = map;
          _paidMonths
            ..clear()
            ..addAll(paidSet);
          // Pre-check current month ONLY if not already paid
          if (!paidSet.contains(currentYm)) {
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

  String _ymKey(int monthIndex1Based) =>
      '$_year-${monthIndex1Based.toString().padLeft(2, '0')}';

  Color _statusColor(String? status) => switch (status) {
        'PAID' => AppColors.success,
        'PARTIAL' => AppColors.warning,
        'UNPAID' => AppColors.danger,
        'WAIVED' => AppColors.info,
        _ => AppColors.textSecondary,
      };

  Future<void> _submit() async {
    if (_selectedNewMonths.isEmpty) {
      showAppSnack(context, 'Select at least one unpaid month.', isError: true);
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
    final enteredAmt = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    final newCount = _selectedNewMonths.length;
    final paidInYear = [
      for (int m = 1; m <= 12; m++)
        if (_paidMonths.contains(_ymKey(m))) _ymKey(m),
    ].length;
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
              const Text(
                'Add Fee Entry',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: _student.id,
                decoration: const InputDecoration(labelText: 'Student Name'),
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
                      decoration: const InputDecoration(labelText: 'Entry Type'),
                      items: const [
                        DropdownMenuItem(value: 'PAYMENT', child: Text('Fee Payment')),
                        DropdownMenuItem(value: 'REFUND', child: Text('Refund')),
                      ],
                      onChanged: (v) => setState(() => _kind = v ?? 'PAYMENT'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _mode,
                      decoration: const InputDecoration(labelText: 'Mode'),
                      items: const [
                        DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                        DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                        DropdownMenuItem(value: 'BANK_TRANSFER', child: Text('Bank')),
                        DropdownMenuItem(value: 'CHEQUE', child: Text('Cheque')),
                      ],
                      onChanged: (v) => setState(() => _mode = v ?? 'CASH'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    'Select Month(s)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.primaryDark),
                  ),
                  if (_loadingDues) ...[
                    const SizedBox(width: 8),
                    const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(() => _year--),
                  ),
                  Text('$_year', style: const TextStyle(fontWeight: FontWeight.w800)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(() => _year++),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                children: [
                  ActionChip(
                    label: const Text('All Unpaid', style: TextStyle(fontSize: 11.5)),
                    onPressed: () => setState(() {
                      for (int m = 1; m <= 12; m++) {
                        final k = _ymKey(m);
                        if (!_paidMonths.contains(k) && _dueStatusByYm[k] != 'WAIVED') {
                          _selectedNewMonths.add(k);
                        }
                      }
                    }),
                  ),
                  ActionChip(
                    label: const Text('Clear New', style: TextStyle(fontSize: 11.5)),
                    onPressed: () => setState(() => _selectedNewMonths.clear()),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // 2-column Checkbox grid — PAID months stay CHECKED & LOCKED!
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
                  itemCount: 12,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 3.05,
                    crossAxisSpacing: 2,
                    mainAxisSpacing: 2,
                  ),
                  itemBuilder: (_, idx) {
                    final mNum = idx + 1;
                    final ym = _ymKey(mNum);
                    final isPaid = _paidMonths.contains(ym);
                    final checked = isPaid || _selectedNewMonths.contains(ym);
                    final status = _dueStatusByYm[ym];
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: isPaid
                          ? null
                          : () => setState(() {
                                if (_selectedNewMonths.contains(ym)) {
                                  _selectedNewMonths.remove(ym);
                                } else {
                                  _selectedNewMonths.add(ym);
                                }
                              }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isPaid ? AppColors.successBg.withValues(alpha: 0.6) : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              visualDensity: VisualDensity.compact,
                              fillColor: WidgetStateProperty.resolveWith((states) {
                                if (isPaid) return AppColors.success;
                                if (states.contains(WidgetState.selected)) {
                                  return AppColors.primary;
                                }
                                return null;
                              }),
                              checkColor: Colors.white,
                              onChanged: isPaid
                                  ? null // Permanently locked checked for paid months!
                                  : (v) => setState(() {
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
                                    _monthNames[idx],
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: checked ? FontWeight.w800 : FontWeight.w600,
                                      color: isPaid ? AppColors.success : AppColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (status != null)
                                    Row(
                                      children: [
                                        if (isPaid)
                                          const Padding(
                                            padding: EdgeInsets.only(right: 2),
                                            child: Icon(Icons.lock, size: 9, color: AppColors.success),
                                          ),
                                        Text(
                                          isPaid ? 'PAID (LOCKED)' : status,
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: _statusColor(status),
                                          ),
                                        ),
                                      ],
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
                      '$newCount new month(s) selected · Total: ${Formatters.money(totalPreview)}',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primaryDark),
                    ),
                    if (paidInYear > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '$paidInYear month(s) already paid in $_year (kept checked & locked)',
                          style: const TextStyle(fontSize: 11, color: AppColors.success, fontWeight: FontWeight.w600),
                        ),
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
