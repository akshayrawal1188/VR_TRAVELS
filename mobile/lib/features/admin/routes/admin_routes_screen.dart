import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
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

  Future<void> _addTrip(BuildContext context, WidgetRef ref) async {
    if (routes.isEmpty) {
      showAppSnack(context, 'Create a form first to add routes & trips.', isError: true);
      return;
    }
    final numCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    int routeId = (routes.first['id'] as num).toInt();
    int? busId = buses.isNotEmpty ? buses.first.id : null;
    String dep = '07:00';
    String arr = '08:15';

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add New Trip'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: routeId,
                  decoration: const InputDecoration(labelText: 'Associated Route'),
                  items: routes
                      .map((r) => DropdownMenuItem(
                            value: (r['id'] as num).toInt(),
                            child: Text('${r['route_code']} · ${r['route_name']}'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setS(() => routeId = v);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: numCtrl,
                  decoration: const InputDecoration(labelText: 'Trip Number (e.g. 3)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Trip Name (e.g. Trip 3)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: busId,
                  decoration: const InputDecoration(labelText: 'Assigned Bus'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Unassigned')),
                    ...buses.map((b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text('${b.busCode} (${b.registrationNo})'),
                        )),
                  ],
                  onChanged: (v) => setS(() => busId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickTimeHhMm(ctx, dep);
                          if (p != null) {
                            setS(() => dep = p);
                          }
                        },
                        icon: const Icon(Icons.schedule, size: 16),
                        label: Text('Dep $dep'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickTimeHhMm(ctx, arr);
                          if (p != null) {
                            setS(() => arr = p);
                          }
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
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ref.read(apiClientProvider).post('/admin/trips', data: {
                    'route_id': routeId,
                    'bus_id': busId,
                    'trip_number': numCtrl.text.trim(),
                    'trip_name': nameCtrl.text.trim(),
                    'departure_time': '$dep:00',
                    'arrival_time': '$arr:00',
                  });
                  ref.invalidate(fleetOverviewProvider);
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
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

/// Vertical transit-style route timeline inspired by Where-Is-My-Train:
///   [Pickup ETA] | ● Track ● | [Stop Name + Inline Edit Chip + Delete] | [Drop ETA]
/// Supports editing Trip, editing Route, editing Stop & Pickup/Drop timings,
/// deleting individual stops, and deleting the entire route.
class _TripDetailScreen extends ConsumerStatefulWidget {
  final int tripId;
  const _TripDetailScreen({required this.tripId});

  @override
  ConsumerState<_TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends ConsumerState<_TripDetailScreen> {
  final Map<int, ({String pickup, String drop})> _editedTimes = {};
  bool _savingTimes = false;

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
      await ref.read(apiClientProvider).put(
        '/admin/trips/${widget.tripId}/stop-times',
        data: {'stop_times': payload},
      );
      _editedTimes.clear();
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Stop timings saved!');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _savingTimes = false);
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

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Route Details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Route Code')),
              const SizedBox(height: 10),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Route Name')),
              const SizedBox(height: 10),
              TextField(controller: startCtrl, decoration: const InputDecoration(labelText: 'Start Point')),
              const SizedBox(height: 10),
              TextField(controller: endCtrl, decoration: const InputDecoration(labelText: 'End Point')),
              const SizedBox(height: 10),
              TextField(
                controller: distCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Distance (km, optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).patch('/admin/routes/${route['id']}', data: {
                  'route_code': codeCtrl.text.trim(),
                  'route_name': nameCtrl.text.trim(),
                  'start_point': startCtrl.text.trim(),
                  'end_point': endCtrl.text.trim(),
                  if (distCtrl.text.trim().isNotEmpty) 'distance_km': double.tryParse(distCtrl.text.trim()),
                });
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Save Route'),
          ),
        ],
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
          'This will permanently delete "${route['route_name']}" along with its stops and trips.\n\nIf students are currently assigned to this route, deletion will be blocked until they are reassigned.',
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

  Future<void> _deleteStopConfirm(RouteStop stop) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Stop?'),
        content: Text(
          'Delete "${stop.formOptionLabel}" from this route?\n\nIf students are assigned to this stop, deletion will be blocked until they are reassigned.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).delete('/admin/stops/${stop.id}');
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      _editedTimes.remove(stop.id);
      ref.invalidate(fleetOverviewProvider);
      showAppSnack(context, 'Stop deleted');
    }
  }

  Future<void> _editTripDialog(TripModel trip, List<BusModel> buses) async {
    final nameCtrl = TextEditingController(text: trip.tripName);
    int? busId = trip.busId;
    String dep = _timeToHhMm(trip.departureTime).isEmpty ? '07:00' : _timeToHhMm(trip.departureTime);
    String arr = _timeToHhMm(trip.arrivalTime).isEmpty ? '08:15' : _timeToHhMm(trip.arrivalTime);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Edit ${trip.tripName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Trip Name')),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: buses.any((b) => b.id == busId) ? busId : null,
                  decoration: const InputDecoration(labelText: 'Assigned Bus'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Unassigned')),
                    ...buses.map((b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text('${b.busCode} (${b.registrationNo})'),
                        )),
                  ],
                  onChanged: (v) => setS(() => busId = v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickTimeHhMm(ctx, dep);
                          if (p != null) {
                            setS(() => dep = p);
                          }
                        },
                        icon: const Icon(Icons.schedule, size: 16),
                        label: Text('Dep $dep'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final p = await _pickTimeHhMm(ctx, arr);
                          if (p != null) {
                            setS(() => arr = p);
                          }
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
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ref.read(apiClientProvider).patch('/admin/trips/${trip.id}', data: {
                    'trip_name': nameCtrl.text.trim(),
                    'bus_id': busId,
                    'departure_time': '$dep:00',
                    'arrival_time': '$arr:00',
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
                }
              },
              child: const Text('Save Trip'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Trip updated!');
    }
  }

  Future<void> _editStopDialog(RouteStop s) async {
    final labelCtrl = TextEditingController(text: s.formOptionLabel);
    final nameCtrl = TextEditingController(text: s.displayName);
    final orderCtrl = TextEditingController(text: '${s.stopOrder}');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit Stop ${s.stopCode}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: labelCtrl, decoration: const InputDecoration(labelText: 'Form Label')),
              const SizedBox(height: 8),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Display Name')),
              const SizedBox(height: 8),
              TextField(controller: orderCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stop Order')),
            ],
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () {
              Navigator.pop(ctx, false);
              _deleteStopConfirm(s);
            },
            child: const Text('Delete'),
          ),
          const Spacer(),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).patch('/admin/stops/${s.id}', data: {
                  'form_option_label': labelCtrl.text.trim(),
                  'display_name': nameCtrl.text.trim(),
                  'stop_order': int.tryParse(orderCtrl.text.trim()) ?? s.stopOrder,
                });
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.invalidate(fleetOverviewProvider);
      if (mounted) showAppSnack(context, 'Stop updated!');
    }
  }

  Future<void> _openAddStopsFromFormSheet(int routeId) async {
    final added = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddStopsFromFormSheet(routeId: routeId),
    );
    if (added != null && added > 0 && mounted) {
      ref.invalidate(fleetOverviewProvider);
      showAppSnack(context, 'Added $added stop(s) from Admission Form!');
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
        final routeStops = (data['stops'] as List<dynamic>? ?? [])
            .map((e) => RouteStop.fromJson(e as Map<String, dynamic>))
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
                onSelected: (v) {
                  if (v == 'edit_trip') {
                    _editTripDialog(trip, buses);
                  } else if (v == 'edit_route' && route != null) {
                    _editRouteDialog(route);
                  } else if (v == 'delete_route' && route != null) {
                    _deleteRouteConfirm(route);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit_trip', child: Text('Edit Trip & Bus')),
                  PopupMenuItem(value: 'edit_route', child: Text('Edit Route')),
                  PopupMenuItem(
                    value: 'delete_route',
                    child: Text('Delete Route', style: TextStyle(color: AppColors.danger)),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Compact pill action bar (like Where-Is-My-Train header)
              Container(
                width: double.infinity,
                color: AppColors.primary,
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _pillButton(
                        icon: Icons.directions_bus,
                        label: trip.busCode ?? 'Bus TBD',
                        filled: true,
                        onTap: () => _editTripDialog(trip, buses),
                      ),
                      const SizedBox(width: 8),
                      _pillButton(
                        icon: Icons.add_location_alt_outlined,
                        label: 'Add Stop',
                        onTap: () => _openAddStopsFromFormSheet(trip.routeId),
                      ),
                      const SizedBox(width: 8),
                      _pillButton(
                        icon: Icons.schedule,
                        label: 'Edit Trip',
                        onTap: () => _editTripDialog(trip, buses),
                      ),
                      if (route != null) ...[
                        const SizedBox(width: 8),
                        _pillButton(
                          icon: Icons.edit_outlined,
                          label: 'Edit Route',
                          onTap: () => _editRouteDialog(route),
                        ),
                        const SizedBox(width: 8),
                        _pillButton(
                          icon: Icons.delete_outline,
                          label: 'Delete Route',
                          onTap: () => _deleteRouteConfirm(route),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              // Dark column header strip: Pickup | Route Info | Drop
              Container(
                width: double.infinity,
                color: const Color(0xFF1F2933),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(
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
              // Continuous vertical route timeline
              Expanded(
                child: routeStops.isEmpty
                    ? const EmptyState(
                        icon: Icons.alt_route,
                        title: 'No stops on this route',
                        message: 'New stops submitted via the Admission Form will appear here automatically.',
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

                            return IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Left Pickup ETA (tap to edit)
                                  SizedBox(
                                    width: 82,
                                    child: InkWell(
                                      onTap: () async {
                                        final picked = await _pickTimeHhMm(context, eta.pickup);
                                        if (picked != null) {
                                          setState(() {
                                            _editedTimes[s.id] = (pickup: picked, drop: eta.drop);
                                          });
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(10, 14, 4, 14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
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
                                  // Center thick vertical track + dot node
                                  SizedBox(
                                    width: 28,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Column(
                                          children: [
                                            Expanded(
                                              child: Container(
                                                width: 9,
                                                color: isFirst ? Colors.transparent : const Color(0xFF9AC8CF),
                                              ),
                                            ),
                                            Expanded(
                                              child: Container(
                                                width: 9,
                                                color: isLast ? Colors.transparent : const Color(0xFF9AC8CF),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Container(
                                          width: modified ? 14 : 11,
                                          height: modified ? 14 : 11,
                                          decoration: BoxDecoration(
                                            color: modified ? AppColors.accent : AppColors.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 1.5),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Middle Stop name + compact Platform-style edit chip + delete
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
                                      padding: const EdgeInsets.fromLTRB(8, 13, 2, 13),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  s.formOptionLabel,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w700,
                                                    color: Color(0xFF1F2933),
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 6,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      'Stop #${s.stopOrder} · ${Formatters.money(s.defaultMonthlyFee, decimals: false)}',
                                                      style: const TextStyle(
                                                        fontSize: 11.5,
                                                        color: AppColors.textSecondary,
                                                      ),
                                                    ),
                                                    InkWell(
                                                      borderRadius: BorderRadius.circular(6),
                                                      onTap: () => _editStopDialog(s),
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: Colors.white,
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(color: const Color(0xFFCBD5E1)),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            Text(
                                                              s.stopCode,
                                                              style: const TextStyle(
                                                                fontSize: 11,
                                                                fontWeight: FontWeight.w700,
                                                                color: AppColors.primaryDark,
                                                              ),
                                                            ),
                                                            const SizedBox(width: 3),
                                                            const Icon(Icons.edit, size: 11, color: AppColors.primary),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            tooltip: 'Delete stop',
                                            icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                                            onPressed: () => _deleteStopConfirm(s),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Right Drop ETA (tap to edit)
                                  SizedBox(
                                    width: 78,
                                    child: InkWell(
                                      onTap: () async {
                                        final picked = await _pickTimeHhMm(context, eta.drop);
                                        if (picked != null) {
                                          setState(() {
                                            _editedTimes[s.id] = (pickup: eta.pickup, drop: picked);
                                          });
                                        }
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(4, 14, 10, 14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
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
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
              // Clean white footer bar (like Where-Is-My-Train bottom sheet)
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
                    child: Row(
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

class _AddStopsFromFormSheet extends ConsumerStatefulWidget {
  final int routeId;
  const _AddStopsFromFormSheet({required this.routeId});

  @override
  ConsumerState<_AddStopsFromFormSheet> createState() =>
      _AddStopsFromFormSheetState();
}

class _AddStopsFromFormSheetState extends ConsumerState<_AddStopsFromFormSheet> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _available = [];
  final Set<String> _selectedLabels = {};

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
      final data = await ref
          .read(apiClientProvider)
          .get('/admin/routes/${widget.routeId}/available-stops')
          as Map<String, dynamic>;
      _available = (data['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSelected() async {
    if (_selectedLabels.isEmpty) return;
    setState(() => _saving = true);
    try {
      final res = await ref.read(apiClientProvider).post(
        '/admin/routes/${widget.routeId}/stops/bulk',
        data: {'form_option_labels': _selectedLabels.toList()},
      ) as Map<String, dynamic>;
      final added = (res['added'] as num?)?.toInt() ?? _selectedLabels.length;
      if (mounted) Navigator.pop(context, added);
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Add Stops from Admission Form',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 3),
              const Text(
                'Select stops using checkboxes. Manual typing is disabled because stops come from the Admission Form.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 10),
              if (!_loading && _error == null && _available.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      ActionChip(
                        label: const Text('Select All', style: TextStyle(fontSize: 12)),
                        onPressed: () => setState(() {
                          for (final item in _available) {
                            final lbl = item['form_option_label']?.toString() ?? '';
                            if (lbl.isNotEmpty) _selectedLabels.add(lbl);
                          }
                        }),
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        label: const Text('Clear', style: TextStyle(fontSize: 12)),
                        onPressed: () => setState(() => _selectedLabels.clear()),
                      ),
                      const Spacer(),
                      Text(
                        '${_selectedLabels.length} selected',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              Flexible(
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(28),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    : _error != null
                        ? ErrorState(message: _error!, onRetry: _load)
                        : _available.isEmpty
                            ? const EmptyState(
                                icon: Icons.check_circle_outline,
                                title: 'All Admission Form stops already added',
                                message: 'Every stop from the VR Travels Admission Form is already on this route.',
                              )
                            : Container(
                                decoration: BoxDecoration(
                                  color: AppColors.canvas,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: _available.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1),
                                  itemBuilder: (_, idx) {
                                    final item = _available[idx];
                                    final label = item['form_option_label']?.toString() ?? '';
                                    final code = item['stop_code']?.toString() ?? '';
                                    final display = item['display_name']?.toString() ?? '';
                                    final checked = _selectedLabels.contains(label);
                                    return CheckboxListTile(
                                      value: checked,
                                      activeColor: AppColors.primary,
                                      controlAffinity: ListTileControlAffinity.leading,
                                      onChanged: (v) => setState(() {
                                        if (v == true) {
                                          _selectedLabels.add(label);
                                        } else {
                                          _selectedLabels.remove(label);
                                        }
                                      }),
                                      title: Text(
                                        label,
                                        style: TextStyle(
                                          fontWeight: checked ? FontWeight.w800 : FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      subtitle: Text(
                                        display,
                                        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                                      ),
                                      secondary: CircleAvatar(
                                        radius: 14,
                                        backgroundColor: AppColors.cream,
                                        child: Text(
                                          code,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: (_saving || _selectedLabels.isEmpty) ? null : _saveSelected,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.add_location_alt),
                      label: Text(
                        _saving
                            ? 'Adding...'
                            : 'Add ${_selectedLabels.length} Stop(s)',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.tr('edit_stop')} ${s.stopCode}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: 'Form Label'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Display Name'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.tr('cancel'))),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).patch('/admin/stops/${s.id}', data: {
                  'form_option_label': labelCtrl.text.trim(),
                  'display_name': nameCtrl.text.trim(),
                });
                ref.invalidate(fleetOverviewProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: Text(l10n.tr('update')),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteStop(BuildContext context, RouteStop s, AppL10n l10n) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('delete_stop')),
        content: Text('Delete "${s.formOptionLabel}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).delete('/admin/stops/${s.id}');
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: Text(l10n.tr('delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) showAppSnack(context, 'Stop deleted');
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

  String _suggestNextCode(int routeId) {
    final used = stops
        .where((s) => s.routeId == routeId)
        .map((s) => s.stopCode.toUpperCase())
        .toSet();
    for (int i = 65; i <= 90; i++) {
      final letter = String.fromCharCode(i);
      if (!used.contains(letter)) return letter;
    }
    return 'S${stops.where((s) => s.routeId == routeId).length + 1}';
  }

  int _suggestNextOrder(int routeId) {
    final routeStops = stops.where((s) => s.routeId == routeId);
    if (routeStops.isEmpty) return 1;
    return routeStops.map((s) => s.stopOrder).reduce((a, b) => a > b ? a : b) + 1;
  }

  Future<void> _addStopDialog(BuildContext context, AppL10n l10n) async {
    if (routes.isEmpty) {
      showAppSnack(context, 'Create a form or route first before adding stops.', isError: true);
      return;
    }

    final activeTrip = _selectedTrip;
    int selectedRouteId = activeTrip != null
        ? (activeTrip['route_id'] as num).toInt()
        : (routes.first['id'] as num).toInt();
    final codeCtrl = TextEditingController(text: _suggestNextCode(selectedRouteId));
    final labelCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final orderCtrl = TextEditingController(text: '${_suggestNextOrder(selectedRouteId)}');
    final feeCtrl = TextEditingController(text: '1500');

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(l10n.tr('add_stop')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: routes.any((r) => (r['id'] as num).toInt() == selectedRouteId)
                      ? selectedRouteId
                      : (routes.first['id'] as num).toInt(),
                  decoration: const InputDecoration(labelText: 'Route'),
                  items: routes
                      .map((r) => DropdownMenuItem(
                            value: (r['id'] as num).toInt(),
                            child: Text('${r['route_code']} · ${r['route_name']}', overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setS(() {
                        selectedRouteId = v;
                        codeCtrl.text = _suggestNextCode(v);
                        orderCtrl.text = '${_suggestNextOrder(v)}';
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(labelText: 'Stop Code', hintText: 'e.g. T'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: orderCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Stop Order'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Stop Name', hintText: 'e.g. Station Road'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: labelCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Admission Form Label (optional)',
                    hintText: 'Auto: T. STATION ROAD',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: feeCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Default Monthly Fee (₹)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.tr('cancel'))),
            ElevatedButton(
              onPressed: () async {
                final code = codeCtrl.text.trim().toUpperCase();
                final rawName = nameCtrl.text.trim();
                final rawLabel = labelCtrl.text.trim();
                final finalLabel = rawLabel.isNotEmpty
                    ? rawLabel
                    : (rawName.isNotEmpty ? '$code. ${rawName.toUpperCase()}' : '');
                final finalDisplay = rawName.isNotEmpty
                    ? rawName
                    : finalLabel.replaceFirst(RegExp(r'^[A-Z0-9]{1,4}\.\s*'), '');

                if (code.isEmpty || finalLabel.length < 2) {
                  showAppSnack(ctx, 'Enter Stop Code and Stop Name.', isError: true);
                  return;
                }

                try {
                  await ref.read(apiClientProvider).post(
                    '/admin/routes/$selectedRouteId/stops',
                    data: {
                      'stop_code': code,
                      'form_option_label': finalLabel,
                      'display_name': finalDisplay,
                      'stop_order': int.tryParse(orderCtrl.text.trim()) ?? _suggestNextOrder(selectedRouteId),
                      'default_monthly_fee': double.tryParse(feeCtrl.text.trim()) ?? 0,
                    },
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
                }
              },
              child: Text(l10n.tr('add_stop')),
            ),
          ],
        ),
      ),
    );

    if (added == true) {
      ref.invalidate(fleetOverviewProvider);
      if (context.mounted) {
        showAppSnack(context, l10n.tr('stop_added_synced'));
      }
    }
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addStopDialog(context, l10n),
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
                                onSelected: (_) => setState(() => _selectedTripId = tid),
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
          if (selectedTrip != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                      '${selectedTrip['trip_name']} · ${selectedTrip['route_name'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  Text(
                    '${tripStops.length} ${l10n.tr('stops')}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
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
                              onPressed: () => _deleteStop(context, s, l10n),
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
    final codeCtrl = TextEditingController();
    final regCtrl = TextEditingController();
    final capCtrl = TextEditingController(text: '50');
    final driverCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Bus'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Bus Code (e.g. BUS-03)')),
              const SizedBox(height: 8),
              TextField(controller: regCtrl, decoration: const InputDecoration(labelText: 'Registration No.')),
              const SizedBox(height: 8),
              TextField(controller: capCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Capacity')),
              const SizedBox(height: 8),
              TextField(controller: driverCtrl, decoration: const InputDecoration(labelText: 'Driver Name')),
              const SizedBox(height: 8),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Driver Phone')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).post('/admin/buses', data: {
                  'bus_code': codeCtrl.text.trim(),
                  'registration_no': regCtrl.text.trim(),
                  'capacity': int.tryParse(capCtrl.text) ?? 40,
                  'driver_name': driverCtrl.text.trim(),
                  'driver_phone': phoneCtrl.text.trim(),
                });
                ref.invalidate(fleetOverviewProvider);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addBus(context, ref),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Bus'),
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
              title: Text('${b.busCode} · ${b.registrationNo}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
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
