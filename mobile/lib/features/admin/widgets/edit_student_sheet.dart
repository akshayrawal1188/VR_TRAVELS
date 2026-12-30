import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';
import '../routes/admin_routes_screen.dart';

/// Opens a reusable modal sheet to edit an approved student's profile, login phone,
/// monthly fee, account status, and live Trip/Stop assignment.
/// Returns `true` if changes were saved.
Future<bool> showEditStudentSheet(
  BuildContext context, {
  required StudentRecord student,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => _EditStudentSheet(student: student),
  );
  return saved == true;
}

/// Resets an approved student's temporary password using the existing backend endpoint
/// (`POST /admin/students/{id}/reset-password`) and opens a dialog with Copy & WhatsApp actions.
Future<void> confirmAndResendStudentLogin(
  BuildContext context,
  WidgetRef ref, {
  required int studentId,
  required String studentName,
  String? studentCode,
}) async {
  final l10n = AppL10n(ref.read(appLanguageProvider));
  bool resetting = false;
  final res = await showDialog<Map<String, dynamic>>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => PopScope(
        canPop: !resetting,
        child: AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.key_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.tr('resend_login_q'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                studentCode != null && studentCode.isNotEmpty
                    ? '$studentName ($studentCode)'
                    : studentName,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('resend_login_desc'),
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: resetting ? null : () => Navigator.pop(ctx),
              child: Text(l10n.tr('cancel')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: resetting
                  ? null
                  : () async {
                      setS(() => resetting = true);
                      try {
                        final out = await ref.read(apiClientProvider).post(
                          '/admin/students/$studentId/reset-password',
                        ) as Map<String, dynamic>;
                        if (ctx.mounted) Navigator.pop(ctx, out);
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => resetting = false);
                          showAppSnack(ctx, e.toString(), isError: true);
                        }
                      }
                    },
              icon: resetting
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh, size: 18),
              label: Text(
                resetting ? l10n.tr('checking') : l10n.tr('generate_and_share'),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  if (res == null || !context.mounted) return;
  final phone = res['phone_number']?.toString() ?? '';
  final tempPassword = res['temp_password']?.toString() ?? '';
  final name = res['full_name']?.toString() ?? studentName;
  final codeLine = (studentCode != null && studentCode.isNotEmpty)
      ? ' ($studentCode)'
      : '';
  final whatsappText =
      'Hello $name, here are your VR Travels login credentials$codeLine:\n'
      'Login Phone: $phone\n'
      'Temporary Password: $tempPassword\n'
      'Please change your password after first login.';

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.check_circle, color: AppColors.success),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.tr('credentials_ready'))),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (studentCode != null && studentCode.isNotEmpty)
            Text('${l10n.tr('student_code_label')}: $studentCode'),
          Text('${l10n.tr('login_phone_label')}: $phone'),
          const SizedBox(height: 2),
          Text(
            '${l10n.tr('temp_password_label')}: $tempPassword',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.tr('share_credentials_hint'),
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy, size: 17),
          label: Text(l10n.tr('copy')),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: whatsappText));
            if (ctx.mounted) {
              showAppSnack(ctx, l10n.tr('credentials_copied'));
            }
          },
        ),
        TextButton.icon(
          icon: const Icon(Icons.chat, color: AppColors.success, size: 18),
          label: Text(l10n.tr('whatsapp')),
          onPressed: () => Formatters.openWhatsApp(phone, whatsappText),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.tr('done')),
        ),
      ],
    ),
  );
}

/// Shows a confirmation dialog to quickly mark an active student as Inactive (Left Travels).
/// Keeps past paid fees intact in Accounting, hides student from Fee Entry, and blocks login.
Future<bool> confirmAndMarkStudentInactive(
  BuildContext context,
  WidgetRef ref, {
  required int studentId,
  required String studentName,
  String? studentCode,
}) async {
  bool saving = false;
  final l10n = AppL10n(ref.read(appLanguageProvider));
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => PopScope(
        canPop: !saving,
        child: AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.person_off_outlined, color: AppColors.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.tr('mark_inactive_q'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                studentCode != null && studentCode.isNotEmpty
                    ? '$studentName ($studentCode)'
                    : studentName,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.tr('mark_inactive_bullets'),
                style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.45),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: Text(l10n.tr('cancel')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
              onPressed: saving
                  ? null
                  : () async {
                      setS(() => saving = true);
                      try {
                        await ref.read(apiClientProvider).patch(
                          '/admin/students/$studentId',
                          data: {'admission_status': 'LEFT'},
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => saving = false);
                          showAppSnack(ctx, e.toString(), isError: true);
                        }
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.person_off_outlined, size: 18),
              label: Text(saving ? l10n.tr('saving') : l10n.tr('mark_inactive')),
            ),
          ],
        ),
      ),
    ),
  );

  if (ok == true) {
    ref.invalidate(fleetOverviewProvider);
    if (context.mounted) {
      showAppSnack(
        context,
        '$studentName marked Inactive & hidden from Fee Entry.',
      );
    }
    return true;
  }
  return false;
}

