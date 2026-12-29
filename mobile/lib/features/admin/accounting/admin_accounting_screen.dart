import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/file_downloader.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';

class AdminAccountingScreen extends ConsumerStatefulWidget {
  const AdminAccountingScreen({super.key});

  @override
  ConsumerState<AdminAccountingScreen> createState() =>
      _AdminAccountingScreenState();
}

class _AdminAccountingScreenState extends ConsumerState<AdminAccountingScreen> {
  String _preset = 'THIS_MONTH';
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _ledger = [];
  List<Map<String, dynamic>> _monthly = [];
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    _applyPreset('THIS_MONTH', reload: false);
    _load();
  }

  void _applyPreset(String preset, {bool reload = true}) {
    final now = DateTime.now();
    _preset = preset;
    switch (preset) {
      case 'LAST_MONTH':
        _from = DateTime(now.year, now.month - 1, 1);
        _to = DateTime(now.year, now.month, 0);
      case 'THIS_YEAR':
        _from = DateTime(now.year, 1, 1);
        _to = DateTime(now.year, 12, 31);
      default:
        _from = DateTime(now.year, now.month, 1);
        _to = DateTime(now.year, now.month + 1, 0);
    }
    if (reload) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final q = {'from': Formatters.ymd(_from), 'to': Formatters.ymd(_to)};
      final results = await Future.wait([
        api.get('/admin/accounting/summary', query: q),
        api.get('/admin/accounting/ledger', query: q),
        api.get('/admin/accounting/charts', query: {'year': _from.year}),
      ]);
      _summary = results[0] as Map<String, dynamic>;
      _ledger = ((results[1] as Map<String, dynamic>)['items'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      _monthly = ((results[2] as Map<String, dynamic>)['monthly'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kpis = _summary['kpis'] as Map<String, dynamic>? ?? {};
    final byCat = (_summary['expense_by_category'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final p in [
                        ('THIS_MONTH', 'This Month'),
                        ('LAST_MONTH', 'Last Month'),
                        ('THIS_YEAR', 'This Year'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(p.$2),
                            selected: _preset == p.$1,
                            onSelected: (_) => _applyPreset(p.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Export CSV',
                onPressed: () => downloadAndOpenFile(
                  context: context,
                  api: ref.read(apiClientProvider),
                  path: '/admin/accounting/export',
                  query: {
                    'from': Formatters.ymd(_from),
                    'to': Formatters.ymd(_to),
                  },
                  shareInstead: true,
                ),
                icon: const Icon(Icons.download),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? ErrorState(message: _error!, onRetry: _load)
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 28),
                        children: [
                          GridView.count(
                            crossAxisCount: 2,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            childAspectRatio: 1.4,
                            children: [
                              KpiCard(
                                title: 'Net Fee Collected',
                                value: Formatters.money((kpis['net_fee_collected'] as num?) ?? 0, decimals: false),
                                icon: Icons.savings_outlined,
                                color: AppColors.success,
                                subtitle: 'Gross: ${Formatters.money((kpis['gross_fee_collected'] as num?) ?? 0, decimals: false)}',
                              ),
                              KpiCard(
                                title: 'Total Expenses',
                                value: Formatters.money((kpis['total_expenses'] as num?) ?? 0, decimals: false),
                                icon: Icons.money_off,
                                color: AppColors.danger,
                                subtitle: '${kpis['expense_count'] ?? 0} entries',
                              ),
                              KpiCard(
                                title: 'Net Surplus / Profit',
                                value: Formatters.money((kpis['net_surplus'] as num?) ?? 0, decimals: false),
                                icon: Icons.trending_up,
                                color: ((kpis['net_surplus'] as num?) ?? 0) >= 0
                                    ? AppColors.primary
                                    : AppColors.danger,
                                subtitle: 'Net Fees − Expenses',
                              ),
                              KpiCard(
                                title: 'Pending Dues',
                                value: Formatters.money((kpis['pending_dues'] as num?) ?? 0, decimals: false),
                                icon: Icons.pending_actions,
                                color: AppColors.warning,
                                subtitle: 'Billed: ${Formatters.money((kpis['base_billed'] as num?) ?? 0, decimals: false)}',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Additions, Deductions & Voids',
                                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                                  const SizedBox(height: 8),
                                  InfoRow(
                                    label: 'Additions / Fines',
                                    value: Formatters.money((kpis['total_additions'] as num?) ?? 0),
                                  ),
                                  InfoRow(
                                    label: 'Deductions / Disc.',
                                    value: Formatters.money((kpis['total_deductions'] as num?) ?? 0),
                                  ),
                                  InfoRow(
                                    label: 'Refunds Issued',
                                    value: Formatters.money((kpis['total_refunds'] as num?) ?? 0),
                                  ),
                                  InfoRow(
                                    label: 'Voided Fees',
                                    value: '${kpis['voided_fee_count'] ?? 0} (${Formatters.money((kpis['voided_fee_amount'] as num?) ?? 0)})',
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_monthly.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Monthly Collections vs Expenses (${_from.year})',
                                        style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      height: 200,
                                      child: BarChart(
                                        BarChartData(
                                          gridData: const FlGridData(show: true, drawVerticalLine: false),
                                          borderData: FlBorderData(show: false),
                                          titlesData: FlTitlesData(
                                            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                            bottomTitles: AxisTitles(
                                              sideTitles: SideTitles(
                                                showTitles: true,
                                                getTitlesWidget: (val, _) {
                                                  final i = val.toInt();
                                                  if (i < 0 || i >= _monthly.length) return const SizedBox();
                                                  return Text(_monthly[i]['label'].toString(),
                                                      style: const TextStyle(fontSize: 10));
                                                },
                                              ),
                                            ),
                                          ),
                                          barGroups: [
                                            for (int i = 0; i < _monthly.length; i++)
                                              BarChartGroupData(
                                                x: i,
                                                barRods: [
                                                  BarChartRodData(
                                                    toY: (_monthly[i]['collected'] as num?)?.toDouble() ?? 0,
                                                    color: AppColors.success,
                                                    width: 7,
                                                  ),
                                                  BarChartRodData(
                                                    toY: (_monthly[i]['expenses'] as num?)?.toDouble() ?? 0,
                                                    color: AppColors.danger,
                                                    width: 7,
                                                  ),
                                                ],
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (byCat.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Expenses by Category',
                                        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primaryDark)),
                                    const SizedBox(height: 8),
                                    for (final c in byCat)
                                      InfoRow(
                                        label: c['name']?.toString() ?? '',
                                        value: Formatters.money((c['total'] as num?) ?? 0),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          const Text('Cashbook Ledger',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.primaryDark)),
                          const SizedBox(height: 8),
                          if (_ledger.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Center(child: Text('No posted transactions in this period.')),
                              ),
                            )
                          else
                            for (final tx in _ledger)
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: tx['flow'] == 'IN' ? AppColors.successBg : AppColors.dangerBg,
                                    child: Icon(
                                      tx['flow'] == 'IN' ? Icons.south_west : Icons.north_east,
                                      color: tx['flow'] == 'IN' ? AppColors.success : AppColors.danger,
                                      size: 18,
                                    ),
                                  ),
                                  title: Text(tx['party']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                  subtitle: Text('${tx['category']} · ${tx['ref_no']} · ${Formatters.date(tx['txn_date']?.toString())}'),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${tx['flow'] == 'IN' ? '+' : '-'}${Formatters.money((tx['amount'] as num?) ?? 0, decimals: false)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: tx['flow'] == 'IN' ? AppColors.success : AppColors.danger,
                                        ),
                                      ),
                                      Text(
                                        'Bal: ${Formatters.money((tx['running_balance'] as num?) ?? 0, decimals: false)}',
                                        style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }
}
