import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_l10n.dart';
import '../theme/app_theme.dart';

/// Public-friendly, large, high-contrast localized error view.
/// Technical errors are intentionally hidden from end users and logged only in debug output.
class AppErrorView extends StatelessWidget {
  final String message;
  final String? title;
  final VoidCallback? onRetry;
  final VoidCallback? onGoHome;
  final bool isNotFound;

  const AppErrorView({
    super.key,
    required this.message,
    this.title,
    this.onRetry,
    this.onGoHome,
    this.isNotFound = false,
  });

  ({IconData icon, Color iconColor, Color badgeBg, String titleKey, String hintKey}) _classify() {
    final lower = message.toLowerCase();
    if (isNotFound || lower.contains('not found') || lower.contains('no routes for location')) {
      return (
        icon: Icons.find_in_page_rounded,
        iconColor: AppColors.primary,
        badgeBg: AppColors.cream,
        titleKey: 'err_not_found_title',
        hintKey: 'err_not_found_hint',
      );
    }
    if (lower.contains('cannot reach') ||
        lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('connection error')) {
      return (
        icon: Icons.wifi_off_rounded,
        iconColor: AppColors.warning,
        badgeBg: AppColors.warningBg,
        titleKey: 'err_offline_title',
        hintKey: 'err_offline_hint',
      );
    }
    if (lower.contains('timed out') || lower.contains('timeout')) {
      return (
        icon: Icons.timer_off_rounded,
        iconColor: AppColors.warning,
        badgeBg: AppColors.warningBg,
        titleKey: 'err_timeout_title',
        hintKey: 'err_timeout_hint',
      );
    }
    if (lower.contains('unexpected response') ||
        lower.contains('not a subtype') ||
        lower.contains('format exception') ||
        lower.contains('server error') ||
        lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503')) {
      return (
        icon: Icons.cloud_off_rounded,
        iconColor: AppColors.primary,
        badgeBg: AppColors.infoBg,
        titleKey: 'err_server_title',
        hintKey: 'err_server_hint',
      );
    }
    return (
      icon: Icons.error_outline_rounded,
      iconColor: AppColors.danger,
      badgeBg: AppColors.dangerBg,
      titleKey: 'err_generic_title',
      hintKey: 'err_generic_hint',
    );
  }

  @override
  Widget build(BuildContext context) {
    final info = _classify();

    // Safely resolve translations even if rendered outside a ProviderScope.
    AppL10n l10n = const AppL10n(AppLanguage.en);
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      l10n = AppL10n(container.read(appLanguageProvider));
    } catch (_) {}

    final heading = title ?? l10n.tr(info.titleKey);
    final hint = l10n.tr(info.hintKey);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 34),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryDark.withValues(alpha: 0.08),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      color: info.badgeBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(info.icon, size: 58, color: info.iconColor),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  heading,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF334155),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
                if (onRetry != null)
                  SizedBox(
                    height: 54,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 24),
                      label: Text(l10n.tr('retry')),
                    ),
                  ),
                if (onRetry != null && onGoHome != null)
                  const SizedBox(height: 12),
                if (onGoHome != null)
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: const BorderSide(color: AppColors.primary, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onPressed: onGoHome,
                      icon: const Icon(Icons.home_rounded, size: 22),
                      label: Text(l10n.tr('go_home')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen Error Page used for GoRouter errors and fatal widget crashes.
class AppErrorScaffold extends StatelessWidget {
  final String message;
  final String? title;
  final VoidCallback? onRetry;
  final VoidCallback? onGoHome;
  final bool isNotFound;

  const AppErrorScaffold({
    super.key,
    required this.message,
    this.title,
    this.onRetry,
    this.onGoHome,
    this.isNotFound = false,
  });

  /// Safe fallback for `ErrorWidget.builder` (works even without Material/Directionality ancestors).
  static Widget fromFlutterError(FlutterErrorDetails details) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: AppColors.canvas,
        child: SafeArea(
          child: AppErrorView(
            message: details.exceptionAsString(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('VR Travels'),
      ),
      body: AppErrorView(
        message: message,
        title: title,
        onRetry: onRetry,
        onGoHome: onGoHome,
        isNotFound: isNotFound,
      ),
    );
  }
}