/// Shows a simple dialog allowing Admin to either:
///  1. Mark the student Inactive (recommended when past fees exist — hides from Fee Entry, keeps Accounting)
///  2. Permanently Delete the student (and optionally linked fee history after explicit confirmation)
/// Returns `true` if the student was marked inactive or deleted.
Future<bool> confirmAndDeleteStudent(
  BuildContext context,
  WidgetRef ref, {
  required int studentId,
  required String studentName,
  String? studentCode,
  bool isAlreadyInactive = false,
}) async {
  bool busy = false;
  final l10n = AppL10n(ref.read(appLanguageProvider));
  String? feeWarningMessage;
  final result = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => PopScope(
        canPop: !busy,
        child: AlertDialog(
          title: Row(
            children: [
              Icon(
                feeWarningMessage != null
                    ? Icons.warning_amber_rounded
                    : Icons.manage_accounts_outlined,
                color: feeWarningMessage != null
                    ? AppColors.danger
                    : AppColors.primaryDark,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  feeWarningMessage != null
                      ? l10n.tr('fee_history_found')
                      : (isAlreadyInactive
                          ? l10n.tr('delete_student')
                          : l10n.tr('inactive_or_delete_q')),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                studentCode != null && studentCode.isNotEmpty
                    ? '$studentName ($studentCode)'
                    : studentName,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              if (feeWarningMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    feeWarningMessage!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (!isAlreadyInactive) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
                    onPressed: busy
                        ? null
                        : () async {
                            setS(() => busy = true);
                            try {
                              await ref.read(apiClientProvider).patch(
                                '/admin/students/$studentId',
                                data: {'admission_status': 'LEFT'},
                              );
                              if (ctx.mounted) Navigator.pop(ctx, 'inactive');
                            } catch (e) {
                              if (ctx.mounted) {
                                setS(() => busy = false);
                                showAppSnack(ctx, e.toString(), isError: true);
                              }
                            }
                          },
                    icon: const Icon(Icons.person_off_outlined, size: 18),
                    label: Text(l10n.tr('mark_inactive_keep_fees')),
                  ),
                  const SizedBox(height: 8),
                ],
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                  onPressed: busy
                      ? null
                      : () async {
                          setS(() => busy = true);
                          try {
                            await ref
                                .read(apiClientProvider)
                                .delete('/admin/students/$studentId?force=1');
                            if (ctx.mounted) Navigator.pop(ctx, 'force_deleted');
                          } catch (e) {
                            if (ctx.mounted) {
                              setS(() => busy = false);
                              showAppSnack(ctx, e.toString(), isError: true);
                            }
                          }
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.delete_forever_outlined, size: 18),
                  label: Text(busy ? l10n.tr('deleting') : l10n.tr('delete_student_and_fees')),
                ),
              ] else ...[
                Text(
                  isAlreadyInactive
                      ? l10n.tr('delete_already_inactive_desc')
                      : l10n.tr('inactive_or_delete_desc'),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 14),
                if (!isAlreadyInactive) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.warning),
                    onPressed: busy
                        ? null
                        : () async {
                            setS(() => busy = true);
                            try {
                              await ref.read(apiClientProvider).patch(
                                '/admin/students/$studentId',
                                data: {'admission_status': 'LEFT'},
                              );
                              if (ctx.mounted) Navigator.pop(ctx, 'inactive');
                            } catch (e) {
                              if (ctx.mounted) {
                                setS(() => busy = false);
                                showAppSnack(ctx, e.toString(), isError: true);
                              }
                            }
                          },
                    icon: const Icon(Icons.person_off_outlined, size: 18),
                    label: Text(l10n.tr('mark_inactive_rec')),
                  ),
                  const SizedBox(height: 8),
                ],
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: busy
                      ? null
                      : () async {
                          setS(() => busy = true);
                          try {
                            await ref
                                .read(apiClientProvider)
                                .delete('/admin/students/$studentId');
                            if (ctx.mounted) Navigator.pop(ctx, 'deleted');
                          } on ApiException catch (e) {
                            if (ctx.mounted) {
                              setS(() {
                                busy = false;
                                if (e.errorCode == 'STUDENT_HAS_PAYMENTS') {
                                  feeWarningMessage = e.message;
                                }
                              });
                              if (e.errorCode != 'STUDENT_HAS_PAYMENTS') {
                                showAppSnack(ctx, e.message, isError: true);
                              }
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setS(() => busy = false);
                              showAppSnack(ctx, e.toString(), isError: true);
                            }
                          }
                        },
                  icon: busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline, size: 18),
                  label: Text(busy ? l10n.tr('checking') : l10n.tr('delete_permanently')),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(ctx, null),
              child: Text(l10n.tr('cancel')),
            ),
          ],
        ),
      ),
    ),
  );

  if (result != null) {
    ref.invalidate(fleetOverviewProvider);
    if (context.mounted) {
      final msg = switch (result) {
        'inactive' => '$studentName marked Inactive & hidden from Fee Entry.',
        'force_deleted' => '$studentName & linked fee history deleted. Login revoked.',
        _ => '$studentName deleted & login revoked. They must submit a new form to reapply.',
      };
      showAppSnack(context, msg);
    }
    return true;
  }
  return false;
}

