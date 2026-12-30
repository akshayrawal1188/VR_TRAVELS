import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

final fleetOverviewProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final user = ref.watch(authProvider.select((a) => a.user));
  if (user == null || !user.isAdmin) return const {};
  return await ref.read(apiClientProvider).get('/admin/fleet')
      as Map<String, dynamic>;
});

String _timeToHhMm(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  final parts = raw.split(':');
  if (parts.length < 2) return raw;
  return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
}

/// Converts 0-based index into Excel-style stop codes: 0->A, 25->Z, 26->AA...
String _indexToStopCode(int index) {
  var n = index < 0 ? 0 : index;
  var code = '';
  do {
    code = String.fromCharCode(65 + (n % 26)) + code;
    n = (n ~/ 26) - 1;
  } while (n >= 0);
  return code;
}

String _stripStopCodePrefix(String raw) {
  final clean = raw.replaceFirst(RegExp(r'^[A-Z0-9]{1,5}\.\s*', caseSensitive: false), '').trim();
  return clean.isNotEmpty ? clean : raw.trim();
}

Future<String?> _pickTimeHhMm(BuildContext context, String? current) async {
  var initial = const TimeOfDay(hour: 7, minute: 0);
  if (current != null && current.contains(':')) {
    final parts = current.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
      initial = TimeOfDay(hour: h, minute: m);
    }
  }
  final picked = await showTimePicker(context: context, initialTime: initial);
  if (picked == null) return null;
  return '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
}

Future<bool> _deleteTripConfirm(
  BuildContext context,
  WidgetRef ref,
  TripModel trip,
) async {
  bool deleting = false;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => PopScope(
        canPop: !deleting,
        child: AlertDialog(
          title: const Text('Delete Trip?'),
          content: Text(
            'Delete "${trip.tripName}" (${trip.routeName})?\n\nOther trips and students on this route will NOT be affected.',
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
              onPressed: deleting
                  ? null
                  : () async {
                      setS(() => deleting = true);
                      try {
                        await ref.read(apiClientProvider).delete('/admin/trips/${trip.id}');
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => deleting = false);
                          showAppSnack(ctx, e.toString(), isError: true);
                        }
                      }
                    },
              child: Text(deleting ? 'Deleting...' : 'Delete Trip'),
            ),
          ],
        ),
      ),
    ),
  );
  if (ok == true && context.mounted) {
    showAppSnack(context, 'Trip deleted');
    return true;
  }
  return false;
}

/// Deletes a stop immediately if unused, OR offers a clean "Move students & delete"
/// popup when active students are assigned (sending ROUTE_CHANGED push alerts).
Future<bool> _deleteOrReassignStop(
  BuildContext context,
  WidgetRef ref,
  RouteStop stop,
  List<RouteStop> sameRouteStops,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete Stop?'),
      content: Text('Delete "${stop.formOptionLabel}" from this route?'),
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
  if (confirm != true) return false;

  try {
    await ref.read(apiClientProvider).delete('/admin/stops/${stop.id}');
    if (context.mounted) showAppSnack(context, 'Stop deleted');
    return true;
  } on ApiException catch (e) {
    if (e.errorCode != 'STOP_IN_USE' || !context.mounted) {
      if (context.mounted) showAppSnack(context, e.toString(), isError: true);
      return false;
    }

    final candidates = sameRouteStops.where((s) => s.id != stop.id).toList();
    if (candidates.isEmpty) {
      showAppSnack(
        context,
        'Cannot delete the only stop on this route while students are assigned to it.',
        isError: true,
      );
      return false;
    }

    int replacementId = candidates.first.id;
    bool notifyStudents = true;
    bool moving = false;

    final moved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !moving,
          child: AlertDialog(
            title: const Text('Stop Has Assigned Students'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    e.message,
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Move those students to:',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: replacementId,
                    items: candidates
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(
                              c.formOptionLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: moving ? null : (v) => setS(() => replacementId = v ?? replacementId),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: notifyStudents,
                    title: const Text(
                      'Notify moved students',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onChanged: moving ? null : (v) => setS(() => notifyStudents = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: moving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
                onPressed: moving
                    ? null
                    : () async {
                        setS(() => moving = true);
                        try {
                          await ref.read(apiClientProvider).post(
                            '/admin/stops/${stop.id}/reassign-delete',
                            data: {
                              'replacement_stop_id': replacementId,
                              'notify_students': notifyStudents,
                            },
                          );
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (err) {
                          if (ctx.mounted) {
                            setS(() => moving = false);
                            showAppSnack(ctx, err.toString(), isError: true);
                          }
                        }
                      },
                child: Text(moving ? 'Moving...' : 'Move & Delete'),
              ),
            ],
          ),
        ),
      ),
    );
    if (moved == true && context.mounted) {
      showAppSnack(
        context,
        notifyStudents
            ? 'Students moved & notified. Stop removed.'
            : 'Students moved. Stop removed.',
      );
      return true;
    }
    return false;
  } catch (e) {
    if (context.mounted) showAppSnack(context, e.toString(), isError: true);
    return false;
  }
}

