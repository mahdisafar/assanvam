import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_shell.dart';
import 'auth_layout.dart';

final class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = SessionScope.of(context);
    final authenticated = controller.isAuthenticated;
    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.paleBrass,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.brass),
              ),
              child: const Text(
                '۴۰۴',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'این صفحه در دفتر اعتبار پیدا نشد',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'نشانی موردنظر درست نیست یا صفحه جابه‌جا شده است. از میز کار خود ادامه دهید.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.muted, height: 1.9),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil(
                authenticated ? controller.homeRoute : '/login',
                (_) => false,
              ),
              icon: Icon(
                authenticated ? Icons.dashboard_outlined : Icons.login_outlined,
              ),
              label: Text(
                authenticated ? 'بازگشت به میز کار' : 'رفتن به صفحه ورود',
              ),
            ),
          ],
        ),
      ),
    );
    if (!authenticated) {
      return AuthLayout(child: SingleChildScrollView(child: content));
    }
    return AppShell(
      title: 'صفحه پیدا نشد',
      eyebrow: 'دفتر اعتبار / خطای ۴۰۴',
      activeRoute: controller.homeRoute,
      child: SingleChildScrollView(child: content),
    );
  }
}
