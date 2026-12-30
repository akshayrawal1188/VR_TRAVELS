import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../../../core/l10n/app_l10n.dart';
import '../../../core/models/models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common_widgets.dart';
import '../../auth/auth_provider.dart';
import '../routes/admin_routes_screen.dart';

class AdminExpensesScreen extends ConsumerStatefulWidget {
  const AdminExpensesScreen({super.key});

  @override
  ConsumerState<AdminExpensesScreen> createState() => _AdminExpensesScreenState();
}

class _AdminExpensesScreenState extends ConsumerState<AdminExpensesScreen> {
  final _uuid = const Uuid();
  bool _loading = true;
  String? _error;
  List<ExpenseCategory> _categories = [];
  List<ExpenseItem> _expenses = [];
  double _totalPosted = 0;
  int? _filterCategoryId;
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, 1);
    _to = DateTime(now.year, now.month + 1, 0);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        ref.read(apiClientProvider).get('/admin/expense-categories'),
        ref.read(apiClientProvider).get('/admin/expenses', query: {
          'from': Formatters.ymd(_from),
          'to': Formatters.ymd(_to),
          if (_filterCategoryId != null) 'category_id': _filterCategoryId,
        }),
      ]);
      final catMap = res[0] as Map<String, dynamic>;
      final expMap = res[1] as Map<String, dynamic>;
      _categories = (catMap['items'] as List<dynamic>? ?? [])
          .map((e) => ExpenseCategory.fromJson(e as Map<String, dynamic>))
          .toList();
      _expenses = (expMap['items'] as List<dynamic>? ?? [])
          .map((e) => ExpenseItem.fromJson(e as Map<String, dynamic>))
          .toList();
      _totalPosted = (expMap['total_posted'] as num?)?.toDouble() ?? 0;
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addExpense() async {
    if (_categories.isEmpty) return;
    final fleet = await ref.read(fleetOverviewProvider.future);
    final buses = (fleet['buses'] as List<dynamic>? ?? [])
        .map((e) => BusModel.fromJson(e as Map<String, dynamic>))
        .toList();

    int categoryId = _categories.first.id;
    int? busId;
    String mode = 'CASH';
    final titleCtrl = TextEditingController();
    final vendorCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: Formatters.ymd(DateTime.now()));
    final idemKey = _uuid.v4();

    if (!mounted) return;
    final l10n = AppL10n(ref.read(appLanguageProvider));
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.tr('log_expense'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: categoryId,
                  decoration: InputDecoration(labelText: l10n.tr('category')),
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setS(() => categoryId = v ?? categoryId),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: InputDecoration(labelText: l10n.tr('title_expense_hint'))),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l10n.tr('amount_rs')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: dateCtrl,
                        decoration: InputDecoration(labelText: l10n.tr('date_ymd')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: busId,
                  decoration: InputDecoration(labelText: l10n.tr('bus_optional')),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(l10n.tr('general_office'))),
                    ...buses.map((b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text('${b.busCode} (${b.registrationNo})'),
                        )),
                  ],
                  onChanged: (v) => setS(() => busId = v),
                ),
                const SizedBox(height: 10),
                TextField(controller: vendorCtrl, decoration: InputDecoration(labelText: l10n.tr('vendor_payee'))),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: InputDecoration(labelText: l10n.tr('payment_mode')),
                  items: [
                    DropdownMenuItem(value: 'CASH', child: Text(l10n.tr('mode_cash'))),
                    DropdownMenuItem(value: 'UPI', child: Text(l10n.tr('mode_upi'))),
                    DropdownMenuItem(value: 'BANK_TRANSFER', child: Text(l10n.tr('mode_bank_transfer'))),
                    DropdownMenuItem(value: 'CHEQUE', child: Text(l10n.tr('mode_cheque'))),
                  ],
                  onChanged: (v) => setS(() => mode = v ?? 'CASH'),
                ),
                const SizedBox(height: 10),
                TextField(controller: refCtrl, decoration: InputDecoration(labelText: l10n.tr('bill_ref_no'))),
                const SizedBox(height: 10),
                TextField(controller: notesCtrl, decoration: InputDecoration(labelText: l10n.tr('notes'))),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await ref.read(apiClientProvider).post(
                        '/admin/expenses',
                        idempotencyKey: idemKey,
                        data: {
                          'category_id': categoryId,
                          'bus_id': busId,
                          'title': titleCtrl.text.trim(),
                          'vendor_name': vendorCtrl.text.trim(),
                          'amount': double.tryParse(amountCtrl.text.trim()) ?? 0,
                          'expense_date': dateCtrl.text.trim(),
                          'payment_mode': mode,
                          'reference_no': refCtrl.text.trim(),
                          'notes': notesCtrl.text.trim(),
                        },
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
                    }
                  },
                  child: Text(l10n.tr('save_expense')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      await _load();
      if (mounted) showAppSnack(context, l10n.tr('expense_logged'));
    }
  }

  Future<void> _uploadBill(ExpenseItem item) async {
    final l10n = AppL10n(ref.read(appLanguageProvider));
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (xfile == null) return;
    try {
      await ref.read(apiClientProvider).uploadFile(
        '/admin/expenses/${item.id}/attachment',
        fieldName: 'file',
        filePath: xfile.path,
        fileName: xfile.name,
      );
      if (mounted) showAppSnack(context, l10n.tr('bill_photo_uploaded'));
      _load();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _voidExpense(ExpenseItem item) async {
    final l10n = AppL10n(ref.read(appLanguageProvider));
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${l10n.tr('void')} "${item.title}"?'),
        content: TextField(controller: ctrl, decoration: InputDecoration(labelText: l10n.tr('void_reason'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () async {
              try {
                await ref.read(apiClientProvider).post('/admin/expenses/${item.id}/void', data: {'reason': ctrl.text.trim()});
                if (ctx.mounted) Navigator.pop(ctx, true);
              } catch (e) {
                if (ctx.mounted) showAppSnack(ctx, e.toString(), isError: true);
              }
            },
            child: Text(l10n.tr('void')),
          ),
        ],
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        backgroundColor: AppColors.danger,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(l10n.tr('log_expense')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: KpiCard(
              title: '${l10n.tr('total_posted_expenses')} (${Formatters.date(Formatters.ymd(_from))} – ${Formatters.date(Formatters.ymd(_to))})',
              value: Formatters.money(_totalPosted),
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.danger,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(l10n.tr('all')),
                  selected: _filterCategoryId == null,
                  onSelected: (_) {
                    _filterCategoryId = null;
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                for (final c in _categories)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c.name),
                      selected: _filterCategoryId == c.id,
                      onSelected: (_) {
                        _filterCategoryId = c.id;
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
                    : _expenses.isEmpty
                        ? EmptyState(
                            icon: Icons.receipt_outlined,
                            title: l10n.tr('no_expenses_period'),
                            message: l10n.tr('no_expenses_msg'),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(14, 6, 14, 88),
                              itemCount: _expenses.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final e = _expenses[idx];
                                return Card(
                                  child: ListTile(
                                    title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    subtitle: Text(
                                      '${e.categoryName}${e.busCode != null ? " · ${e.busCode}" : ""} · ${Formatters.date(e.expenseDate)} · ${l10n.paymentModeLabel(e.paymentMode)}',
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          Formatters.money(e.amount, decimals: false),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: e.status == 'VOIDED'
                                                ? AppColors.textSecondary
                                                : AppColors.danger,
                                          ),
                                        ),
                                        StatusChip.forStatus(e.status),
                                      ],
                                    ),
                                    onTap: () => showModalBottomSheet<void>(
                                      context: context,
                                      builder: (ctx) => SafeArea(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ListTile(
                                              leading: const Icon(Icons.upload_file),
                                              title: Text(l10n.tr('upload_bill_photo')),
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                _uploadBill(e);
                                              },
                                            ),
                                            if (e.status == 'POSTED')
                                              ListTile(
                                                leading: const Icon(Icons.cancel_outlined, color: AppColors.danger),
                                                title: Text(l10n.tr('void_expense'), style: const TextStyle(color: AppColors.danger)),
                                                onTap: () {
                                                  Navigator.pop(ctx);
                                                  _voidExpense(e);
                                                },
                                              ),
                                          ],
                                        ),
                                      ),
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
