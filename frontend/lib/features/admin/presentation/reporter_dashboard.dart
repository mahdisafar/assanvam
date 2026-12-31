import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/persian.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../loans/data/loan_models.dart';

final class ReporterDashboard extends StatefulWidget {
  const ReporterDashboard({super.key});

  @override
  State<ReporterDashboard> createState() => _ReporterDashboardState();
}

class _ReporterDashboardState extends State<ReporterDashboard> {
  ReporterSummaryModel? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final json =
          await SessionScope.of(context).api.getMap('/api/reporter/summary');
      if (!mounted) return;
      setState(() => _summary = ReporterSummaryModel.fromJson(json));
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'گزارش دریافت نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return AppShell(
      title: 'خلاصه گزارش‌ها',
      eyebrow: 'دفتر اعتبار / گزارش‌گر',
      activeRoute: '/reporter',
      actions: [
        IconButton(
          tooltip: 'به‌روزرسانی گزارش',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_outlined),
        ),
      ],
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const PageHeading(
              title: 'تصویر کلی درخواست‌های وام',
              subtitle:
                  'تعداد پرونده‌ها و مبالغ ثبت‌شده، بر اساس آخرین اطلاعات سامانه.',
            ),
            const SizedBox(height: AppSpacing.lg),
            const InlineMessage(
              message:
                  'این بخش فقط خواندنی است و برای مشاهده وضعیت پرونده‌ها طراحی شده است.',
              isError: false,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_loading)
              const LoadingState('در حال آماده‌سازی گزارش…')
            else if (_error != null)
              ErrorState(message: _error!, onRetry: _load)
            else if (summary == null)
              const EmptyState(
                title: 'گزارشی در دسترس نیست',
                message: 'اطلاعات خلاصه سامانه دریافت نشد.',
              )
            else ...[
              LayoutBuilder(
                builder: (context, constraints) {
                  final paidRatio = summary.totalAmount == 0
                      ? 0.0
                      : summary.paidAmount / summary.totalAmount;
                  final cards = [
                    MetricCard(
                      label: 'تعداد کل درخواست‌ها',
                      value: Persian.digits(summary.totalLoans),
                      caption: 'پرونده در تمام وضعیت‌ها',
                      icon: Icons.folder_outlined,
                      dark: true,
                    ),
                    MetricCard(
                      label: 'مجموع مبلغ درخواست‌ها',
                      value: Persian.money(summary.totalAmount),
                      caption: 'تومان',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    MetricCard(
                      label: 'مبلغ پرداخت‌شده',
                      value: Persian.money(summary.paidAmount),
                      caption:
                          '${Persian.digits((paidRatio * 100).round())} درصد از کل مبالغ',
                      icon: Icons.payments_outlined,
                    ),
                  ];
                  if (constraints.maxWidth >= 880) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var index = 0; index < cards.length; index++) ...[
                          Expanded(child: cards[index]),
                          if (index != cards.length - 1)
                            const SizedBox(width: AppSpacing.md),
                        ],
                      ],
                    );
                  }
                  return Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      for (final card in cards)
                        SizedBox(
                          width: constraints.maxWidth < 420
                              ? constraints.maxWidth
                              : (constraints.maxWidth - AppSpacing.md) / 2,
                          child: card,
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              if (summary.totalLoans == 0)
                const EmptyState(
                  title: 'هنوز درخواستی ثبت نشده است',
                  message:
                      'پس از ثبت اولین پرونده، توزیع وضعیت‌ها و مبالغ در این گزارش نمایش داده می‌شود.',
                  icon: Icons.query_stats_outlined,
                ),
              LedgerCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionTitle('توزیع پرونده‌ها بر اساس وضعیت'),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'هر سطر، تعداد پرونده‌ها و سهم آن وضعیت از کل درخواست‌ها را نشان می‌دهد.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.muted),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (var index = 0;
                        index < loanStatuses.length;
                        index++) ...[
                      _StatusSummaryRow(
                        status: loanStatuses[index],
                        count: summary.countFor(loanStatuses[index]),
                        total: summary.totalLoans,
                      ),
                      if (index != loanStatuses.length - 1)
                        const Divider(height: 20),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _StatusSummaryRow extends StatelessWidget {
  const _StatusSummaryRow({
    required this.status,
    required this.count,
    required this.total,
  });

  final String status;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusBadge(status, compact: true),
              const Spacer(),
              Text(
                '${Persian.digits(count)} پرونده',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 5,
              backgroundColor: AppColors.paper,
              valueColor: AlwaysStoppedAnimation<Color>(statusColor(status)),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${Persian.digits((ratio * 100).round())} درصد',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
