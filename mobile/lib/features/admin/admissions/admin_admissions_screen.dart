import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/app_config.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';
import '../routes/admin_routes_screen.dart';
import '../widgets/edit_student_sheet.dart';

class AdminAdmissionsScreen extends ConsumerStatefulWidget {
  const AdminAdmissionsScreen({super.key});

  @override
  ConsumerState<AdminAdmissionsScreen> createState() =>
      _AdminAdmissionsScreenState();
}

class _AdminAdmissionsScreenState extends ConsumerState<AdminAdmissionsScreen> {
  String _status = 'PENDING';
  String _search = '';
  bool _loading = true;
  String? _error;
  List<AdmissionApplication> _items = [];
  Map<String, int> _counts = {'PENDING': 0, 'APPROVED': 0, 'REJECTED': 0};
  String _formUrl = AppConfig.admissionFormUrl;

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
      final data =
          await ref
                  .read(apiClientProvider)
                  .get(
                    '/admin/admissions',
                    query: {
                      'status': _status,
                      if (_search.isNotEmpty) 'q': _search,
                    },
                  )
              as Map<String, dynamic>;
      _items = (data['items'] as List<dynamic>? ?? [])
          .map((e) => AdmissionApplication.fromJson(e as Map<String, dynamic>))
          .toList();
      final c = data['counts'] as Map<String, dynamic>? ?? {};
      _counts = {
        'PENDING': (c['PENDING'] as num?)?.toInt() ?? 0,
        'APPROVED': (c['APPROVED'] as num?)?.toInt() ?? 0,
        'REJECTED': (c['REJECTED'] as num?)?.toInt() ?? 0,
      };
      final serverUrl = data['form_url']?.toString().trim() ?? '';
      if (serverUrl.isNotEmpty) {
        _formUrl = serverUrl;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copyFormLink() async {
    var link = _formUrl;
    try {
      final res =
          await ref
                  .read(apiClientProvider)
                  .get('/admin/admissions/form-link')
              as Map<String, dynamic>;
      final fetched = res['form_url']?.toString().trim() ?? '';
      if (fetched.isNotEmpty) {
        link = fetched;
        if (mounted) setState(() => _formUrl = fetched);
      }
    } catch (_) {
      // Fall back to cached / derived URL cleanly
    }

    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) {
      showAppSnack(context, 'Form link copied: $link');
    }
  }

