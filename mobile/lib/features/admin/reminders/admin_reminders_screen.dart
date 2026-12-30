import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

/// Academic Year order (April -> March), matching VR Travels / Indian college sessions.
const List<({int month, String label})> _ayMonths = [
  (month: 4, label: 'Apr'),
  (month: 5, label: 'May'),
  (month: 6, label: 'Jun'),
  (month: 7, label: 'Jul'),
  (month: 8, label: 'Aug'),
  (month: 9, label: 'Sep'),
  (month: 10, label: 'Oct'),
  (month: 11, label: 'Nov'),
  (month: 12, label: 'Dec'),
  (month: 1, label: 'Jan'),
  (month: 2, label: 'Feb'),
  (month: 3, label: 'Mar'),
];

int _currentAcademicStartYear(DateTime now) =>
    now.month >= 4 ? now.year : now.year - 1;

String _formatAcademicYear(int startYear) =>
    '$startYear-${((startYear + 1) % 100).toString().padLeft(2, '0')}';

String _ymForAyMonth(int startYear, int month) {
  final y = month >= 4 ? startYear : startYear + 1;
  return '$y-${month.toString().padLeft(2, '0')}';
}

class AdminRemindersScreen extends ConsumerStatefulWidget {
  const AdminRemindersScreen({super.key});

  @override
  ConsumerState<AdminRemindersScreen> createState() =>
      _AdminRemindersScreenState();
}

