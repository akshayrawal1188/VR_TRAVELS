import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

class AdminAnnouncementsScreen extends ConsumerStatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  ConsumerState<AdminAnnouncementsScreen> createState() =>
      _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState
    extends ConsumerState<AdminAnnouncementsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();

  bool _loading = true;
  bool _sending = false;
  String? _error;
  int _activeStudentCount = 0;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data =
          await ref.read(apiClientProvider).get('/admin/announcements')
              as Map<String, dynamic>;
      _activeStudentCount =
          (data['active_student_count'] as num?)?.toInt() ?? 0;
      _items = (data['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    if (!_formKey.currentState!.validate()) return;
    if (_activeStudentCount == 0) {
      showAppSnack(
        context,
        'No approved students found to receive this announcement.',
        isError: true,
      );
      return;
    }

    final l10n = AppL10n(ref.read(appLanguageProvider));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('send_announcement_q')),
        content: Text(
          l10n.trf('sends_to_all_n', {'n': _activeStudentCount}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.tr('send_now')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _sending = true);
    try {
      final res =
          await ref.read(apiClientProvider).post(
                '/admin/announcements',
                data: {
                  'title': _titleCtrl.text.trim(),
                  'message': _messageCtrl.text.trim(),
                },
              )
              as Map<String, dynamic>;
      _titleCtrl.clear();
      _messageCtrl.clear();
      if (mounted) {
        final targeted = (res['total_targeted'] as num?)?.toInt() ?? 0;
        final pushSent = (res['total_push_sent'] as num?)?.toInt() ?? 0;
        showAppSnack(
          context,
          'Sent to $targeted student(s) (Push delivered: $pushSent).',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Simple & clean compose card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          radius: 18,
                          backgroundColor: AppColors.cream,
                          child: Icon(
                            Icons.campaign_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.tr('new_announcement'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                              Text(
                                l10n.trf('sends_to_all_n', {'n': _activeStudentCount}),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _titleCtrl,
                      enabled: !_sending,
                      maxLength: 180,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.tr('title_label'),
                        hintText: l10n.tr('title_ann_hint'),
                        counterText: '',
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? l10n.tr('required_field')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _messageCtrl,
                      enabled: !_sending,
                      maxLines: 4,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        labelText: l10n.tr('message_label'),
                        hintText: l10n.tr('message_ann_hint'),
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? l10n.tr('required_field')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(_sending ? l10n.tr('sending') : l10n.tr('send_announcement')),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            l10n.tr('sent_announcements'),
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            ErrorState(message: _error!, onRetry: _load)
          else if (_items.isEmpty)
            EmptyState(
              icon: Icons.campaign_outlined,
              title: l10n.tr('no_announcements_yet'),
              message: l10n.tr('announcements_empty_msg'),
            )
          else
            for (final item in _items)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item['title']?.toString() ?? '',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                          StatusChip(
                            label: '${item['total_targeted'] ?? 0} SENT',
                            fg: AppColors.primaryDark,
                            bg: AppColors.cream,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item['message']?.toString() ?? '',
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppColors.textPrimary,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${Formatters.dateTime(item['created_at']?.toString())} · Push: ${item['total_push_sent'] ?? 0} sent, ${item['total_no_token'] ?? 0} in-app only',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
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
}
