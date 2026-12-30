import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_l10n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

final studentRouteProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final userId = ref.watch(authProvider.select((a) => a.user?.id));
  if (userId == null) return const [];
  final data =
      await ref.read(apiClientProvider).get('/student/route')
          as Map<String, dynamic>;
  return (data['trips'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
});

class StudentRouteScreen extends ConsumerWidget {
  const StudentRouteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(studentRouteProvider);
    final l10n = AppL10n(ref.watch(appLanguageProvider));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        message: e.toString(),
        onRetry: () => ref.invalidate(studentRouteProvider),
      ),
      data: (trips) {
        if (trips.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(studentRouteProvider),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 120),
                EmptyState(
                  icon: Icons.alt_route,
                  title: l10n.tr('no_trip_assigned'),
                  message: l10n.tr('no_trip_assigned_msg'),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(studentRouteProvider),
          child: ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: trips.length,
            separatorBuilder: (_, _) => const SizedBox(height: 16),
            itemBuilder: (context, idx) => _TripCard(trip: trips[idx], l10n: l10n),
          ),
        );
      },
    );
  }
}

class _TripCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final AppL10n l10n;
  const _TripCard({required this.trip, required this.l10n});

  @override
  Widget build(BuildContext context) {
    final stops = (trip['stops'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final myStop = stops.where((s) => s['is_my_stop'] == true).firstOrNull;
    final driverPhone = trip['driver_phone']?.toString() ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Trip summary hero card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.primaryDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accentGold,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      trip['trip_name']?.toString() ?? 'Trip',
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    trip['route_code']?.toString() ?? '',
                    style: const TextStyle(
                      color: AppColors.cream,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  if (trip['bus_code'] != null &&
                      trip['bus_code'].toString().trim().isNotEmpty)
                    Text(
                      [
                        trip['bus_code']?.toString().trim() ?? '',
                        trip['registration_no']?.toString().trim() ?? '',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                trip['route_name']?.toString() ?? 'College Bus Route',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(
                    Icons.schedule,
                    color: AppColors.accentGold,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${l10n.tr('departs')} ${Formatters.time12h(trip['departure_time']?.toString())}  →  ${l10n.tr('arrives')} ${Formatters.time12h(trip['arrival_time']?.toString())}',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
              if (myStop != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        color: AppColors.accentGold,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.tr('your_pickup_stop'),
                              style: const TextStyle(
                                color: AppColors.cream,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              myStop['form_option_label']?.toString() ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Formatters.time12h(
                              myStop['pickup_eta_time']?.toString(),
                            ),
                            style: const TextStyle(
                              color: AppColors.accentGold,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            l10n.tr('pickup_eta'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Driver contact card
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppColors.cream,
              child: Icon(Icons.person_pin, color: AppColors.primary),
            ),
            title: Text(
              trip['driver_name']?.toString() ?? l10n.tr('driver_pending'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            subtitle: Text(
              driverPhone.isNotEmpty
                  ? '${l10n.tr('bus_driver')} · $driverPhone'
                  : l10n.tr('phone_not_updated'),
              style: const TextStyle(fontSize: 12.5),
            ),
            trailing: driverPhone.isNotEmpty
                ? IconButton.filled(
                    onPressed: () => Formatters.callPhone(driverPhone),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.success,
                    ),
                    icon: const Icon(Icons.call, color: Colors.white),
                    tooltip: l10n.tr('call_driver'),
                  )
                : null,
          ),
        ),
        const SizedBox(height: 12),
        // Route stops timeline (A–S)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l10n.tr('all_route_stops')} (${stops.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 10),
                for (int i = 0; i < stops.length; i++)
                  _StopTimelineTile(
                    stop: stops[i],
                    isFirst: i == 0,
                    isLast: i == stops.length - 1,
                    l10n: l10n,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StopTimelineTile extends StatelessWidget {
  final Map<String, dynamic> stop;
  final bool isFirst;
  final bool isLast;
  final AppL10n l10n;

  const _StopTimelineTile({
    required this.stop,
    required this.isFirst,
    required this.isLast,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final mine = stop['is_my_stop'] == true;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Expanded(
                  child: Container(
                    width: 2,
                    color: isFirst ? Colors.transparent : AppColors.border,
                  ),
                ),
                Container(
                  width: mine ? 16 : 10,
                  height: mine ? 16 : 10,
                  decoration: BoxDecoration(
                    color: mine ? AppColors.accent : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: mine ? AppColors.primaryDark : AppColors.primary,
                      width: mine ? 3 : 2,
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: isLast ? Colors.transparent : AppColors.border,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: mine ? AppColors.cream : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: mine ? Border.all(color: AppColors.accent) : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          stop['form_option_label']?.toString() ?? '',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: mine
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: mine
                                ? AppColors.primaryDark
                                : AppColors.textPrimary,
                          ),
                        ),
                        if (mine)
                          Text(
                            l10n.tr('your_boarding_stop'),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.warning,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Formatters.time12h(stop['pickup_eta_time']?.toString()),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: mine ? FontWeight.w800 : FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                      if (stop['drop_eta_time'] != null)
                        Text(
                          '${l10n.tr('drop')} ${Formatters.time12h(stop['drop_eta_time']?.toString())}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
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
