import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common_widgets.dart';
import 'auth_provider.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiClientProvider).post('/auth/change-password', data: {
        'current_password': _currentCtrl.text,
        'new_password': _newCtrl.text,
      });
      await ref.read(authProvider.notifier).markPasswordChanged();
      if (!mounted) return;
      final l10n = AppL10n(ref.read(appLanguageProvider));
      showAppSnack(context, l10n.tr('password_updated'));
      final user = ref.read(authProvider).user;
      context.go(user?.isAdmin == true ? '/admin' : '/student');
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final forced = ref.watch(authProvider).user?.mustChangePassword ?? false;
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('change_password'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (forced)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: AppColors.warningBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        l10n.tr('forced_pwd_notice'),
                        style: const TextStyle(
                          color: AppColors.warning,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  TextFormField(
                    controller: _currentCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: l10n.tr('current_password')),
                    validator: (v) =>
                        (v == null || v.isEmpty) ? l10n.tr('required_field') : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _newCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: l10n.tr('new_password_min')),
                    validator: (v) => (v == null || v.length < 6)
                        ? l10n.tr('min_6_chars')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _confirmCtrl,
                    obscureText: true,
                    decoration: InputDecoration(labelText: l10n.tr('confirm_new_password')),
                    validator: (v) => v != _newCtrl.text
                        ? l10n.tr('passwords_no_match')
                        : null,
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(l10n.tr('update_password')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