  Future<void> _openFormWebsite() async {
    final uri = Uri.tryParse(_formUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openManualDialog() async {
    final nameCtrl = TextEditingController();
    final deptCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final fatherCtrl = TextEditingController();
    final addrCtrl = TextEditingController();
    final stopCtrl = TextEditingController();
    int? selectedStopId;
    int? selectedTripId;
    String tripChoice = '1';

    final fleet = await ref.read(fleetOverviewProvider.future);
    final stops = (fleet['stops'] as List<dynamic>? ?? [])
        .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
        .toList();
    final trips = (fleet['trips'] as List<dynamic>? ?? [])
        .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
        .toList();
    if (stops.isNotEmpty) {
      stopCtrl.text = stops.first.formOptionLabel;
      selectedStopId = stops.first.id;
    }
    if (trips.isNotEmpty) {
      tripChoice = trips.first.tripNumber;
      selectedTripId = trips.first.id;
    }

    if (!mounted) return;
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 18,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Add Walk-in Admission',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const Text(
                  'Uses the exact same fields as the VR Travels Admission Form',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: stops.any((s) => s.id == selectedStopId)
                      ? selectedStopId
                      : (stops.isNotEmpty ? stops.first.id : null),
                  decoration: const InputDecoration(
                    labelText: 'PICK UP (STOP)',
                  ),
                  items: stops
                      .map(
                        (s) => DropdownMenuItem(
                          value: s.id,
                          child: Text(s.formOptionLabel, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    selectedStopId = v;
                    final m = stops.where((s) => s.id == v).firstOrNull;
                    if (m != null) stopCtrl.text = m.formOptionLabel;
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: trips.any((t) => t.id == selectedTripId)
                      ? selectedTripId
                      : (trips.isNotEmpty ? trips.first.id : null),
                  decoration: const InputDecoration(labelText: 'TRIP'),
                  items: trips
                      .map(
                        (t) => DropdownMenuItem(
                          value: t.id,
                          child: Text('${t.tripName} (${t.routeCode})', overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    setS(() {
                      selectedTripId = v;
                      final m = trips.where((t) => t.id == v).firstOrNull;
                      if (m != null) tripChoice = m.tripNumber;
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(labelText: 'Address'),
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone number'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: fatherCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'FATHER MOB. NO.',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(labelText: 'Department'),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(apiClientProvider)
                          .post(
                            '/admin/admissions/manual',
                            data: {
                              'pickup_stop_raw': stopCtrl.text,
                              'selected_stop_id': selectedStopId,
                              'full_name': nameCtrl.text,
                              'trip_choice': tripChoice,
                              'selected_trip_id': selectedTripId,
                              'address': addrCtrl.text,
                              'phone_number': phoneCtrl.text,
                              'father_mobile_no': fatherCtrl.text,
                              'department': deptCtrl.text,
                            },
                          );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) {
                        showAppSnack(ctx, e.toString(), isError: true);
                      }
                    }
                  },
                  child: const Text('Add to Pending Admissions'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (submitted == true) {
      ref.invalidate(fleetOverviewProvider);
      await _load();
      if (mounted) {
        showAppSnack(context, 'Application added to Pending queue');
      }
    }
  }

  Future<void> _openApproveSheet(AdmissionApplication app) async {
    final fleet = await ref.read(fleetOverviewProvider.future);
    final trips = (fleet['trips'] as List<dynamic>? ?? [])
        .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
        .toList();
    final stops = (fleet['stops'] as List<dynamic>? ?? [])
        .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
        .toList();

    int? selectedTripId =
        app.matchedTripId ?? (trips.isNotEmpty ? trips.first.id : null);
    int? selectedStopId =
        app.matchedStopId ?? (stops.isNotEmpty ? stops.first.id : null);
    final feeCtrl = TextEditingController(
      text: (app.matchedStopFee > 0 ? app.matchedStopFee : 1500)
          .toStringAsFixed(0),
    );
    final concCtrl = TextEditingController(text: '0');
    bool genDue = true;
    bool approving = false;

    List<RouteStop> stopsForTrip(int? tripId) {
      final t = trips.where((e) => e.id == tripId).firstOrNull;
      if (t == null) return stops;
      final filtered = stops.where((s) => s.routeId == t.routeId).toList()
        ..sort((a, b) => a.stopOrder.compareTo(b.stopOrder));
      return filtered;
    }

    if (selectedTripId != null) {
      final tripStops = stopsForTrip(selectedTripId);
      if (!tripStops.any((s) => s.id == selectedStopId)) {
        selectedStopId = tripStops.isNotEmpty ? tripStops.first.id : null;
      }
    }

    if (!mounted) return;
    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final visibleStops = stopsForTrip(selectedTripId);
          final safeStopId = visibleStops.any((s) => s.id == selectedStopId)
              ? selectedStopId
              : (visibleStops.isNotEmpty ? visibleStops.first.id : null);
          return PopScope(
            canPop: !approving,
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
                            'Approve: ${app.fullName}',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close),
                          onPressed: approving ? null : () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    Text(
                      'Phone: ${app.phoneNumber} · Dept: ${app.department}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.cream,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.accent.withValues(alpha: 0.7)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Requested on Admission Form',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Stop: ${app.pickupStopRaw}  ·  Trip: ${app.tripChoice}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: trips.any((t) => t.id == selectedTripId)
                          ? selectedTripId
                          : (trips.isNotEmpty ? trips.first.id : null),
                      decoration: const InputDecoration(labelText: 'Assign Live Trip'),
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
                      onChanged: approving
                          ? null
                          : (v) {
                              setS(() {
                                selectedTripId = v;
                                final ns = stopsForTrip(v);
                                if (!ns.any((s) => s.id == selectedStopId)) {
                                  selectedStopId = ns.isNotEmpty ? ns.first.id : null;
                                  if (ns.isNotEmpty) {
                                    feeCtrl.text = ns.first.defaultMonthlyFee.toStringAsFixed(0);
                                  }
                                }
                              });
                            },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      key: ValueKey('approve_stop_$selectedTripId'),
                      isExpanded: true,
                      initialValue: safeStopId,
                      decoration: const InputDecoration(
                        labelText: 'Assign Live Pickup Stop',
                      ),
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
                      onChanged: approving
                          ? null
                          : (v) {
                              setS(() {
                                selectedStopId = v;
                                final match = visibleStops.where((s) => s.id == v).firstOrNull;
                                if (match != null) {
                                  feeCtrl.text = match.defaultMonthlyFee.toStringAsFixed(0);
                                }
                              });
                            },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: feeCtrl,
                            enabled: !approving,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Monthly Fee (₹)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: concCtrl,
                            enabled: !approving,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Concession (₹)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    CheckboxListTile(
                      value: genDue,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Generate current month fee due now',
                        style: TextStyle(fontSize: 13),
                      ),
                      onChanged: approving ? null : (v) => setS(() => genDue = v ?? true),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      icon: approving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.verified),
                      label: Text(approving ? 'Approving...' : 'Confirm & Approve'),
                      onPressed: (approving || selectedTripId == null || safeStopId == null)
                          ? null
                          : () async {
                              setS(() => approving = true);
                              try {
                                final out = await ref.read(apiClientProvider).post(
                                  '/admin/admissions/${app.id}/approve',
                                  data: {
                                    'trip_id': selectedTripId,
                                    'route_stop_id': safeStopId,
                                    'assigned_monthly_fee':
                                        double.tryParse(feeCtrl.text) ?? 0,
                                    'default_concession':
                                        double.tryParse(concCtrl.text) ?? 0,
                                    'generate_initial_due': genDue,
                                  },
                                ) as Map<String, dynamic>;
                                if (ctx.mounted) Navigator.pop(ctx, out);
                              } catch (e) {
                                if (ctx.mounted) {
                                  setS(() => approving = false);
                                  showAppSnack(ctx, e.toString(), isError: true);
                                }
                              }
                            },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    if (res != null && mounted) {
      await _load();
      ref.invalidate(fleetOverviewProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Student Approved!'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Student Code: ${res['student_code']}'),
              Text('Login Phone: ${res['phone_number']}'),
              Text(
                'Temp Password: ${res['temp_password']}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              const Text(
                'Share these credentials with the student. They will be asked to change the password on first login.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.chat, color: AppColors.success),
              label: const Text('WhatsApp'),
              onPressed: () => Formatters.openWhatsApp(
                res['phone_number']?.toString() ?? '',
                res['whatsapp_text']?.toString() ?? '',
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _editApprovedStudent(AdmissionApplication app) async {
    final studentId = app.studentId;
    if (studentId == null) return;
    try {
      final data = await ref.read(apiClientProvider).get(
        '/admin/students',
        query: {
          'include_inactive': '1',
          'q': (app.studentCode != null && app.studentCode!.isNotEmpty)
              ? app.studentCode!
              : app.phoneNumber,
        },
      ) as Map<String, dynamic>;
      final items = (data['items'] as List<dynamic>? ?? [])
          .map((e) => StudentRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      final match = items.where((s) => s.id == studentId).firstOrNull;
      if (!mounted) return;
      if (match == null) {
        showAppSnack(context, 'Student record not found. Refreshing list.', isError: true);
        _load();
        return;
      }
      final saved = await showEditStudentSheet(context, student: match);
      if (saved && mounted) {
        await _load();
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _deleteApprovedStudent(AdmissionApplication app) async {
    final studentId = app.studentId;
    if (studentId == null) return;
    final isAlreadyInactive =
        app.studentStatus != null && app.studentStatus != 'APPROVED';
    final deleted = await confirmAndDeleteStudent(
      context,
      ref,
      studentId: studentId,
      studentName: app.fullName,
      studentCode: app.studentCode,
      isAlreadyInactive: isAlreadyInactive,
    );
    if (deleted && mounted) {
      await _load();
    }
  }

  Future<void> _openRejectDialog(AdmissionApplication app) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reject ${app.fullName}?'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Rejection Reason (required)',
            hintText: 'e.g. Seat unavailable / Duplicate form',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              try {
                await ref
                    .read(apiClientProvider)
                    .post(
                      '/admin/admissions/${app.id}/reject',
                      data: {'reason': reasonCtrl.text.trim()},
                    );
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) {
                  showAppSnack(ctx, e.toString(), isError: true);
                }
              }
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _load();
      if (mounted) showAppSnack(context, 'Application rejected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openManualDialog,
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: Text(l10n.tr('add_form')),
      ),
      body: Column(
        children: [
          // Self-hosted Admission Form Link Card with "Copy Form Link" button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.accent),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.link, color: AppColors.primary, size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.tr('student_form_link'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Open Form in Browser',
                        icon: const Icon(Icons.open_in_new, size: 18, color: AppColors.primary),
                        onPressed: _openFormWebsite,
                      ),
                    ],
                  ),
                  Text(
                    _formUrl,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          onPressed: _copyFormLink,
                          icon: const Icon(Icons.copy, size: 17),
                          label: Text(l10n.tr('copy_link')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const _CustomFormsScreen(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: Text(l10n.tr('edit_new_form')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: l10n.tr('search_admissions'),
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
                IconButton.filledTonal(
                  onPressed: _load,
                  tooltip: 'Refresh submissions',
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                for (final s in ['PENDING', 'APPROVED', 'REJECTED'])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${l10n.tr(s.toLowerCase())} (${_counts[s] ?? 0})'),
                      selected: _status == s,
                      onSelected: (_) {
                        setState(() => _status = s);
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
                    : _items.isEmpty
                        ? EmptyState(
                            icon: Icons.assignment_outlined,
                            title: 'No $_status admissions',
                            message: _status == 'PENDING'
                                ? 'Copy and share the form link above. Submitted applications appear here automatically for approval or rejection.'
                                : null,
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 88),
                              itemCount: _items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, idx) {
                                final a = _items[idx];
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                a.fullName,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            StatusChip.forStatus(a.status),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${a.department} · Submitted ${Formatters.dateTime(a.submittedAt)}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        if (a.formTitle != null && a.formSlug != null && a.formSlug != 'default') ...[
                                          const SizedBox(height: 6),
                                          StatusChip(
                                            label: 'FORM: ${a.formTitle}',
                                            fg: AppColors.primaryDark,
                                            bg: AppColors.cream,
                                          ),
                                        ],
                                        if (a.warnings.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: AppColors.warningBg,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '⚠ ${a.warnings.join(' • ')}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.warning,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const Divider(height: 18),
                                        InfoRow(
                                          label: 'PICK UP (STOP)',
                                          value: a.pickupStopRaw,
                                          icon: Icons.location_on_outlined,
                                        ),
                                        InfoRow(
                                          label: 'TRIP',
                                          value: a.matchedTripName ?? 'Trip ${a.tripChoice}',
                                          icon: Icons.directions_bus_outlined,
                                        ),
                                        InfoRow(
                                          label: 'Phone',
                                          value: a.phoneNumber,
                                          icon: Icons.phone_android,
                                          trailing: IconButton(
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(
                                              Icons.call,
                                              size: 17,
                                              color: AppColors.success,
                                            ),
                                            onPressed: () =>
                                                Formatters.callPhone(a.phoneNumber),
                                          ),
                                        ),
                                        InfoRow(
                                          label: 'Father Mob.',
                                          value: a.fatherMobileNo,
                                          icon: Icons.family_restroom,
                                        ),
                                        InfoRow(
                                          label: 'Address',
                                          value: a.address,
                                          icon: Icons.home_outlined,
                                        ),
                                        if (a.status == 'REJECTED' &&
                                            a.rejectionReason != null)
                                          Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Text(
                                              'Reason: ${a.rejectionReason}',
                                              style: const TextStyle(
                                                color: AppColors.danger,
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ),
                                        if (a.status == 'APPROVED' &&
                                            a.studentId != null) ...[
                                          const SizedBox(height: 10),
                                          if (a.studentCode != null &&
                                              a.studentCode!.isNotEmpty) ...[
                                            StatusChip(
                                              label: (a.studentStatus != null &&
                                                      a.studentStatus != 'APPROVED')
                                                  ? '${a.studentCode!} · ${a.studentStatus == 'LEFT' ? 'INACTIVE' : a.studentStatus!}'
                                                  : a.studentCode!,
                                              fg: (a.studentStatus != null &&
                                                      a.studentStatus != 'APPROVED')
                                                  ? AppColors.warning
                                                  : AppColors.primaryDark,
                                              bg: (a.studentStatus != null &&
                                                      a.studentStatus != 'APPROVED')
                                                  ? AppColors.warningBg
                                                  : AppColors.cream,
                                            ),
                                            const SizedBox(height: 8),
                                          ],
                                          Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor: AppColors.danger,
                                                    side: const BorderSide(
                                                      color: AppColors.danger,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      _deleteApprovedStudent(a),
                                                  icon: const Icon(
                                                    Icons.person_off_outlined,
                                                    size: 18,
                                                  ),
                                                  label: Text(
                                                    (a.studentStatus != null &&
                                                            a.studentStatus != 'APPROVED')
                                                        ? l10n.tr('delete')
                                                        : l10n.tr('inactive_or_delete'),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  onPressed: () =>
                                                      _editApprovedStudent(a),
                                                  icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 18,
                                                  ),
                                                  label: Text(l10n.tr('edit_student')),
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (a.studentStatus == null ||
                                              a.studentStatus == 'APPROVED') ...[
                                            const SizedBox(height: 8),
                                            SizedBox(
                                              width: double.infinity,
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  foregroundColor: AppColors.success,
                                                  side: const BorderSide(
                                                    color: AppColors.success,
                                                  ),
                                                ),
                                                onPressed: () =>
                                                    confirmAndResendStudentLogin(
                                                  context,
                                                  ref,
                                                  studentId: a.studentId!,
                                                  studentName: a.fullName,
                                                  studentCode: a.studentCode,
                                                ),
                                                icon: const Icon(Icons.chat, size: 18),
                                                label: Text(
                                                  '${l10n.tr('resend_login')} (${l10n.tr('whatsapp')})',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                        if (a.status == 'PENDING') ...[
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: OutlinedButton.icon(
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    foregroundColor:
                                                        AppColors.danger,
                                                    side: const BorderSide(
                                                      color: AppColors.danger,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      _openRejectDialog(a),
                                                  icon: const Icon(
                                                    Icons.close,
                                                    size: 18,
                                                  ),
                                                  label: Text(l10n.tr('reject')),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.success,
                                                  ),
                                                  onPressed: () =>
                                                      _openApproveSheet(a),
                                                  icon: const Icon(
                                                    Icons.check,
                                                    size: 18,
                                                  ),
                                                  label: Text(l10n.tr('approve')),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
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
    );
  }
}

class _CustomFormsScreen extends ConsumerStatefulWidget {
  const _CustomFormsScreen();

  @override
  ConsumerState<_CustomFormsScreen> createState() => _CustomFormsScreenState();
}

class _CustomFormsScreenState extends ConsumerState<_CustomFormsScreen> {
  bool _loading = true;
  String? _error;
  List<AdmissionFormModel> _forms = [];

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
      final data =
          await ref.read(apiClientProvider).get('/admin/forms')
              as Map<String, dynamic>;
      _forms = (data['items'] as List<dynamic>? ?? [])
          .map((e) => AdmissionFormModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openBuilder({AdmissionFormModel? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _FormBuilderScreen(existing: existing),
      ),
    );
    if (saved == true) {
      ref.invalidate(fleetOverviewProvider);
      await _load();
    }
  }

  Future<void> _deleteForm(AdmissionFormModel form) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "${form.title}"?'),
        content: const Text(
          'Its form link will stop working. Unused trips and stops created by this form will also be removed (existing student records stay safe).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).delete('/admin/forms/${form.id}');
      ref.invalidate(fleetOverviewProvider);
      await _load();
      if (mounted) showAppSnack(context, 'Form deleted');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('admission_forms'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openBuilder(),
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(l10n.tr('new_form')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? ErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 90),
                    itemCount: _forms.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final f = _forms[idx];
                      final tripsLabel = f.trips.isEmpty
                          ? 'No trips yet'
                          : f.trips.map((t) => t.tripName).join(', ');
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
                                      f.title,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  StatusChip(
                                    label: f.isActive
                                        ? l10n.tr('open_status')
                                        : l10n.tr('closed_status'),
                                    fg: f.isActive
                                        ? AppColors.success
                                        : AppColors.danger,
                                    bg: f.isActive
                                        ? AppColors.successBg
                                        : AppColors.dangerBg,
                                  ),
                                ],
                              ),
                              if (f.isDefault)
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Default Form',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 8),
                              InfoRow(
                                label: 'Trips',
                                value: tripsLabel,
                                icon: Icons.directions_bus_outlined,
                              ),
                              InfoRow(
                                label: 'Stops',
                                value: '${f.stops.length} stop(s)',
                                icon: Icons.location_on_outlined,
                              ),
                              InfoRow(
                                label: 'Responses',
                                value: '${f.submissionCount} (${f.pendingCount} pending)',
                                icon: Icons.inbox_outlined,
                              ),
                              const SizedBox(height: 6),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.cream.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  f.formUrl,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                    ),
                                    onPressed: () => _openBuilder(existing: f),
                                    icon: const Icon(Icons.edit_outlined, size: 16),
                                    label: Text(l10n.tr('edit_form')),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: f.formUrl),
                                      );
                                      if (context.mounted) {
                                        showAppSnack(
                                          context,
                                          'Copied: ${f.formUrl}',
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.copy, size: 16),
                                    label: Text(l10n.tr('copy_link')),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      final uri = Uri.tryParse(f.formUrl);
                                      if (uri != null) {
                                        launchUrl(
                                          uri,
                                          mode: LaunchMode.externalApplication,
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.open_in_new, size: 16),
                                    label: Text(l10n.tr('open')),
                                  ),
                                  if (!f.isDefault)
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: AppColors.danger,
                                      ),
                                      onPressed: () => _deleteForm(f),
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 16,
                                      ),
                                      label: Text(l10n.tr('delete')),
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
    );
  }
}

class _OptionRow {
  final int? id;
  final TextEditingController controller;
  _OptionRow({this.id, String text = ''})
      : controller = TextEditingController(text: text);
}

/// Simple Google Form-style editor.
/// Saving automatically creates/updates the corresponding Trip(s) & Stop(s) in Trips & Stops.
class _FormBuilderScreen extends ConsumerStatefulWidget {
  final AdmissionFormModel? existing;
  const _FormBuilderScreen({this.existing});

  @override
  ConsumerState<_FormBuilderScreen> createState() => _FormBuilderScreenState();
}

class _FormBuilderScreenState extends ConsumerState<_FormBuilderScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _subtitleCtrl;
  late final List<_OptionRow> _stopRows;
  late final List<_OptionRow> _tripRows;
  late bool _isActive;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _titleCtrl = TextEditingController(text: ex?.title ?? '');
    _subtitleCtrl = TextEditingController(text: ex?.subtitle ?? '');
    _isActive = ex?.isActive ?? true;

    if (ex != null && ex.stops.isNotEmpty) {
      _stopRows = ex.stops
          .map((s) => _OptionRow(id: s.id, text: s.label))
          .toList();
    } else {
      _stopRows = [_OptionRow(text: '')];
    }

    if (ex != null && ex.trips.isNotEmpty) {
      _tripRows = ex.trips
          .map((t) => _OptionRow(id: t.id, text: t.tripName))
          .toList();
    } else {
      _tripRows = [_OptionRow(text: 'Trip 1')];
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subtitleCtrl.dispose();
    for (final r in _stopRows) {
      r.controller.dispose();
    }
    for (final r in _tripRows) {
      r.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _importFromRoute() async {
    try {
      final fleet = await ref.read(fleetOverviewProvider.future);
      final routes = (fleet['routes'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final stops = (fleet['stops'] as List<dynamic>? ?? [])
          .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
          .toList();
      final trips = (fleet['trips'] as List<dynamic>? ?? [])
          .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (routes.isEmpty) {
        if (mounted) {
          showAppSnack(
            context,
            'No routes found yet. Create a route in Bus Routes & Trips first.',
            isError: true,
          );
        }
        return;
      }
      if (!mounted) return;
      final selectedRouteId = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Copy Stops & Trips from Route'),
          children: [
            for (final r in routes)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, (r['id'] as num).toInt()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r['route_code']} · ${r['route_name']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        '${stops.where((s) => s.routeId == (r['id'] as num).toInt()).length} stops · ${trips.where((t) => t.routeId == (r['id'] as num).toInt()).length} trips (one-time copy)',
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
      if (selectedRouteId == null || !mounted) return;

      final routeStops = stops
          .where((s) => s.routeId == selectedRouteId)
          .toList()
        ..sort((a, b) => a.stopOrder.compareTo(b.stopOrder));
      final routeTrips = trips.where((t) => t.routeId == selectedRouteId).toList();

      setState(() {
        if (routeStops.isNotEmpty) {
          for (final r in _stopRows) {
            r.controller.dispose();
          }
          _stopRows
            ..clear()
            ..addAll(routeStops.map((s) => _OptionRow(text: s.formOptionLabel)));
        }
        if (routeTrips.isNotEmpty) {
          for (final r in _tripRows) {
            r.controller.dispose();
          }
          _tripRows
            ..clear()
            ..addAll(routeTrips.map((t) => _OptionRow(text: t.tripName)));
        }
      });

      showAppSnack(
        context,
        'Copied ${routeStops.length} stop(s) & ${routeTrips.length} trip(s). Editing this form will NOT change live routes.',
      );
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    if (title.length < 2) {
      showAppSnack(context, 'Enter a form title.', isError: true);
      return;
    }

    final stops = _stopRows
        .map((r) => {'label': r.controller.text.trim()})
        .where((m) => (m['label'] as String).isNotEmpty)
        .toList();
    if (stops.isEmpty) {
      showAppSnack(context, 'Add at least one pickup stop.', isError: true);
      return;
    }

    final trips = _tripRows
        .map((r) => {'trip_name': r.controller.text.trim()})
        .where((m) => (m['trip_name'] as String).isNotEmpty)
        .toList();
    if (trips.isEmpty) {
      showAppSnack(context, 'Add at least one trip option.', isError: true);
      return;
    }

    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{
        'title': title,
        'subtitle': _subtitleCtrl.text.trim(),
        'is_active': _isActive,
        'stops': stops,
        'trips': trips,
      };
      final ex = widget.existing;
      if (ex == null) {
        await ref.read(apiClientProvider).post('/admin/forms', data: payload);
      } else {
        await ref
            .read(apiClientProvider)
            .patch('/admin/forms/${ex.id}', data: payload);
      }
      if (mounted) {
        showAppSnack(
          context,
          ex == null
              ? 'Form created! Live routes and trips were not modified.'
              : 'Form saved! Live routes and trips remain unchanged.',
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildOptionCard({
    required String title,
    required String subtitle,
    required List<_OptionRow> rows,
    required String hintPrefix,
    required String addLabel,
    required VoidCallback onAdd,
    required void Function(int idx) onRemove,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const Text(
                  ' *',
                  style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < rows.length; i++) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.radio_button_unchecked,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: rows[i].controller,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: '$hintPrefix ${i + 1}',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Remove option',
                      onPressed: rows.length <= 1 ? null : () => onRemove(i),
                      icon: const Icon(Icons.close, size: 19),
                    ),
                  ],
                ),
              ),
            ],
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: Text(addLabel),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isNew
              ? l10n.tr('new_admission_form')
              : l10n.tr('edit_admission_form'),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? '...' : l10n.tr('save'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
        children: [
          // Google Form-style header card with gold accent top border
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(height: 8, color: AppColors.accentGold),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _titleCtrl,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                        decoration: InputDecoration(
                          labelText: l10n.tr('form_title'),
                          hintText: 'e.g. East Route Admission Form',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _subtitleCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: l10n.tr('form_description'),
                          hintText: 'Instructions shown to students',
                        ),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _isActive,
                        title: Text(
                          l10n.tr('accepting_responses'),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        onChanged: (v) => setState(() => _isActive = v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.cream.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent.withValues(alpha: 0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.info_outline, size: 17, color: AppColors.primary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Standalone form: changes here do NOT alter live bus routes, stops, or trips.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _importFromRoute,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(l10n.tr('import_from_route')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _buildOptionCard(
            title: 'PICK UP (STOP)',
            subtitle: 'Form dropdown options only (independent from live routes).',
            rows: _stopRows,
            hintPrefix: 'Stop',
            addLabel: l10n.tr('add_stop_opt'),
            onAdd: () => setState(() => _stopRows.add(_OptionRow())),
            onRemove: (idx) {
              final removed = _stopRows.removeAt(idx);
              removed.controller.dispose();
              setState(() {});
            },
          ),
          const SizedBox(height: 12),
          _buildOptionCard(
            title: 'TRIP',
            subtitle: l10n.tr('trips_builder_hint'),
            rows: _tripRows,
            hintPrefix: 'Trip',
            addLabel: l10n.tr('add_trip_opt'),
            onAdd: () => setState(
              () => _tripRows.add(_OptionRow(text: 'Trip ${_tripRows.length + 1}')),
            ),
            onRemove: (idx) {
              final removed = _tripRows.removeAt(idx);
              removed.controller.dispose();
              setState(() {});
            },
          ),
          const SizedBox(height: 12),
          Card(
            color: AppColors.cream.withValues(alpha: 0.65),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('standard_fields'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text('Name *', style: TextStyle(fontSize: 12))),
                      Chip(label: Text('Address *', style: TextStyle(fontSize: 12))),
                      Chip(label: Text('Phone number *', style: TextStyle(fontSize: 12))),
                      Chip(label: Text('FATHER MOB. NO. *', style: TextStyle(fontSize: 12))),
                      Chip(label: Text('Department *', style: TextStyle(fontSize: 12))),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(
              _saving
                  ? '...'
                  : (isNew
                      ? l10n.tr('create_form_btn')
                      : l10n.tr('save_form_btn')),
            ),
          ),
        ],
      ),
    );
  }
}