/// Standalone Add Stop dialog (independent from Admission Forms).
Future<bool> _showAddStopDialog(
  BuildContext context,
  WidgetRef ref, {
  required List<Map<String, dynamic>> routes,
  required List<RouteStop> allStops,
  int? fixedRouteId,
}) async {
  if (routes.isEmpty) {
    showAppSnack(context, 'Add a route first before adding stops.', isError: true);
    return false;
  }

  String suggestCode(int routeId) {
    final count = allStops.where((s) => s.routeId == routeId).length;
    final used = allStops
        .where((s) => s.routeId == routeId)
        .map((s) => s.stopCode.toUpperCase())
        .toSet();
    var idx = count;
    while (used.contains(_indexToStopCode(idx))) {
      idx++;
    }
    return _indexToStopCode(idx);
  }

  int suggestOrder(int routeId) {
    final list = allStops.where((s) => s.routeId == routeId);
    if (list.isEmpty) return 1;
    return list.map((s) => s.stopOrder).reduce((a, b) => a > b ? a : b) + 1;
  }

  int selectedRouteId = fixedRouteId ?? (routes.first['id'] as num).toInt();
  final nameCtrl = TextEditingController();
  final codeCtrl = TextEditingController(text: suggestCode(selectedRouteId));
  final orderCtrl = TextEditingController(text: '${suggestOrder(selectedRouteId)}');
  final feeCtrl = TextEditingController(text: '1500');
  bool saving = false;

  final added = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => PopScope(
        canPop: !saving,
        child: AlertDialog(
          title: const Text('Add Stop'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (fixedRouteId == null) ...[
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: routes.any((r) => (r['id'] as num).toInt() == selectedRouteId)
                        ? selectedRouteId
                        : (routes.first['id'] as num).toInt(),
                    decoration: const InputDecoration(labelText: 'Route'),
                    items: routes
                        .map(
                          (r) => DropdownMenuItem(
                            value: (r['id'] as num).toInt(),
                            child: Text(
                              '${r['route_code']} · ${r['route_name']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: saving
                        ? null
                        : (v) {
                            if (v != null) {
                              setS(() {
                                selectedRouteId = v;
                                codeCtrl.text = suggestCode(v);
                                orderCtrl.text = '${suggestOrder(v)}';
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: nameCtrl,
                  enabled: !saving,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Stop Name *',
                    hintText: 'e.g. Station Road',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        enabled: !saving,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'Code (auto)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: orderCtrl,
                        enabled: !saving,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Order'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: feeCtrl,
                  enabled: !saving,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Default Monthly Fee (₹)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final rawName = nameCtrl.text.trim();
                      final code = codeCtrl.text.trim().toUpperCase();
                      if (rawName.length < 2 || code.isEmpty) {
                        showAppSnack(ctx, 'Enter Stop Name and Code.', isError: true);
                        return;
                      }
                      final finalLabel = '$code. ${rawName.toUpperCase()}';
                      setS(() => saving = true);
                      try {
                        await ref.read(apiClientProvider).post(
                          '/admin/routes/$selectedRouteId/stops',
                          data: {
                            'stop_code': code,
                            'form_option_label': finalLabel,
                            'display_name': rawName,
                            'stop_order': int.tryParse(orderCtrl.text.trim()) ?? suggestOrder(selectedRouteId),
                            'default_monthly_fee': double.tryParse(feeCtrl.text.trim()) ?? 0,
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setS(() => saving = false);
                          showAppSnack(ctx, e.toString(), isError: true);
                        }
                      }
                    },
              child: Text(saving ? 'Adding...' : 'Add Stop'),
            ),
          ],
        ),
      ),
    ),
  );
  return added == true;
}

class AdminRoutesScreen extends ConsumerWidget {
  const AdminRoutesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(fleetOverviewProvider);
    final l10n = AppL10n(ref.watch(appLanguageProvider));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: e.toString(),
        onRetry: () => ref.invalidate(fleetOverviewProvider),
      ),
      data: (data) {
        final buses = (data['buses'] as List<dynamic>? ?? [])
            .map((e) => BusModel.fromJson(e as Map<String, dynamic>))
            .toList();
        final routes = (data['routes'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        final stops = (data['stops'] as List<dynamic>? ?? [])
            .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
            .toList();
        final rawTrips = (data['trips'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        final trips = rawTrips.map(TripModel.fromJson).toList();

        return DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Container(
                color: Colors.white,
                child: TabBar(
                  indicatorColor: AppColors.accent,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  tabs: [
                    Tab(text: l10n.tr('trips')),
                    Tab(text: l10n.tr('stops')),
                    Tab(text: l10n.tr('buses')),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _TripsTab(
                      trips: trips,
                      routes: routes,
                      stops: stops,
                      buses: buses,
                    ),
                    _StopsTab(
                      stops: stops,
                      routes: routes,
                      rawTrips: rawTrips,
                    ),
                    _BusesTab(buses: buses),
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

class _TripsTab extends ConsumerWidget {
  final List<TripModel> trips;
  final List<Map<String, dynamic>> routes;
  final List<RouteStop> stops;
  final List<BusModel> buses;

  const _TripsTab({
    required this.trips,
    required this.routes,
    required this.stops,
    required this.buses,
  });

  Future<void> _addRoute(BuildContext context, WidgetRef ref) async {
    final nextIdx = routes.length + 1;
    final codeCtrl = TextEditingController(text: 'R$nextIdx');
    final nameCtrl = TextEditingController();
    final startCtrl = TextEditingController();
    final endCtrl = TextEditingController(text: 'College Campus');
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Add New Route'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    enabled: !saving,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Route Code (e.g. R2)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Route Name *', hintText: 'e.g. East City Route'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: startCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Start Point (optional)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: endCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'End Point (optional)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        final code = codeCtrl.text.trim().toUpperCase();
                        final name = nameCtrl.text.trim();
                        if (code.isEmpty || name.length < 2) {
                          showAppSnack(ctx, 'Enter Route Code and Route Name.', isError: true);
                          return;
                        }
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).post('/admin/routes', data: {
                            'route_code': code,
                            'route_name': name,
                            'start_point': startCtrl.text.trim(),
                            'end_point': endCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Create Route'),
              ),
            ],
          ),
        ),
      ),
    );
    if (created == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) showAppSnack(context, 'Route created! Now add stops & trips.');
    }
  }

  Future<void> _addTrip(BuildContext context, WidgetRef ref) async {
    if (routes.isEmpty) {
      showAppSnack(context, 'Tap "New Route" first to create a route.', isError: true);
      return;
    }
    final numCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    int routeId = (routes.first['id'] as num).toInt();
    int? busId = buses.isNotEmpty ? buses.first.id : null;
    String dep = '07:00';
    String arr = '08:15';
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Add New Trip'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: routeId,
                    decoration: const InputDecoration(labelText: 'Route'),
                    items: routes
                        .map(
                          (r) => DropdownMenuItem(
                            value: (r['id'] as num).toInt(),
                            child: Text(
                              '${r['route_code']} · ${r['route_name']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: saving ? null : (v) => setS(() => routeId = v ?? routeId),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: numCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Trip Number (e.g. 3)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Trip Name (e.g. Trip 3)'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: busId,
                    decoration: const InputDecoration(labelText: 'Assigned Bus'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Unassigned')),
                      ...buses.map(
                        (b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text(
                            '${b.busCode} (${b.registrationNo})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: saving ? null : (v) => setS(() => busId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final p = await _pickTimeHhMm(ctx, dep);
                                  if (p != null && ctx.mounted) setS(() => dep = p);
                                },
                          icon: const Icon(Icons.schedule, size: 16),
                          label: Text('Dep $dep'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final p = await _pickTimeHhMm(ctx, arr);
                                  if (p != null && ctx.mounted) setS(() => arr = p);
                                },
                          icon: const Icon(Icons.flag_outlined, size: 16),
                          label: Text('Arr $arr'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).post('/admin/trips', data: {
                            'route_id': routeId,
                            'bus_id': busId,
                            'trip_number': numCtrl.text.trim(),
                            'trip_name': nameCtrl.text.trim(),
                            'departure_time': '$dep:00',
                            'arrival_time': '$arr:00',
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save'),
              ),
            ],
          ),
        ),
      ),
    );
    if (created == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) showAppSnack(context, 'Trip added');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTrip(context, ref),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(l10n.tr('add_trip')),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(fleetOverviewProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${routes.length} Route(s) · ${trips.length} Trip(s)',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _addRoute(context, ref),
                  icon: const Icon(Icons.add_road, size: 17),
                  label: Text(l10n.tr('new_route')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: AppColors.cream.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.touch_app, size: 17, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.tr('trips_tip'),
                      style: const TextStyle(fontSize: 12, color: AppColors.primaryDark),
                    ),
                  ),
                ],
              ),
            ),
            if (trips.isEmpty)
              EmptyState(
                icon: Icons.directions_bus_outlined,
                title: l10n.tr('no_trips_yet'),
              )
            else
              for (final t in trips) ...[
                Builder(builder: (_) {
                  final routeStopsCount = stops.where((s) => s.routeId == t.routeId).length;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _TripDetailScreen(tripId: t.id),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Text(
                                    t.tripName,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t.routeName,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primaryDark),
                                  ),
                                ),
                                StatusChip(
                                  label: '${t.assignedCount}/${t.effectiveCapacity ?? "∞"} SEATS',
                                  fg: AppColors.primaryDark,
                                  bg: AppColors.cream,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            InfoRow(
                              label: 'Timings',
                              value: '${Formatters.time12h(t.departureTime)} → ${Formatters.time12h(t.arrivalTime)}',
                              icon: Icons.schedule,
                            ),
                            InfoRow(
                              label: 'Bus',
                              value: t.busCode != null ? '${t.busCode} (${t.registrationNo})' : 'Not assigned',
                              icon: Icons.directions_bus,
                            ),
                            InfoRow(
                              label: 'Driver',
                              value: t.driverName ?? '—',
                              icon: Icons.person_outline,
                            ),
                            const Divider(height: 16),
                            Row(
                              children: [
                                const Icon(Icons.alt_route, size: 16, color: AppColors.accent),
                                const SizedBox(width: 6),
                                Text(
                                  '$routeStopsCount stop(s) on route',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.primary),
                                ),
                                const Spacer(),
                                if (t.assignedCount == 0)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Delete empty trip',
                                    icon: const Icon(Icons.delete_outline, size: 19, color: AppColors.danger),
                                    onPressed: () async {
                                      final deleted = await _deleteTripConfirm(context, ref, t);
                                      if (deleted) {
                                        ref.invalidate(fleetOverviewProvider);
                                      }
                                    },
                                  ),
                                const Text(
                                  'Open Route',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.accent),
                                ),
                                const Icon(Icons.chevron_right, size: 18, color: AppColors.accent),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
          ],
        ),
      ),
    );
  }
}

/// Clean transit-style Route Map:
/// - No duplicate header buttons (`Add Stop`, `Reorder`, `Edit Trip`; `Edit/Delete Route` in `⋮`)
/// - Tap stop name/chip to edit (with Notify affected students toggle)
/// - Tap Pickup/Drop time to edit ETAs (with Notify toggle on Save bar)
/// - Drag-and-drop `Reorder` mode with auto A, B, C... re-lettering
/// - Crash/ANR-free CustomPaint track (zero IntrinsicHeight)
class _TripDetailScreen extends ConsumerStatefulWidget {
  final int tripId;
  const _TripDetailScreen({required this.tripId});

  @override
  ConsumerState<_TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends ConsumerState<_TripDetailScreen> {
  final Map<int, ({String pickup, String drop})> _editedTimes = {};
  bool _savingTimes = false;
  bool _notifyOnTimeSave = true;

  bool _reordering = false;
  bool _savingOrder = false;
  bool _notifyOnReorder = true;
  List<RouteStop> _draftStops = [];

  ({String pickup, String drop}) _effectiveEta(
    Map<String, dynamic> stopTimesMap,
    int stopId,
  ) {
    if (_editedTimes.containsKey(stopId)) {
      return _editedTimes[stopId]!;
    }
    final raw = stopTimesMap['$stopId'];
    if (raw is Map<String, dynamic>) {
      return (
        pickup: _timeToHhMm(raw['pickup_eta_time']?.toString()),
        drop: _timeToHhMm(raw['drop_eta_time']?.toString()),
      );
    }
    return (pickup: '', drop: '');
  }

  Future<void> _saveStopTimings(List<RouteStop> routeStops, Map<String, dynamic> stopTimesMap) async {
    setState(() => _savingTimes = true);
    try {
      final payload = routeStops.map((s) {
        final eta = _effectiveEta(stopTimesMap, s.id);
        return {
          'route_stop_id': s.id,
          'pickup_eta_time': eta.pickup.isEmpty ? null : '${eta.pickup}:00',
          'drop_eta_time': eta.drop.isEmpty ? null : '${eta.drop}:00',
        };
      }).toList();
      final res = await ref.read(apiClientProvider).put(
        '/admin/trips/${widget.tripId}/stop-times',
        data: {
          'stop_times': payload,
          'notify_students': _notifyOnTimeSave,
        },
      ) as Map<String, dynamic>?;
      _editedTimes.clear();
      ref.invalidate(fleetOverviewProvider);
      if (mounted) {
        final n = (res?['notified'] as num?)?.toInt() ?? 0;
        showAppSnack(
          context,
          n > 0 ? 'Stop timings saved · $n student(s) notified!' : 'Stop timings saved!',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingTimes = false);
    }
  }

  Future<void> _saveReorderedStops(int routeId) async {
    if (_draftStops.isEmpty) return;
    setState(() => _savingOrder = true);
    try {
      final res = await ref.read(apiClientProvider).put(
        '/admin/routes/$routeId/stops/reorder',
        data: {
          'stop_ids': _draftStops.map((s) => s.id).toList(),
          'notify_students': _notifyOnReorder,
        },
      ) as Map<String, dynamic>?;
      _reordering = false;
      _draftStops = [];
      ref.invalidate(fleetOverviewProvider);
      if (mounted) {
        final n = (res?['notified'] as num?)?.toInt() ?? 0;
        showAppSnack(
          context,
          n > 0
              ? 'Stops reordered (A–${_indexToStopCode((res?['updated'] as int? ?? 1) - 1)}) · $n student(s) notified!'
              : 'Stops reordered with updated A, B, C codes!',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  Future<void> _editRouteDialog(Map<String, dynamic> route) async {
    final codeCtrl = TextEditingController(text: route['route_code']?.toString() ?? '');
    final nameCtrl = TextEditingController(text: route['route_name']?.toString() ?? '');
    final startCtrl = TextEditingController(text: route['start_point']?.toString() ?? '');
    final endCtrl = TextEditingController(text: route['end_point']?.toString() ?? '');
    final distCtrl = TextEditingController(
      text: route['distance_km'] != null ? route['distance_km'].toString() : '',
    );
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Edit Route Details'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: codeCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Route Code')),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Route Name')),
                  const SizedBox(height: 10),
                  TextField(controller: startCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Start Point')),
                  const SizedBox(height: 10),
                  TextField(controller: endCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'End Point')),
                  const SizedBox(height: 10),
                  TextField(
                    controller: distCtrl,
                    enabled: !saving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Distance (km, optional)'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).patch('/admin/routes/${route['id']}', data: {
                            'route_code': codeCtrl.text.trim(),
                            'route_name': nameCtrl.text.trim(),
                            'start_point': startCtrl.text.trim(),
                            'end_point': endCtrl.text.trim(),
                            if (distCtrl.text.trim().isNotEmpty)
                              'distance_km': double.tryParse(distCtrl.text.trim()),
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save Route'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Route updated!');
    }
  }

  Future<void> _deleteRouteConfirm(Map<String, dynamic> route) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Entire Route?'),
        content: Text(
          'This will permanently delete "${route['route_name']}" along with its stops and trips.\n\nIf students are assigned to this route, deletion will be blocked until they are reassigned.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).delete('/admin/routes/${route['id']}');
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Delete Route'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      ref.invalidate(fleetOverviewProvider);
      Navigator.of(context).pop();
      showAppSnack(context, 'Route deleted');
    }
  }

  Future<void> _editTripDialog(TripModel trip, List<BusModel> buses) async {
    final nameCtrl = TextEditingController(text: trip.tripName);
    int? busId = trip.busId;
    String dep = _timeToHhMm(trip.departureTime).isEmpty ? '07:00' : _timeToHhMm(trip.departureTime);
    String arr = _timeToHhMm(trip.arrivalTime).isEmpty ? '08:15' : _timeToHhMm(trip.arrivalTime);
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text('Edit ${trip.tripName}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Trip Name')),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: buses.any((b) => b.id == busId) ? busId : null,
                    decoration: const InputDecoration(labelText: 'Assigned Bus'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Unassigned')),
                      ...buses.map(
                        (b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text(
                            '${b.busCode} (${b.registrationNo})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: saving ? null : (v) => setS(() => busId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final p = await _pickTimeHhMm(ctx, dep);
                                  if (p != null && ctx.mounted) setS(() => dep = p);
                                },
                          icon: const Icon(Icons.schedule, size: 16),
                          label: Text('Dep $dep'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final p = await _pickTimeHhMm(ctx, arr);
                                  if (p != null && ctx.mounted) setS(() => arr = p);
                                },
                          icon: const Icon(Icons.flag_outlined, size: 16),
                          label: Text('Arr $arr'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).patch('/admin/trips/${trip.id}', data: {
                            'trip_name': nameCtrl.text.trim(),
                            'bus_id': busId,
                            'departure_time': '$dep:00',
                            'arrival_time': '$arr:00',
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save Trip'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Trip updated!');
    }
  }

  Future<void> _editStopDialog(RouteStop s, List<RouteStop> routeStops) async {
    final labelCtrl = TextEditingController(text: s.formOptionLabel);
    final nameCtrl = TextEditingController(text: s.displayName);
    bool notifyStudents = true;
    bool saving = false;

    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text('Edit Stop ${s.stopCode}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: labelCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Stop Label'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Display Name'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: notifyStudents,
                    title: const Text(
                      'Notify affected students',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onChanged: saving ? null : (v) => setS(() => notifyStudents = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                onPressed: saving ? null : () => Navigator.pop(ctx, 'delete'),
                child: const Text('Delete'),
              ),
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, 'cancel'),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).patch('/admin/stops/${s.id}', data: {
                            'form_option_label': labelCtrl.text.trim(),
                            'display_name': nameCtrl.text.trim(),
                            'notify_students': notifyStudents,
                          });
                          if (ctx.mounted) Navigator.pop(ctx, 'save');
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? 'Saving...' : 'Save'),
              ),
            ],
          ),
        ),
      ),
    );
    if (action == 'delete' && mounted) {
      final deleted = await _deleteOrReassignStop(context, ref, s, routeStops);
      if (deleted) {
        _editedTimes.remove(s.id);
        ref.invalidate(fleetOverviewProvider);
      }
    } else if (action == 'save') {
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Stop updated!');
    }
  }

  Widget _pillButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: filled ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white70, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: filled ? AppColors.primaryDark : Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: filled ? AppColors.primaryDark : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(fleetOverviewProvider);

    return async.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Trip Route')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Trip Route')),
        body: ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(fleetOverviewProvider),
        ),
      ),
      data: (data) {
        final rawTrips = (data['trips'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
        final rawTrip = rawTrips.where((t) => (t['id'] as num).toInt() == widget.tripId).firstOrNull;
        if (rawTrip == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Trip Not Found')),
            body: const EmptyState(icon: Icons.error_outline, title: 'Trip not found'),
          );
        }

        final trip = TripModel.fromJson(rawTrip);
        final stopTimesMap = rawTrip['stop_times'] is Map<String, dynamic>
            ? rawTrip['stop_times'] as Map<String, dynamic>
            : <String, dynamic>{};

        final routes = (data['routes'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
        final route = routes.where((r) => (r['id'] as num).toInt() == trip.routeId).firstOrNull;
        final buses = (data['buses'] as List<dynamic>? ?? [])
            .map((e) => BusModel.fromJson(e as Map<String, dynamic>))
            .toList();
        final allStops = (data['stops'] as List<dynamic>? ?? [])
            .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
            .toList();
        final routeStops = allStops
            .where((s) => s.routeId == trip.routeId)
            .toList()
          ..sort((a, b) => a.stopOrder.compareTo(b.stopOrder));

        final hasChanges = _editedTimes.isNotEmpty;

        return Scaffold(
          backgroundColor: const Color(0xFFF3F6F8),
          appBar: AppBar(
            backgroundColor: AppColors.primary,
            title: Text(
              '${trip.tripName} - ${route?['route_name'] ?? trip.routeName}',
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                onSelected: (v) async {
                  if (v == 'edit_trip') {
                    _editTripDialog(trip, buses);
                  } else if (v == 'edit_route' && route != null) {
                    _editRouteDialog(route);
                  } else if (v == 'delete_trip') {
                    final deleted = await _deleteTripConfirm(context, ref, trip);
                    if (deleted && context.mounted) {
                      ref.invalidate(fleetOverviewProvider);
                      Navigator.of(context).pop();
                    }
                  } else if (v == 'delete_route' && route != null) {
                    _deleteRouteConfirm(route);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit_trip', child: Text('Edit Trip & Bus')),
                  PopupMenuItem(value: 'edit_route', child: Text('Edit Route')),
                  PopupMenuItem(
                    value: 'delete_trip',
                    child: Text('Delete This Trip', style: TextStyle(color: AppColors.danger)),
                  ),
                  PopupMenuItem(
                    value: 'delete_route',
                    child: Text('Delete Entire Route', style: TextStyle(color: AppColors.danger)),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Clean action bar (no duplicates)
              Container(
                width: double.infinity,
                color: AppColors.primary,
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _pillButton(
                        icon: Icons.add_location_alt_outlined,
                        label: 'Add Stop',
                        filled: true,
                        onTap: () async {
                          final added = await _showAddStopDialog(
                            context,
                            ref,
                            routes: routes,
                            allStops: allStops,
                            fixedRouteId: trip.routeId,
                          );
                          if (added && context.mounted) {
                            ref.invalidate(fleetOverviewProvider);
                            showAppSnack(context, 'Stop added to route!');
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _pillButton(
                        icon: _reordering ? Icons.close : Icons.swap_vert,
                        label: _reordering ? 'Cancel Reorder' : 'Reorder',
                        onTap: () => setState(() {
                          if (_reordering) {
                            _reordering = false;
                            _draftStops = [];
                          } else {
                            _reordering = true;
                            _draftStops = List<RouteStop>.from(routeStops);
                          }
                        }),
                      ),
                      const SizedBox(width: 8),
                      _pillButton(
                        icon: Icons.edit_outlined,
                        label: 'Edit Trip',
                        onTap: () => _editTripDialog(trip, buses),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                color: const Color(0xFF1F2933),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: _reordering
                    ? const Text(
                        'Drag stops using ≡ to reorder — codes auto-update to A, B, C...',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                      )
                    : Row(
                        children: [
                          const SizedBox(
                            width: 72,
                            child: Text(
                              'Pickup',
                              style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${route?['route_code'] ?? ''} · ${routeStops.length} Stops',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(
                            width: 72,
                            child: Text(
                              'Drop',
                              textAlign: TextAlign.right,
                              style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
              ),
              Expanded(
                child: routeStops.isEmpty
                    ? const EmptyState(
                        icon: Icons.alt_route,
                        title: 'No stops on this route',
                        message: 'Tap "Add Stop" above to add stops directly to this route.',
                      )
                    : _reordering
                        ? ReorderableListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                            itemCount: _draftStops.length,
                            onReorderItem: (oldIdx, newIdx) {
                              setState(() {
                                final item = _draftStops.removeAt(oldIdx);
                                _draftStops.insert(newIdx, item);
                              });
                            },
                            itemBuilder: (_, idx) {
                              final s = _draftStops[idx];
                              final newCode = _indexToStopCode(idx);
                              final baseName = _stripStopCodePrefix(s.formOptionLabel);
                              return Card(
                                key: ValueKey('reorder_stop_${s.id}'),
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: AppColors.cream,
                                    child: Text(
                                      newCode,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    '$newCode. $baseName',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'Was: ${s.formOptionLabel}',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: const Icon(Icons.drag_handle, color: AppColors.primary),
                                ),
                              );
                            },
                          )
                        : RefreshIndicator(
                            onRefresh: () async => ref.invalidate(fleetOverviewProvider),
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              itemCount: routeStops.length,
                              itemBuilder: (_, idx) {
                                final s = routeStops[idx];
                                final eta = _effectiveEta(stopTimesMap, s.id);
                                final isFirst = idx == 0;
                                final isLast = idx == routeStops.length - 1;
                                final modified = _editedTimes.containsKey(s.id);

                                final pickupLabel = eta.pickup.isNotEmpty
                                    ? Formatters.time12h('${eta.pickup}:00')
                                    : (isFirst ? 'Start' : 'Set time');
                                final dropLabel = eta.drop.isNotEmpty
                                    ? Formatters.time12h('${eta.drop}:00')
                                    : (isLast ? 'End' : 'Set time');

                                return CustomPaint(
                                  painter: _RouteStopRowTrackPainter(
                                    trackX: 96,
                                    isFirst: isFirst,
                                    isLast: isLast,
                                    modified: modified,
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 74),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        SizedBox(
                                          width: 82,
                                          child: InkWell(
                                            onTap: () async {
                                              final picked = await _pickTimeHhMm(context, eta.pickup);
                                              if (picked != null && mounted) {
                                                setState(() {
                                                  _editedTimes[s.id] = (pickup: picked, drop: eta.drop);
                                                });
                                              }
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(10, 14, 4, 14),
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    pickupLabel,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: modified
                                                          ? AppColors.accent
                                                          : (eta.pickup.isEmpty ? AppColors.textSecondary : AppColors.textPrimary),
                                                    ),
                                                  ),
                                                  if (modified)
                                                    const Text(
                                                      'Edited',
                                                      style: TextStyle(fontSize: 10, color: AppColors.accent, fontWeight: FontWeight.w700),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 28),
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              border: Border(
                                                bottom: BorderSide(
                                                  color: isLast ? Colors.transparent : const Color(0xFFE3E8EE),
                                                  width: 0.9,
                                                ),
                                              ),
                                            ),
                                            padding: const EdgeInsets.fromLTRB(8, 12, 2, 12),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: () => _editStopDialog(s, routeStops),
                                                    child: Padding(
                                                      padding: const EdgeInsets.symmetric(vertical: 2),
                                                      child: Column(
                                                        crossAxisAlignment: CrossAxisAlignment.start,
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          Text(
                                                            s.formOptionLabel,
                                                            style: const TextStyle(
                                                              fontSize: 14,
                                                              fontWeight: FontWeight.w700,
                                                              color: Color(0xFF1F2933),
                                                            ),
                                                          ),
                                                          const SizedBox(height: 3),
                                                          Text(
                                                            'Stop #${s.stopOrder} · Tap to edit',
                                                            style: const TextStyle(
                                                              fontSize: 11.5,
                                                              color: AppColors.textSecondary,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  visualDensity: VisualDensity.compact,
                                                  tooltip: 'Delete stop',
                                                  icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                                                  onPressed: () async {
                                                    final deleted = await _deleteOrReassignStop(context, ref, s, routeStops);
                                                    if (deleted) {
                                                      _editedTimes.remove(s.id);
                                                      ref.invalidate(fleetOverviewProvider);
                                                    }
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        SizedBox(
                                          width: 78,
                                          child: InkWell(
                                            onTap: () async {
                                              final picked = await _pickTimeHhMm(context, eta.drop);
                                              if (picked != null && mounted) {
                                                setState(() {
                                                  _editedTimes[s.id] = (pickup: eta.pickup, drop: picked);
                                                });
                                              }
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.fromLTRB(4, 14, 10, 14),
                                              child: Text(
                                                dropLabel,
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: modified
                                                      ? AppColors.danger
                                                      : (eta.drop.isEmpty ? AppColors.textSecondary : AppColors.textPrimary),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: _reordering
                        ? Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(() => _notifyOnReorder = !_notifyOnReorder),
                                  child: Row(
                                    children: [
                                      Checkbox(
                                        value: _notifyOnReorder,
                                        visualDensity: VisualDensity.compact,
                                        onChanged: (v) => setState(() => _notifyOnReorder = v ?? true),
                                      ),
                                      const Expanded(
                                        child: Text(
                                          'Notify affected students',
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                                onPressed: _savingOrder ? null : () => _saveReorderedStops(trip.routeId),
                                icon: _savingOrder
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.check, size: 17),
                                label: Text(_savingOrder ? 'Saving...' : 'Save Order'),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      hasChanges
                                          ? '${_editedTimes.length} timing change(s) unsaved'
                                          : '${trip.tripName} · ${trip.assignedCount}/${trip.effectiveCapacity ?? "∞"} seats',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: hasChanges ? AppColors.danger : AppColors.primaryDark,
                                      ),
                                    ),
                                    if (hasChanges)
                                      InkWell(
                                        onTap: () => setState(() => _notifyOnTimeSave = !_notifyOnTimeSave),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: Checkbox(
                                                value: _notifyOnTimeSave,
                                                visualDensity: VisualDensity.compact,
                                                onChanged: (v) => setState(() => _notifyOnTimeSave = v ?? true),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            const Text(
                                              'Notify affected students',
                                              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Text(
                                        'Bus: ${trip.busCode ?? "Unassigned"} · Driver: ${trip.driverName ?? "—"}',
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                  ],
                                ),
                              ),
                              if (hasChanges)
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.success,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  ),
                                  onPressed: _savingTimes ? null : () => _saveStopTimings(routeStops, stopTimesMap),
                                  icon: _savingTimes
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        )
                                      : const Icon(Icons.save, size: 17),
                                  label: const Text('Save'),
                                )
                              else
                                IconButton.filled(
                                  style: IconButton.styleFrom(backgroundColor: AppColors.primary),
                                  tooltip: 'Refresh route & timings',
                                  onPressed: () => ref.invalidate(fleetOverviewProvider),
                                  icon: const Icon(Icons.refresh, color: Colors.white),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RouteStopRowTrackPainter extends CustomPainter {
  final double trackX;
  final bool isFirst;
  final bool isLast;
  final bool modified;

  const _RouteStopRowTrackPainter({
    required this.trackX,
    required this.isFirst,
    required this.isLast,
    required this.modified,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final linePaint = Paint()
      ..color = const Color(0xFF9AC8CF)
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.butt;

    if (!isFirst) {
      canvas.drawLine(Offset(trackX, 0), Offset(trackX, midY), linePaint);
    }
    if (!isLast) {
      canvas.drawLine(Offset(trackX, midY), Offset(trackX, size.height), linePaint);
    }

    final radius = modified ? 7.0 : 5.5;
    final dotPaint = Paint()..color = modified ? AppColors.accent : AppColors.primary;
    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(Offset(trackX, midY), radius, dotPaint);
    canvas.drawCircle(Offset(trackX, midY), radius, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _RouteStopRowTrackPainter old) =>
      old.trackX != trackX ||
      old.isFirst != isFirst ||
      old.isLast != isLast ||
      old.modified != modified;
}

class _StopsTab extends ConsumerStatefulWidget {
  final List<RouteStop> stops;
  final List<Map<String, dynamic>> routes;
  final List<Map<String, dynamic>> rawTrips;

  const _StopsTab({
    required this.stops,
    required this.routes,
    required this.rawTrips,
  });

  @override
  ConsumerState<_StopsTab> createState() => _StopsTabState();
}

class _StopsTabState extends ConsumerState<_StopsTab> {
  int? _selectedTripId;
  bool _reordering = false;
  bool _savingOrder = false;
  bool _notifyOnReorder = true;
  List<RouteStop> _draftStops = [];

  List<RouteStop> get stops => widget.stops;
  List<Map<String, dynamic>> get routes => widget.routes;
  List<Map<String, dynamic>> get rawTrips => widget.rawTrips;

  Map<String, dynamic>? get _selectedTrip {
    if (rawTrips.isEmpty) return null;
    if (_selectedTripId != null) {
      for (final t in rawTrips) {
        if ((t['id'] as num).toInt() == _selectedTripId) {
          return t;
        }
      }
    }
    return rawTrips.first;
  }

  Future<void> _editStop(BuildContext context, RouteStop s, AppL10n l10n) async {
    final labelCtrl = TextEditingController(text: s.formOptionLabel);
    final nameCtrl = TextEditingController(text: s.displayName);
    bool notifyStudents = true;
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text('${l10n.tr('edit_stop')} ${s.stopCode}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: labelCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Stop Label'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'Display Name'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: notifyStudents,
                    title: const Text(
                      'Notify affected students',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onChanged: saving ? null : (v) => setS(() => notifyStudents = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: Text(l10n.tr('cancel')),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).patch('/admin/stops/${s.id}', data: {
                            'form_option_label': labelCtrl.text.trim(),
                            'display_name': nameCtrl.text.trim(),
                            'notify_students': notifyStudents,
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? '...' : l10n.tr('update')),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) showAppSnack(context, 'Stop updated');
    }
  }

  Future<void> _saveOrder(int routeId) async {
    if (_draftStops.isEmpty) return;
    setState(() => _savingOrder = true);
    try {
      final res = await ref.read(apiClientProvider).put(
        '/admin/routes/$routeId/stops/reorder',
        data: {
          'stop_ids': _draftStops.map((s) => s.id).toList(),
          'notify_students': _notifyOnReorder,
        },
      ) as Map<String, dynamic>?;
      _reordering = false;
      _draftStops = [];
      ref.invalidate(fleetOverviewProvider);
      if (mounted) {
        final n = (res?['notified'] as num?)?.toInt() ?? 0;
        showAppSnack(
          context,
          n > 0
              ? 'Stops reordered (A, B, C...) · $n student(s) notified!'
              : 'Stops reordered (A, B, C...)!',
        );
      }
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingOrder = false);
    }
  }

  String _tripTimingSummary(Map<String, dynamic> trip, int stopId, AppL10n l10n) {
    final stMap = trip['stop_times'];
    if (stMap is Map<String, dynamic> && stMap['$stopId'] is Map<String, dynamic>) {
      final entry = stMap['$stopId'] as Map<String, dynamic>;
      final pickup = entry['pickup_eta_time']?.toString();
      final drop = entry['drop_eta_time']?.toString();
      final parts = <String>[];
      if (pickup != null && pickup.isNotEmpty) {
        parts.add('${l10n.tr('pickup')}: ${Formatters.time12h(pickup)}');
      }
      if (drop != null && drop.isNotEmpty) {
        parts.add('${l10n.tr('drop')}: ${Formatters.time12h(drop)}');
      }
      if (parts.isNotEmpty) return parts.join(' · ');
    }
    return l10n.tr('no_timings');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final selectedTrip = _selectedTrip;
    final selectedTripId = selectedTrip != null ? (selectedTrip['id'] as num).toInt() : null;
    final selectedRouteId = selectedTrip != null ? (selectedTrip['route_id'] as num).toInt() : null;
    final tripStops = selectedRouteId == null
        ? stops
        : (stops.where((s) => s.routeId == selectedRouteId).toList()
          ..sort((a, b) => a.stopOrder.compareTo(b.stopOrder)));

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _reordering
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final added = await _showAddStopDialog(
                  context,
                  ref,
                  routes: routes,
                  allStops: stops,
                  fixedRouteId: selectedRouteId,
                );
                if (added && context.mounted) {
                  ref.invalidate(fleetOverviewProvider);
                  showAppSnack(context, 'Stop added to route!');
                }
              },
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(l10n.tr('add_stop')),
            ),
      body: Column(
        children: [
          if (rawTrips.isNotEmpty)
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.tr('select_trip_stops'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final t in rawTrips) ...[
                          Builder(builder: (_) {
                            final tid = (t['id'] as num).toInt();
                            final rid = (t['route_id'] as num).toInt();
                            final count = stops.where((s) => s.routeId == rid).length;
                            final isSelected = tid == selectedTripId;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                selected: isSelected,
                                selectedColor: AppColors.primary,
                                labelStyle: TextStyle(
                                  color: isSelected ? Colors.white : AppColors.primaryDark,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                                label: Text('${t['trip_name']} ($count)'),
                                onSelected: (_) => setState(() {
                                  _selectedTripId = tid;
                                  _reordering = false;
                                  _draftStops = [];
                                }),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (selectedTrip != null && selectedRouteId != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.directions_bus, size: 17, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${selectedTrip['trip_name']} · ${tripStops.length} ${l10n.tr('stops')}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  if (tripStops.length > 1)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => setState(() {
                        if (_reordering) {
                          _reordering = false;
                          _draftStops = [];
                        } else {
                          _reordering = true;
                          _draftStops = List<RouteStop>.from(tripStops);
                        }
                      }),
                      icon: Icon(_reordering ? Icons.close : Icons.swap_vert, size: 17),
                      label: Text(_reordering ? 'Cancel' : 'Reorder'),
                    ),
                ],
              ),
            ),
          Expanded(
            child: _reordering && selectedRouteId != null
                ? Column(
                    children: [
                      Expanded(
                        child: ReorderableListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                          itemCount: _draftStops.length,
                          onReorderItem: (oldIdx, newIdx) {
                            setState(() {
                              final item = _draftStops.removeAt(oldIdx);
                              _draftStops.insert(newIdx, item);
                            });
                          },
                          itemBuilder: (_, idx) {
                            final s = _draftStops[idx];
                            final newCode = _indexToStopCode(idx);
                            final base = _stripStopCodePrefix(s.formOptionLabel);
                            return Card(
                              key: ValueKey('tab_reorder_${s.id}'),
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.cream,
                                  child: Text(
                                    newCode,
                                    style: const TextStyle(
                                      color: AppColors.primaryDark,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  '$newCode. $base',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                subtitle: Text('Was: ${s.formOptionLabel}', style: const TextStyle(fontSize: 11.5)),
                                trailing: const Icon(Icons.drag_handle, color: AppColors.primary),
                              ),
                            );
                          },
                        ),
                      ),
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: SafeArea(
                          top: false,
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(() => _notifyOnReorder = !_notifyOnReorder),
                                  child: Row(
                                    children: [
                                      Checkbox(
                                        value: _notifyOnReorder,
                                        visualDensity: VisualDensity.compact,
                                        onChanged: (v) => setState(() => _notifyOnReorder = v ?? true),
                                      ),
                                      const Expanded(
                                        child: Text(
                                          'Notify affected students',
                                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                                onPressed: _savingOrder ? null : () => _saveOrder(selectedRouteId),
                                icon: _savingOrder
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : const Icon(Icons.check, size: 17),
                                label: Text(_savingOrder ? 'Saving...' : 'Save Order'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : RefreshIndicator(
                    onRefresh: () async => ref.invalidate(fleetOverviewProvider),
                    child: tripStops.isEmpty
                        ? ListView(
                            children: [
                              const SizedBox(height: 60),
                              EmptyState(
                                icon: Icons.location_off_outlined,
                                title: l10n.tr('no_stops_trip'),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
                            itemCount: tripStops.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (context, idx) {
                              final s = tripStops[idx];
                              final subtitle = selectedTrip != null
                                  ? 'Stop #${s.stopOrder} · ${_tripTimingSummary(selectedTrip, s.id, l10n)}'
                                  : 'Stop #${s.stopOrder}';
                              return Card(
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: AppColors.cream,
                                    child: Text(
                                      s.stopCode,
                                      style: const TextStyle(
                                        color: AppColors.primaryDark,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    s.formOptionLabel,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                  ),
                                  subtitle: Text(
                                    subtitle,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  trailing: IconButton(
                                    tooltip: l10n.tr('delete'),
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.delete_outline, size: 19, color: AppColors.danger),
                                    onPressed: () async {
                                      final deleted = await _deleteOrReassignStop(context, ref, s, tripStops);
                                      if (deleted) ref.invalidate(fleetOverviewProvider);
                                    },
                                  ),
                                  onTap: () => _editStop(context, s, l10n),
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

class _BusesTab extends ConsumerWidget {
  final List<BusModel> buses;
  const _BusesTab({required this.buses});

  Future<void> _addBus(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n(ref.read(appLanguageProvider));
    final codeCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '50');
    final driverCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text(l10n.tr('add_bus')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: codeCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Bus Code (e.g. BUS-03)')),
                  const SizedBox(height: 8),
                  TextField(controller: regCtrl, enabled: !saving, decoration: const InputDecoration(labelText: 'Registration No.')),
                  const SizedBox(height: 8),
                  TextField(controller: capCtrl, enabled: !saving, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Capacity')),
                  const SizedBox(height: 8),
                  TextField(controller: driverCtrl, enabled: !saving, decoration: InputDecoration(labelText: l10n.tr('driver_name'))),
                  const SizedBox(height: 8),
                  TextField(controller: phoneCtrl, enabled: !saving, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: l10n.tr('driver_phone'))),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: Text(l10n.tr('cancel')),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        setS(() => saving = true);
                        try {
                          await ref.read(apiClientProvider).post('/admin/buses', data: {
                            'bus_code': codeCtrl.text.trim(),
                            'registration_no': regCtrl.text.trim(),
                            'capacity': int.tryParse(capCtrl.text) ?? 40,
                            'driver_name': driverCtrl.text.trim(),
                            'driver_phone': phoneCtrl.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setS(() => saving = false);
                            showAppSnack(ctx, e.toString(), isError: true);
                          }
                        }
                      },
                child: Text(saving ? l10n.tr('saving') : l10n.tr('save')),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) showAppSnack(context, 'Bus added');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addBus(context, ref),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(l10n.tr('add_bus')),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 84),
        itemCount: buses.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final b = buses[idx];
          return Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.primary,
                child: Icon(Icons.directions_bus, color: Colors.white),
              ),
              title: Text(
                '${b.busCode} · ${b.registrationNo}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Capacity: ${b.capacity} · Driver: ${b.driverName ?? "—"}'),
              trailing: b.driverPhone != null && b.driverPhone!.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.call, color: AppColors.success),
                      onPressed: () => Formatters.callPhone(b.driverPhone!),
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}
