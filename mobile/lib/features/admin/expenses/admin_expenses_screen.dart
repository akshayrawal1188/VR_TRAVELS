import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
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
                const Text('Log Expense', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: _categories
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (v) => setS(() => categoryId = v ?? categoryId),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title (e.g. Diesel Refill)')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: dateCtrl,
                        decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int?>(
                  initialValue: busId,
                  decoration: const InputDecoration(labelText: 'Bus (Optional)'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('General / Office')),
                    ...buses.map((b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text('${b.busCode} (${b.registrationNo})'),
                        )),
                  ],
                  onChanged: (v) => setS(() => busId = v),
                ),
                const SizedBox(height: 10),
                TextField(controller: vendorCtrl, decoration: const InputDecoration(labelText: 'Vendor / Payee')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: const InputDecoration(labelText: 'Payment Mode'),
                  items: const [
                    DropdownMenuItem(value: 'CASH', child: Text('Cash')),
                    DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                    DropdownMenuItem(value: 'BANK_TRANSFER', child: Text('Bank Transfer')),
                    DropdownMenuItem(value: 'CHEQUE', child: Text('Cheque')),
                  ],
                  onChanged: (v) => setS(() => mode = v ?? 'CASH'),
                ),
                const SizedBox(height: 10),
                TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Bill / Reference No.')),
                const SizedBox(height: 10),
                TextField(controller: notesCtrl, decoration: const InputDecoration(labelText: 'Notes')),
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
                  child: const Text('Save Expense'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == true) {
      await _load();
      if (mounted) showAppSnack(context, 'Expense logged');
    }
  }

  Future<void> _uploadBill(ExpenseItem item) async {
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
      if (mounted) showAppSnack(context, 'Bill photo uploaded');
      _load();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _voidExpense(ExpenseItem item) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Void "${item.title}"?'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Void Reason')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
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
            child: const Text('Void'),
          ),
        ],
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addExpense,
        backgroundColor: AppColors.danger,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Log Expense'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: KpiCard(
              title: 'Total Posted Expenses (${Formatters.date(Formatters.ymd(_from))} – ${Formatters.date(Formatters.ymd(_to))})',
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
                  label: const Text('All'),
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
                        ? const EmptyState(
                            icon: Icons.receipt_outlined,
                            title: 'No expenses logged in this period',
                            message: 'Tap "Log Expense" to record fuel, salaries, repairs, or misc costs.',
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
                                      '${e.categoryName}${e.busCode != null ? " · ${e.busCode}" : ""} · ${Formatters.date(e.expenseDate)} · ${e.paymentMode}',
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
                                              title: const Text('Upload Bill Photo'),
                                              onTap: () {
                                                Navigator.pop(ctx);
                                                _uploadBill(e);
                                              },
                                            ),
                                            if (e.status == 'POSTED')
                                              ListTile(
                                                leading: const Icon(Icons.cancel_outlined, color: AppColors.danger),
                                                title: const Text('Void Expense', style: TextStyle(color: AppColors.danger)),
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
