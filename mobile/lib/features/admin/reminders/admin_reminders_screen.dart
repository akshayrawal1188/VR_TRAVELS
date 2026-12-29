import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

class AdminRemindersScreen extends ConsumerStatefulWidget {
  const AdminRemindersScreen({super.key});

  @override
  ConsumerState<AdminRemindersScreen> createState() =>
      _AdminRemindersScreenState();
}

class _AdminRemindersScreenState extends ConsumerState<AdminRemindersScreen> {
  final String _billingMonth = Formatters.ym(DateTime.now());
  String _statusFilter = 'ALL';
  String _search = '';
  bool _loading = true;
  String? _error;
  List<ReminderStudent> _students = [];
  List<Map<String, dynamic>> _history = [];
  final Set<int> _selectedIds = {};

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
      final api = ref.read(apiClientProvider);
      final res = await Future.wait([
        api.get('/admin/reminders/students', query: {
          'billing_month': _billingMonth,
          if (_statusFilter != 'ALL') 'status': _statusFilter,
          if (_search.isNotEmpty) 'q': _search,
        }),
        api.get('/admin/reminders/history'),
      ]);
      _students = ((res[0] as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
          .map((e) => ReminderStudent.fromJson(e as Map<String, dynamic>))
          .toList();
      _history = ((res[1] as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      _selectedIds.removeWhere((id) => !_students.any((s) => s.studentId == id));
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendReminderSheet(List<int> targetIds) async {
    if (targetIds.isEmpty) return;
    final titleCtrl = TextEditingController(
      text: 'VR Travels Fee Reminder — ${Formatters.monthLabel(_billingMonth)}',
    );
    final msgCtrl = TextEditingController(
      text: 'Dear {{name}}, your bus fee of {{amount}} for {{month}} is pending (Due: {{due_date}}). Please pay at your earliest convenience. — VR Travels',
    );

    bool sending = false;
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
                          'Send Reminder to ${targetIds.length} Student(s)',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: sending ? null : () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Sends both Firebase push notification and in-app alert. Placeholders: {{name}}, {{amount}}, {{month}}, {{due_date}}',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    enabled: !sending,
                    decoration: const InputDecoration(labelText: 'Notification Title'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: msgCtrl,
                    enabled: !sending,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Message Template'),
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
                          ? 'Sending...'
                          : 'Trigger Push + In-App Notification',
                    ),
                    onPressed: sending
                        ? null
                        : () async {
                            setS(() => sending = true);
                            try {
                              final out = await ref.read(apiClientProvider).post(
                                '/admin/reminders/send',
                                data: {
                                  'student_ids': targetIds,
                                  'billing_month': _billingMonth,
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
      _selectedIds.clear();
      await _load();
      if (mounted) {
        showAppSnack(
          context,
          'Sent to ${sent['total_targeted']} student(s) · Push sent: ${sent['total_push_sent']} · No token: ${sent['total_no_token']}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: Colors.white,
            child: const TabBar(
              indicatorColor: AppColors.accent,
              labelColor: AppColors.primary,
              tabs: [
                Tab(text: 'Students'),
                Tab(text: 'Reminder History'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                Scaffold(
                  backgroundColor: Colors.transparent,
                  floatingActionButton: _selectedIds.isNotEmpty
                      ? FloatingActionButton.extended(
                          onPressed: () => _sendReminderSheet(_selectedIds.toList()),
                          backgroundColor: AppColors.accent,
                          foregroundColor: Colors.white,
                          icon: const Icon(Icons.send),
                          label: Text('Remind (${_selectedIds.length})'),
                        )
                      : null,
                  body: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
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
                            TextButton(
                              onPressed: () {
                                setState(() {
                                  final unpaid = _students
                                      .where((s) => s.pendingAmount > 0)
                                      .map((s) => s.studentId);
                                  if (unpaid.isNotEmpty) {
                                    _selectedIds
                                      ..clear()
                                      ..addAll(unpaid);
                                  } else {
                                    _selectedIds
                                      ..clear()
                                      ..addAll(_students.map((s) => s.studentId));
                                  }
                                });
                              },
                              child: const Text('Select Unpaid'),
                            ),
                          ],
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        child: Row(
                          children: [
                            for (final f in ['ALL', 'UNPAID', 'PARTIAL', 'OVERDUE', 'PAID'])
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(f),
                                  selected: _statusFilter == f,
                                  onSelected: (_) {
                                    setState(() => _statusFilter = f);
                                    _load();
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _loading
                            ? const Center(child: CircularProgressIndicator())
                            : _error != null
                                ? ErrorState(message: _error!, onRetry: _load)
                                : _students.isEmpty
                                    ? const EmptyState(
                                        icon: Icons.notifications_none,
                                        title: 'No approved students match filter',
                                      )
                                    : RefreshIndicator(
                                        onRefresh: _load,
                                        child: ListView.separated(
                                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 88),
                                          itemCount: _students.length,
                                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                                          itemBuilder: (_, idx) {
                                            final s = _students[idx];
                                            final checked = _selectedIds.contains(s.studentId);
                                            return Card(
                                              child: CheckboxListTile(
                                                value: checked,
                                                controlAffinity: ListTileControlAffinity.leading,
                                                onChanged: (v) {
                                                  setState(() {
                                                    if (v == true) {
                                                      _selectedIds.add(s.studentId);
                                                    } else {
                                                      _selectedIds.remove(s.studentId);
                                                    }
                                                  });
                                                },
                                                title: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(s.fullName,
                                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                                    ),
                                                    StatusChip.forStatus(s.dueStatus),
                                                  ],
                                                ),
                                                subtitle: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      'Pending: ${Formatters.money(s.pendingAmount, decimals: false)} · ${s.tripName ?? ""} · ${s.phoneNumber}',
                                                      style: const TextStyle(fontSize: 12),
                                                    ),
                                                    Row(
                                                      children: [
                                                        Icon(
                                                          s.hasPushToken ? Icons.notifications_active : Icons.notifications_off_outlined,
                                                          size: 13,
                                                          color: s.hasPushToken ? AppColors.success : AppColors.textSecondary,
                                                        ),
                                                        const SizedBox(width: 4),
                                                        Text(
                                                          s.hasPushToken ? 'Push ready' : 'In-app only (no token yet)',
                                                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                                secondary: IconButton(
                                                  tooltip: 'Send fee reminder',
                                                  icon: const Icon(Icons.send_rounded, color: AppColors.accent),
                                                  onPressed: () => _sendReminderSheet([s.studentId]),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                      ),
                    ],
                  ),
                ),
                _history.isEmpty
                    ? const EmptyState(
                        icon: Icons.history,
                        title: 'No reminder batches sent yet',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: _history.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, idx) {
                          final h = _history[idx];
                          return Card(
                            child: ListTile(
                              title: Text(h['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                'Targeted: ${h['total_targeted']} · Push Sent: ${h['total_push_sent']} · Failed: ${h['total_failed']} · No Token: ${h['total_no_token']}\n${Formatters.dateTime(h['created_at']?.toString())}',
                              ),
                              isThreeLine: true,
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