class _AdminRemindersScreenState extends ConsumerState<AdminRemindersScreen> {
  late int _ayStartYear;
  final Set<String> _selectedMonths = {};
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _history = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _ayStartYear = _currentAcademicStartYear(now);
    _selectedMonths.add(Formatters.ym(now));
    _load();
  }

  String get _academicYearLabel => _formatAcademicYear(_ayStartYear);

  List<String> get _sortedMonths {
    final validSet = {
      for (final m in _ayMonths) _ymForAyMonth(_ayStartYear, m.month),
    };
    return (_selectedMonths.where(validSet.contains).toList()..sort());
  }

  String get _monthsLabel {
    final sorted = _sortedMonths;
    if (sorted.isEmpty) return 'No months selected';
    return sorted.map(Formatters.monthLabel).join(', ');
  }

  void _changeAcademicYear(int delta) {
    final nextStart = _ayStartYear + delta;
    // Remap checked month positions into the NEW academic year so old-year months never leak over!
    final remapped = <String>{};
    for (final ym in _selectedMonths) {
      final parts = ym.split('-');
      if (parts.length == 2) {
        final m = int.tryParse(parts[1]);
        if (m != null && m >= 1 && m <= 12) {
          remapped.add(_ymForAyMonth(nextStart, m));
        }
      }
    }
    setState(() {
      _ayStartYear = nextStart;
      _selectedMonths
        ..clear()
        ..addAll(remapped);
      _students = [];
    });
    _load();
  }

  Future<void> _load() async {
    final activeMonths = _sortedMonths;
    if (activeMonths.isEmpty) {
      setState(() {
        _loading = false;
        _error = null;
        _students = [];
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final res = await Future.wait([
        api.get('/admin/reminders/students', query: {
          'academic_year': _academicYearLabel,
          'billing_months': activeMonths.join(','),
        }),
        api.get('/admin/reminders/history'),
      ]);
      _students = ((res[0] as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      _history = ((res[1] as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleMonth(String ym) {
    setState(() {
      if (_selectedMonths.contains(ym)) {
        _selectedMonths.remove(ym);
      } else {
        _selectedMonths.add(ym);
      }
    });
    _load();
  }

  Future<void> _sendReminderSheet(List<Map<String, dynamic>> pendingStudents) async {
    final months = _sortedMonths;
    if (months.isEmpty) {
      showAppSnack(context, 'Select at least one month first.', isError: true);
      return;
    }
    if (pendingStudents.isEmpty) {
      showAppSnack(
        context,
        'All students have already paid for the selected month(s) in AY $_academicYearLabel.',
      );
      return;
    }

    final ayLabel = _academicYearLabel;
    final titleCtrl = TextEditingController(
      text: 'VR Travels Fee Reminder (AY $ayLabel) — $_monthsLabel',
    );
    final msgCtrl = TextEditingController(
      text: 'Dear {{name}}, your bus fee of {{amount}} for {{month}} is pending (Due: {{due_date}}). Please pay at your earliest convenience. — VR Travels',
    );
    final targetIds = pendingStudents
        .map((s) => (s['student_id'] as num).toInt())
        .toList();

    bool sending = false;
    final l10n = AppL10n(ref.read(appLanguageProvider));
    final sent = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !sending,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 18,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Send to ${pendingStudents.length} Pending Student(s)',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.tr('close'),
                        icon: const Icon(Icons.close),
                        onPressed: sending ? null : () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  Text(
                    'AY $ayLabel · $_monthsLabel\nStudents who already paid for this academic year selection will be skipped.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    enabled: !sending,
                    decoration: InputDecoration(labelText: l10n.tr('notification_title')),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: msgCtrl,
                    enabled: !sending,
                    maxLines: 4,
                    decoration: InputDecoration(labelText: l10n.tr('message_label')),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Placeholders: {{name}}, {{amount}}, {{month}}, {{due_date}}',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    icon: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.notifications_active),
                    label: Text(
                      sending
                          ? l10n.tr('sending')
                          : l10n.tr('send_reminder_btn'),
                    ),
                    onPressed: sending
                        ? null
                        : () async {
                            setS(() => sending = true);
                            try {
                              final out = await ref.read(apiClientProvider).post(
                                '/admin/reminders/send',
                                data: {
                                  'academic_year': ayLabel,
                                  'billing_months': months,
                                  'student_ids': targetIds,
                                  'title': titleCtrl.text.trim(),
                                  'message': msgCtrl.text.trim(),
                                },
                              ) as Map<String, dynamic>;
                              if (ctx.mounted) Navigator.pop(ctx, out);
                            } catch (e) {
                              if (ctx.mounted) {
                                setS(() => sending = false);
                                showAppSnack(ctx, e.toString(), isError: true);
                              }
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (sent != null && mounted) {
      await _load();
      if (mounted) {
        final skipped = sent['total_skipped_paid'] ?? 0;
        final failed = sent['total_failed'] ?? 0;
        showAppSnack(
          context,
          'AY $ayLabel · Sent to ${sent['total_targeted']} pending · Skipped $skipped paid · Push: ${sent['total_push_sent']} · Failed: $failed',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final activeMonths = _sortedMonths;
    final pendingStudents = _students
        .where((s) => ((s['pending_amount'] as num?)?.toDouble() ?? 0) > 0)
        .toList();
    final paidStudents = _students.length - pendingStudents.length;

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: TabBar(
              indicatorColor: AppColors.accent,
              labelColor: AppColors.primary,
              tabs: [
                Tab(text: l10n.tr('send_reminders_tab')),
                Tab(text: l10n.tr('history_tab')),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
                    children: [
                      // Academic Year + Month Checkbox Selector Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.tr('ay_and_months'),
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.chevron_left),
                                    onPressed: () => _changeAcademicYear(-1),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.cream,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: AppColors.accent),
                                    ),
                                    child: Text(
                                      'AY $_academicYearLabel',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.chevron_right),
                                    onPressed: () => _changeAcademicYear(1),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n.trf('ay_only_pending_hint', {'ay': _academicYearLabel}),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: _ayMonths.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  childAspectRatio: 2.1,
                                  crossAxisSpacing: 6,
                                  mainAxisSpacing: 6,
                                ),
                                itemBuilder: (_, idx) {
                                  final m = _ayMonths[idx];
                                  final ym = _ymForAyMonth(_ayStartYear, m.month);
                                  final calYear = m.month >= 4 ? _ayStartYear : _ayStartYear + 1;
                                  final checked = _selectedMonths.contains(ym);
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _toggleMonth(ym),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: checked
                                            ? AppColors.primary.withValues(alpha: 0.1)
                                            : AppColors.canvas,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: checked
                                              ? AppColors.primary
                                              : AppColors.border,
                                          width: checked ? 1.5 : 1,
                                        ),
                                      ),
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Row(
                                        children: [
                                          Checkbox(
                                            value: checked,
                                            visualDensity: VisualDensity.compact,
                                            activeColor: AppColors.primary,
                                            onChanged: (_) => _toggleMonth(ym),
                                          ),
                                          Expanded(
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  l10n.monthShort(m.month),
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: checked
                                                        ? FontWeight.w800
                                                        : FontWeight.w600,
                                                    color: checked
                                                        ? AppColors.primaryDark
                                                        : AppColors.textPrimary,
                                                  ),
                                                ),
                                                Text(
                                                  '$calYear',
                                                  style: const TextStyle(
                                                    fontSize: 9.5,
                                                    color: AppColors.textSecondary,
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
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      activeMonths.isEmpty
                                          ? l10n.tr('tick_one_month')
                                          : 'AY $_academicYearLabel · ${pendingStudents.length} ${l10n.tr('pending_label')} · $paidStudents ${l10n.tr('paid_label')}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: pendingStudents.isNotEmpty
                                            ? AppColors.danger
                                            : AppColors.success,
                                      ),
                                    ),
                                  ),
                                  if (activeMonths.isNotEmpty)
                                    TextButton(
                                      onPressed: () {
                                        setState(() => _selectedMonths.clear());
                                        _load();
                                      },
                                      child: Text(l10n.tr('clear')),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ElevatedButton.icon(
                                onPressed: (_loading ||
                                        activeMonths.isEmpty ||
                                        pendingStudents.isEmpty)
                                    ? null
                                    : () => _sendReminderSheet(pendingStudents),
                                icon: const Icon(Icons.notifications_active),
                                label: Text(
                                  pendingStudents.isEmpty
                                      ? l10n.tr('no_pending_students')
                                      : l10n.trf('send_reminder_to_n', {'n': pendingStudents.length}),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_error != null)
                        ErrorState(message: _error!, onRetry: _load)
                      else if (activeMonths.isEmpty)
                        EmptyState(
                          icon: Icons.calendar_month_outlined,
                          title: l10n.trf('select_month_title', {'ay': _academicYearLabel}),
                          message: l10n.tr('select_month_msg'),
                        )
                      else if (_students.isEmpty)
                        EmptyState(
                          icon: Icons.school_outlined,
                          title: l10n.tr('no_approved_students'),
                        )
                      else ...[
                        Text(
                          '${l10n.tr('fee_status_title')} — AY $_academicYearLabel (${_students.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final s in _students) ...[
                          _buildStudentCard(s, l10n),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ],
                  ),
                ),
                _history.isEmpty
                    ? EmptyState(
                        icon: Icons.history,
                        title: l10n.tr('no_reminders_sent'),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _history.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final h = _history[idx];
                            final ay = h['academic_year']?.toString() ?? '';
                            return Card(
                              child: ListTile(
                                title: Text(
                                  h['title']?.toString() ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                subtitle: Text(
                                  '${ay.isNotEmpty ? "AY $ay · " : ""}Sent: ${h['total_targeted']} · Push: ${h['total_push_sent']} · Failed: ${h['total_failed']} · No Token: ${h['total_no_token']}\n${Formatters.dateTime(h['created_at']?.toString())}',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                                isThreeLine: true,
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
    );
  }

  Widget _buildStudentCard(Map<String, dynamic> s, AppL10n l10n) {
    final pending = (s['pending_amount'] as num?)?.toDouble() ?? 0;
    final isPending = pending > 0;
    final status = s['due_status']?.toString() ?? (isPending ? 'UNPAID' : 'PAID');
    final pendingMonths = (s['pending_months'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .toList();
    final hasToken = s['has_push_token'] == true;
    final ay = s['academic_year']?.toString() ?? _academicYearLabel;

    return Card(
      color: isPending ? Colors.white : AppColors.successBg.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          children: [
            Icon(
              isPending ? Icons.pending_actions : Icons.check_circle,
              color: isPending ? AppColors.danger : AppColors.success,
              size: 26,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s['full_name']?.toString() ?? '',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      StatusChip.forStatus(status),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isPending
                        ? '${l10n.tr('pending_label')}: ${Formatters.money(pending, decimals: false)} (${pendingMonths.join(', ')})'
                        : l10n.trf('paid_skip_notice', {'ay': ay}),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isPending ? AppColors.danger : AppColors.success,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'AY $ay · ${s['phone_number'] ?? ''} · ${hasToken ? l10n.tr('push_ready') : l10n.tr('in_app_only')}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (isPending)
              IconButton(
                tooltip: 'Send reminder to this student',
                icon: const Icon(Icons.send_rounded, color: AppColors.accent),
                onPressed: () => _sendReminderSheet([s]),
              ),
          ],
        ),
      ),
    );
  }
}
