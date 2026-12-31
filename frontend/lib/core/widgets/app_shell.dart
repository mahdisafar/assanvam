import 'package:flutter/material.dart';

import '../app_config.dart';
import '../../features/loans/data/loan_models.dart';
import '../auth/app_controller.dart';
import '../theme/app_theme.dart';
import '../utils/persian.dart';

final class SessionScope extends InheritedWidget {
  const SessionScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final AppController controller;

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SessionScope>();
    if (scope == null) throw StateError('SessionScope پیدا نشد.');
    return scope.controller;
  }

  UserModel get currentUser => controller.user!;

  @override
  bool updateShouldNotify(SessionScope oldWidget) => false;
}

final class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.title,
    required this.eyebrow,
    required this.child,
    this.activeRoute = '',
    this.actions = const [],
    this.trailing,
  });

  final String title;
  final String eyebrow;
  final Widget child;
  final String activeRoute;
  final List<Widget> actions;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final controller = SessionScope.of(context);
    final user = controller.user!;
    final destinations = _destinations(user.role);
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const LedgerMark(compact: true),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16),
                  ),
                  Text(
                    eyebrow,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFC6D2DB),
                      fontSize: 10,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (actions.isNotEmpty) ...actions,
          IconButton(
            tooltip: 'خروج از حساب',
            onPressed: () => _confirmLogout(context, controller),
            icon: const Icon(Icons.logout_outlined),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.lg),
                color: AppColors.ink,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        LedgerMark(compact: true),
                        SizedBox(width: AppSpacing.sm),
                        Text(
                          staffOnly ? 'آسان‌وام · پنل کارکنان' : 'دفتر اعتبار',
                          style: TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      user.name,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Persian.roleLabel(user.role),
                      style: const TextStyle(
                        color: Color(0xFFC6D2DB),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: NavigationDrawer(
                  selectedIndex: destinations.indexWhere(
                    (item) => item.$1 == activeRoute,
                  ),
                  onDestinationSelected: (index) {
                    Navigator.of(context).pop();
                    final route = destinations[index].$1;
                    if (route != activeRoute) {
                      Navigator.of(context).pushReplacementNamed(route);
                    }
                  },
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                      child: Text(
                        'میز کار',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                    ),
                    for (final destination in destinations)
                      NavigationDrawerDestination(
                        icon: Icon(destination.$3),
                        label: Text(destination.$2),
                      ),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        'دسترسی ${Persian.roleLabel(user.role)}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              SafeArea(
                top: false,
                child: ListTile(
                  leading: const Icon(
                    Icons.logout_outlined,
                    color: AppColors.danger,
                  ),
                  title: const Text('خروج از حساب'),
                  onTap: () => _confirmLogout(context, controller),
                ),
              ),
            ],
          ),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: AppColors.paper),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: child,
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: trailing,
    );
  }

  List<(String, String, IconData)> _destinations(String role) => switch (role) {
        'applicant' => const [
            ('/applicant', 'پرونده‌های من', Icons.folder_open_outlined),
            ('/loans/new', 'درخواست وام جدید', Icons.add_circle_outline),
          ],
        'officer' => const [
            ('/officer', 'صف بررسی کارشناسی', Icons.rule_outlined)
          ],
        'manager' => const [
            ('/manager', 'تصمیم‌های نهایی', Icons.verified_outlined),
          ],
        'reporter' => const [
            ('/reporter', 'خلاصه گزارش‌ها', Icons.query_stats_outlined),
          ],
        _ => const [],
      };

  Future<void> _confirmLogout(
    BuildContext context,
    AppController controller,
  ) async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('خروج از حساب'),
        content: const Text('نشست شما بسته می‌شود و به صفحه ورود بازمی‌گردید.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (shouldLogout != true || !context.mounted) return;
    await controller.logout();
    if (context.mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    }
  }
}

final class LedgerMark extends StatelessWidget {
  const LedgerMark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: compact ? 36 : 54,
      height: compact ? 36 : 54,
      decoration: BoxDecoration(
        color: AppColors.brass,
        borderRadius: BorderRadius.circular(compact ? 9 : 14),
        border: Border.all(color: AppColors.white.withValues(alpha: 0.2)),
      ),
      child: Icon(
        Icons.receipt_long_outlined,
        color: AppColors.ink,
        size: compact ? 22 : 30,
      ),
    );
  }
}

final class LedgerCard extends StatelessWidget {
  const LedgerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.accent,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A17324D),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              child: Container(width: 4, color: accent ?? AppColors.brass),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

final class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800, height: 1.5),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: AppColors.muted, height: 1.8),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (action == null) return heading;
        if (constraints.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading,
              const SizedBox(height: AppSpacing.md),
              action!,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: heading),
            const SizedBox(width: AppSpacing.md),
            action!,
          ],
        );
      },
    );
  }
}

final class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 18, height: 2, color: AppColors.brass),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

final class InfoRow extends StatelessWidget {
  const InfoRow({super.key, required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.muted),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DefaultTextStyle(
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium!
                  .copyWith(fontWeight: FontWeight.w600),
              child: value,
            ),
          ),
        ],
      ),
    );
  }
}
