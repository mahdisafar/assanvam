import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_shell.dart';

final class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(color: AppColors.paper),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 850;
              final form = Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 450),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: child,
                  ),
                ),
              );
              if (!wide) return form;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 5, child: form),
                  const Expanded(flex: 4, child: _LedgerPanel()),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

final class _LedgerPanel extends StatelessWidget {
  const _LedgerPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.brass, width: 0.8),
      ),
      child: Stack(
        children: [
          Positioned(
            top: 28,
            bottom: 28,
            right: 34,
            child: Container(
              width: 1,
              color: AppColors.brass.withValues(alpha: 0.3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(38),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Row(
                  children: [
                    LedgerMark(),
                    SizedBox(width: AppSpacing.md),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'دفتر اعتبار',
                          style: TextStyle(
                            color: AppColors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'سامانه مدیریت درخواست وام',
                          style: TextStyle(
                            color: Color(0xFFC6D2DB),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 44),
                const Text(
                  'هر درخواست، یک پرونده روشن',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 27,
                    height: 1.65,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'از ثبت درخواست تا تصمیم نهایی و پرداخت، مسیر پرونده در یک نگاه در دسترس است.',
                  style: TextStyle(
                    color: Color(0xFFC6D2DB),
                    height: 2,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 34),
                const _LedgerPreview(),
                const SizedBox(height: 30),
                Row(
                  children: [
                    Container(width: 28, height: 2, color: AppColors.brass),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'شفافیت در تصمیم‌گیری، پیگیری آسان برای هر نقش',
                        style: TextStyle(
                          color: Color(0xFFC6D2DB),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final class _LedgerPreview extends StatelessWidget {
  const _LedgerPreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.12)),
      ),
      child: const Column(
        children: [
          _PreviewRow(
            'ثبت درخواست',
            'کامل',
            Icons.check_circle_outline,
            AppColors.brass,
          ),
          Divider(color: Color(0x33FFFFFF)),
          _PreviewRow(
            'بررسی کارشناسی',
            'در جریان',
            Icons.manage_search_outlined,
            AppColors.teal,
          ),
          Divider(color: Color(0x33FFFFFF)),
          _PreviewRow(
            'تصمیم نهایی',
            'در انتظار',
            Icons.verified_outlined,
            AppColors.muted,
          ),
        ],
      ),
    );
  }
}

final class _PreviewRow extends StatelessWidget {
  const _PreviewRow(this.label, this.value, this.icon, this.color);

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.white, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