class _EditStudentSheet extends ConsumerStatefulWidget {
  final StudentRecord student;

  const _EditStudentSheet({required this.student});

  @override
  ConsumerState<_EditStudentSheet> createState() => _EditStudentSheetState();
}

class _EditStudentSheetState extends ConsumerState<_EditStudentSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _fatherCtrl;
  late final TextEditingController _deptCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _feeCtrl;
  late final TextEditingController _concCtrl;

  late String _status;
  int? _selectedTripId;
  int? _selectedStopId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.student;
    _nameCtrl = TextEditingController(text: s.fullName);
    _phoneCtrl = TextEditingController(text: s.phoneNumber);
    _fatherCtrl = TextEditingController(text: s.fatherMobileNo);
    _deptCtrl = TextEditingController(text: s.department);
    _addrCtrl = TextEditingController(text: s.address);
    _feeCtrl = TextEditingController(text: s.assignedMonthlyFee.toStringAsFixed(0));
    _concCtrl = TextEditingController(text: s.defaultConcession.toStringAsFixed(0));
    _status = ['APPROVED', 'SUSPENDED', 'LEFT'].contains(s.admissionStatus)
        ? s.admissionStatus
        : 'APPROVED';
    _selectedTripId = s.tripId;
    _selectedStopId = s.routeStopId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _fatherCtrl.dispose();
    _deptCtrl.dispose();
    _addrCtrl.dispose();
    _feeCtrl.dispose();
    _concCtrl.dispose();
    super.dispose();
  }

  Future<void> _save(List<TripModel> trips, List<RouteStop> allStops) async {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (name.isEmpty) {
      showAppSnack(context, 'Student name is required.', isError: true);
      return;
    }
    if (phone.isEmpty) {
      showAppSnack(context, 'Login phone number is required.', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final api = ref.read(apiClientProvider);
      await api.patch(
        '/admin/students/${widget.student.id}',
        data: {
          'full_name': name,
          'phone_number': phone,
          'father_mobile_no': _fatherCtrl.text.trim(),
          'department': _deptCtrl.text.trim(),
          'address': _addrCtrl.text.trim(),
          'assigned_monthly_fee': double.tryParse(_feeCtrl.text.trim()) ?? 0,
          'default_concession': double.tryParse(_concCtrl.text.trim()) ?? 0,
          'admission_status': _status,
        },
      );

      final tripChanged = _selectedTripId != widget.student.tripId;
      final stopChanged = _selectedStopId != widget.student.routeStopId;
      if (_status == 'APPROVED' &&
          (tripChanged || stopChanged) &&
          _selectedTripId != null &&
          _selectedStopId != null) {
        final selTrip = trips.where((t) => t.id == _selectedTripId).firstOrNull;
        final validStop = allStops.any(
          (st) => st.id == _selectedStopId && (selTrip == null || st.routeId == selTrip.routeId),
        );
        if (validStop) {
          await api.put(
            '/admin/students/${widget.student.id}/assignment',
            data: {
              'trip_id': _selectedTripId,
              'route_stop_id': _selectedStopId,
            },
          );
        }
      }

      ref.invalidate(fleetOverviewProvider);
      if (mounted) {
        showAppSnack(context, 'Student updated successfully.');
        Navigator.pop(context, true);
      }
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
    final fleetAsync = ref.watch(fleetOverviewProvider);
    final fleet = fleetAsync.value;
    final trips = (fleet?['trips'] as List<dynamic>? ?? [])
        .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final allStops = (fleet?['stops'] as List<dynamic>? ?? [])
        .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
        .toList();

    List<RouteStop> stopsForTrip(int? tripId) {
      if (tripId == null) return allStops;
      final t = trips.where((e) => e.id == tripId).firstOrNull;
      if (t == null) return allStops;
      final filtered = allStops.where((s) => s.routeId == t.routeId).toList();
      return filtered.isNotEmpty ? filtered : allStops;
    }

    final safeTripId = trips.any((t) => t.id == _selectedTripId)
        ? _selectedTripId
        : null;
    final visibleStops = stopsForTrip(safeTripId);
    final safeStopId = visibleStops.any((s) => s.id == _selectedStopId)
        ? _selectedStopId
        : null;

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.tr('edit_approved_student'),
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          widget.student.studentCode,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _saving ? null : () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.tr('full_name')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l10n.tr('login_phone_10'),
                  helperText: l10n.tr('login_phone_help'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _fatherCtrl,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: l10n.tr('father_mobile')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _deptCtrl,
                enabled: !_saving,
                decoration: InputDecoration(labelText: l10n.tr('department')),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _addrCtrl,
                enabled: !_saving,
                maxLines: 2,
                decoration: InputDecoration(labelText: l10n.tr('address')),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _feeCtrl,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: l10n.tr('monthly_fee_rs')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _concCtrl,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: l10n.tr('concession_rs')),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _status,
                decoration: InputDecoration(
                  labelText: l10n.tr('account_status'),
                  helperText: l10n.tr('account_status_help'),
                ),
                items: [
                  DropdownMenuItem(value: 'APPROVED', child: Text(l10n.tr('status_opt_active'))),
                  DropdownMenuItem(value: 'LEFT', child: Text(l10n.tr('status_opt_left'))),
                  DropdownMenuItem(value: 'SUSPENDED', child: Text(l10n.tr('status_opt_suspended'))),
                ],
                onChanged: _saving
                    ? null
                    : (v) {
                        if (v != null) setState(() => _status = v);
                      },
              ),
              if (trips.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: safeTripId,
                  decoration: InputDecoration(labelText: l10n.tr('assigned_trip')),
                  items: trips
                      .map(
                        (t) => DropdownMenuItem(
                          value: t.id,
                          child: Text(
                            '${t.tripName} · ${t.routeCode} (${t.assignedCount}/${t.effectiveCapacity ?? "∞"})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _saving || _status != 'APPROVED'
                      ? null
                      : (v) {
                          setState(() {
                            _selectedTripId = v;
                            final nextStops = stopsForTrip(v);
                            if (!nextStops.any((s) => s.id == _selectedStopId)) {
                              _selectedStopId = nextStops.isNotEmpty ? nextStops.first.id : null;
                            }
                          });
                        },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  key: ValueKey('edit_student_stop_$safeTripId'),
                  isExpanded: true,
                  initialValue: safeStopId,
                  decoration: InputDecoration(labelText: l10n.tr('assigned_pickup_stop')),
                  items: visibleStops
                      .map(
                        (s) => DropdownMenuItem(
                          value: s.id,
                          child: Text(
                            s.formOptionLabel,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _saving || _status != 'APPROVED'
                      ? null
                      : (v) => setState(() => _selectedStopId = v),
                ),
              ],
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _saving ? null : () => _save(trips, allStops),
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? l10n.tr('saving') : l10n.tr('save_changes')),
              ),
              if (widget.student.admissionStatus == 'APPROVED') ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.success,
                    side: const BorderSide(color: AppColors.success),
                  ),
                  onPressed: _saving
                      ? null
                      : () => confirmAndResendStudentLogin(
                            context,
                            ref,
                            studentId: widget.student.id,
                            studentName: widget.student.fullName,
                            studentCode: widget.student.studentCode,
                          ),
                  icon: const Icon(Icons.chat, size: 18),
                  label: Text('${l10n.tr('resend_login')} (${l10n.tr('whatsapp')})'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
