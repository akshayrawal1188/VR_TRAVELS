import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_l10n.dart';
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
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final kpis = _summary['kpis'] as Map<String, dynamic>? ?? {};
    final byCat = (_summary['expense_by_category'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    final netCollected = (kpis['net_fee_collected'] as num?)?.toDouble() ?? 0;
    final studentFees =
        ((kpis['student_fee_net'] ?? kpis['gross_fee_collected']) as num?)
                ?.toDouble() ??
            0;
    final otherIncome = (kpis['other_income_total'] as num?)?.toDouble() ?? 0;
    final otherCount = (kpis['other_income_count'] as num?)?.toInt() ?? 0;
    final totalExpenses = (kpis['total_expenses'] as num?)?.toDouble() ?? 0;
    final expenseCount = (kpis['expense_count'] as num?)?.toInt() ?? 0;
    final netSurplus = (kpis['net_surplus'] as num?)?.toDouble() ?? 0;
    final pendingDues = (kpis['pending_dues'] as num?)?.toDouble() ?? 0;
    final baseBilled = (kpis['base_billed'] as num?)?.toDouble() ?? 0;

    return Column(
      children: [
        // Clean period selector + CSV export
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final p in [
                        ('THIS_MONTH', l10n.tr('this_month')),
                        ('LAST_MONTH', l10n.tr('last_month')),
                        ('THIS_YEAR', l10n.tr('this_year')),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              p.$2,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            selected: _preset == p.$1,
                            onSelected: (_) => _applyPreset(p.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: l10n.tr('export_csv'),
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
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
                        children: [
                          // Hero Card: Net Fee Collected (Student Fees + Other Income)
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.savings_outlined,
                                      color: AppColors.accentGold,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      l10n.tr('net_fee_collected'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  Formatters.money(netCollected, decimals: false),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 30,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${l10n.tr('student_fees')}: ${Formatters.money(studentFees, decimals: false)}   +   ${l10n.tr('other_income')}: ${Formatters.money(otherIncome, decimals: false)}',
                                  style: const TextStyle(
                                    color: AppColors.cream,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Expenses + Net Profit row (spacious & readable)
                          Row(
                            children: [
                              Expanded(
                                child: _SimpleSummaryTile(
                                  title: l10n.tr('total_expenses'),
                                  value: Formatters.money(totalExpenses, decimals: false),
                                  subtitle: '$expenseCount ${l10n.tr('entries')}',
                                  icon: Icons.account_balance_wallet_outlined,
                                  color: AppColors.danger,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _SimpleSummaryTile(
                                  title: l10n.tr('net_profit'),
                                  value: Formatters.money(netSurplus, decimals: false),
                                  subtitle: l10n.tr('income_minus_expenses'),
                                  icon: Icons.trending_up,
                                  color: netSurplus >= 0
                                      ? AppColors.success
                                      : AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Pending Dues card
                          _SimpleSummaryTile(
                            title: l10n.tr('pending_student_dues'),
                            value: Formatters.money(pendingDues, decimals: false),
                            subtitle: '${l10n.tr('total_billed')}: ${Formatters.money(baseBilled, decimals: false)}',
                            icon: Icons.pending_actions,
                            color: AppColors.warning,
                          ),
                          const SizedBox(height: 12),

                          // Clean Income Summary Card
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.tr('income_summary'),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _ReadableRow(
                                    label: l10n.tr('student_fees'),
                                    value: Formatters.money(studentFees, decimals: false),
                                  ),
                                  const SizedBox(height: 8),
                                  _ReadableRow(
                                    label: '${l10n.tr('other_income')} ($otherCount ${l10n.tr('trips_unit')})',
                                    value: Formatters.money(otherIncome, decimals: false),
                                  ),
                                  const Divider(height: 22),
                                  _ReadableRow(
                                    label: l10n.tr('total_income'),
                                    value: Formatters.money(netCollected, decimals: false),
                                    isBold: true,
                                    valueColor: AppColors.success,
                                  ),
                                ],
                              ),
                            ),
                          ),

                          if (_monthly.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${l10n.tr('monthly_income_vs_exp')} (${_from.year})',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        _LegendDot(color: AppColors.success, label: l10n.tr('income')),
                                        const SizedBox(width: 14),
                                        _LegendDot(color: AppColors.danger, label: l10n.tr('expenses')),
                                      ],
                                    ),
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
                                                  if (i < 0 || i >= _monthly.length) {
                                                    return const SizedBox();
                                                  }
                                                  return Padding(
                                                    padding: const EdgeInsets.only(top: 4),
                                                    child: Text(
                                                      _monthly[i]['label'].toString(),
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w600,
                                                        color: AppColors.textPrimary,
                                                      ),
                                                    ),
                                                  );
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
                                                    width: 8,
                                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                                  ),
                                                  BarChartRodData(
                                                    toY: (_monthly[i]['expenses'] as num?)?.toDouble() ?? 0,
                                                    color: AppColors.danger,
                                                    width: 8,
                                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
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
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n.tr('expenses_by_category'),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    for (final c in byCat) ...[
                                      _ReadableRow(
                                        label: c['name']?.toString() ?? '',
                                        value: Formatters.money((c['total'] as num?) ?? 0, decimals: false),
                                      ),
                                      const SizedBox(height: 8),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: 16),
                          Text(
                            l10n.tr('transaction_history'),
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (_ledger.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    l10n.tr('no_transactions_period'),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            for (final tx in _ledger)
                              Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 20,
                                    backgroundColor: tx['flow'] == 'IN'
                                        ? AppColors.successBg
                                        : AppColors.dangerBg,
                                    child: Icon(
                                      tx['flow'] == 'IN'
                                          ? Icons.south_west
                                          : Icons.north_east,
                                      color: tx['flow'] == 'IN'
                                          ? AppColors.success
                                          : AppColors.danger,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    tx['party']?.toString() ?? '',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '${l10n.categoryLabel(tx['category']?.toString() ?? '')} · ${Formatters.date(tx['txn_date']?.toString())}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${tx['flow'] == 'IN' ? '+' : '-'}${Formatters.money((tx['amount'] as num?) ?? 0, decimals: false)}',
                                        style: TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                          color: tx['flow'] == 'IN'
                                              ? AppColors.success
                                              : AppColors.danger,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${l10n.tr('bal_short')}: ${Formatters.money((tx['running_balance'] as num?) ?? 0, decimals: false)}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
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

class _SimpleSummaryTile extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _SimpleSummaryTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: color,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadableRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  const _ReadableRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: isBold ? 15.5 : 14.5,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
              color: isBold ? AppColors.primaryDark : AppColors.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 17 : 15,
            fontWeight: FontWeight.w800,
            color: valueColor ?? AppColors.primaryDark,
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}
