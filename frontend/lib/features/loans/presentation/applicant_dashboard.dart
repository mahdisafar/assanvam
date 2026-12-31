import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/persian.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/loan_list_tile.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/loan_models.dart';

final class ApplicantDashboard extends StatefulWidget {
  const ApplicantDashboard({super.key});

  @override
  State<ApplicantDashboard> createState() => _ApplicantDashboardState();
}

class _ApplicantDashboardState extends State<ApplicantDashboard> {
  ApiClient get _api => SessionScope.of(context).api;
  List<LoanDetailModel> _loans = const [];
  bool _loading = true;
  String? _error;
  String? _success;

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
      final data = await _api.getList('/api/loans/mine');
      if (!mounted) return;
      setState(() {
        _loans = data
            .whereType<Map<dynamic, dynamic>>()
            .map((item) => LoanDetailModel.fromJson(_map(item)))
            .toList(growable: false);
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'پرونده‌ها دریافت نشدند. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForm() async {
    final created = await Navigator.of(context).pushNamed('/loans/new');
    if (created == true && mounted) {
      setState(() => _success = 'درخواست جدید با موفقیت ثبت شد.');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = SessionScope.of(context);
    final user = controller.user!;
    final totalAmount = _loans.fold<int>(0, (sum, loan) => sum + loan.amount);
    final activeCount = _loans
        .where(
          (loan) => const {
            'SUBMITTED',
            'UNDER_REVIEW',
            'NEEDS_FIX',
            'OFFICER_APPROVED',
            'APPROVED',
            'AUTO_ESCALATED',
          }.contains(loan.status),
        )
        .length;
    final latest = _loans.isEmpty ? null : _loans.first;

    return AppShell(
      title: 'میز کار متقاضی',
      eyebrow: 'دفتر اعتبار / پرونده‌های من',
      activeRoute: '/applicant',
      actions: [
        IconButton(
          tooltip: 'به‌روزرسانی',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_outlined),
        ),
      ],
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            PageHeading(
              title: '${user.name} عزیز، خوش آمدید',
              subtitle:
                  'وضعیت درخواست‌ها و سقف اعتبار شما را از اینجا پیگیری کنید.',
              action: FilledButton.icon(
                onPressed: _openForm,
                icon: const Icon(Icons.add_outlined),
                label: const Text('درخواست وام جدید'),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_success != null) ...[
              InlineMessage(
                message: _success!,
                isError: false,
                isSuccess: true,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (latest != null) ...[
              _CurrentApplicationCard(
                loan: latest,
                onOpen: () =>
                    Navigator.of(context).pushNamed('/loans/${latest.id}'),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final cards = [
                  MetricCard(
                    label: 'امتیاز اعتباری شما',
                    value: Persian.digits(user.creditScore),
                    caption: 'مبنای محاسبه سقف درخواست',
                    icon: Icons.speed_outlined,
                    dark: true,
                  ),
                  MetricCard(
                    label: 'سقف مبلغ درخواست',
                    value: Persian.money(user.creditLimit, withUnit: false),
                    caption: 'تومان؛ تعیین‌شده توسط سامانه',
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                  MetricCard(
                    label: 'پرونده‌های در جریان',
                    value: Persian.digits(activeCount),
                    caption: 'از مجموع ${Persian.digits(_loans.length)} پرونده',
                    icon: Icons.folder_copy_outlined,
                  ),
                ];
                if (constraints.maxWidth >= 850) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < cards.length; i++) ...[
                        Expanded(child: cards[i]),
                        if (i != cards.length - 1)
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
            const SizedBox(height: AppSpacing.md),
            MetricCard(
              label: 'مجموع مبلغ درخواست‌های شما',
              value: Persian.money(totalAmount),
              caption: 'بر اساس همه پرونده‌های ثبت‌شده',
              icon: Icons.summarize_outlined,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_loading && _loans.isEmpty)
              const LoadingState('در حال دریافت پرونده‌های شما…')
            else if (_error != null && _loans.isEmpty)
              ErrorState(message: _error!, onRetry: _load)
            else if (_loans.isEmpty)
              EmptyState(
                title: 'هنوز درخواستی ثبت نکرده‌اید',
                message:
                    'اولین درخواست وام را ثبت کنید؛ مسیر بررسی آن از همین صفحه قابل پیگیری است.',
                icon: Icons.post_add_outlined,
                action: FilledButton.icon(
                  onPressed: _openForm,
                  icon: const Icon(Icons.add_outlined),
                  label: const Text('ثبت اولین درخواست'),
                ),
              )
            else ...[
              if (_error != null) ...[
                InlineMessage(message: _error!, isError: true),
                const SizedBox(height: AppSpacing.md),
              ],
              const SizedBox(height: AppSpacing.lg),
              SectionTitle(
                'پرونده‌های من',
                trailing: Text(Persian.digits(_loans.length)),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final loan in _loans) ...[
                LoanListTile(
                  loan: loan,
                  onTap: () =>
                      Navigator.of(context).pushNamed('/loans/${loan.id}'),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

final class _CurrentApplicationCard extends StatelessWidget {
  const _CurrentApplicationCard({
    required this.loan,
    required this.onOpen,
  });

  final LoanDetailModel loan;
  final VoidCallback onOpen;

  String get _summary => switch (loan.status) {
        'SUBMITTED' => 'درخواست شما ثبت شده و در صف بررسی کارشناسی قرار دارد.',
        'UNDER_REVIEW' =>
          'کارشناس اعتباری در حال بررسی مدارک و شرایط درخواست شماست.',
        'NEEDS_FIX' =>
          'برای ادامهٔ بررسی، اصلاحات خواسته‌شده را در جزئیات پرونده ببینید.',
        'OFFICER_APPROVED' =>
          'بررسی کارشناسی تأیید شده و پرونده برای تصمیم نهایی ارسال شده است.',
        'APPROVED' =>
          'درخواست شما تأیید نهایی شده و برای ثبت پرداخت آماده است.',
        'REJECTED' =>
          'درخواست رد شده است؛ دلیل تصمیم در جزئیات همین پرونده درج شده.',
        'PAID' =>
          'وام پرداخت شده است؛ برنامهٔ اقساط را در جزئیات پرونده ببینید.',
        'AUTO_ESCALATED' =>
          'پرونده برای پیگیری بیشتر ارجاع شده است؛ وضعیت آن را همین‌جا دنبال کنید.',
        _ => 'آخرین وضعیت درخواست شما در این بخش نمایش داده می‌شود.',
      };

  String get _nextAction => switch (loan.status) {
        'SUBMITTED' =>
          'فعلاً اقدامی لازم نیست؛ بررسی کارشناسی به‌زودی آغاز می‌شود.',
        'UNDER_REVIEW' => 'در حال حاضر منتظر نتیجهٔ بررسی کارشناس باشید.',
        'NEEDS_FIX' => 'اقدام شما: مشاهدهٔ دلیل و اصلاح درخواست.',
        'OFFICER_APPROVED' => 'گام بعدی: تصمیم نهایی مدیر اعتبارات.',
        'APPROVED' => 'گام بعدی: ثبت پرداخت و ایجاد برنامهٔ اقساط.',
        'REJECTED' => 'برای دیدن علت تصمیم، جزئیات پرونده را باز کنید.',
        'PAID' => 'اقساط و تاریخ سررسید را در جزئیات پرونده ببینید.',
        'AUTO_ESCALATED' =>
          'در حال پیگیری است و فعلاً اقدامی از شما لازم نیست.',
        _ => 'جزئیات بیشتر را در صفحهٔ پرونده ببینید.',
      };

  int get _currentStep => switch (loan.status) {
        'SUBMITTED' => 1,
        'UNDER_REVIEW' || 'NEEDS_FIX' || 'AUTO_ESCALATED' || 'REJECTED' => 2,
        'OFFICER_APPROVED' => 3,
        'APPROVED' => 4,
        'PAID' => 5,
        _ => 0,
      };

  @override
  Widget build(BuildContext context) {
    final color = statusColor(loan.status);
    final lastUpdated = loan.updatedAt ?? loan.createdAt;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C17324D),
            blurRadius: 20,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: AppColors.ink,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: 18,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 520;
                  final identity = Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.track_changes_outlined,
                          color: AppColors.white,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'پیگیری درخواست',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: AppColors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'پرونده ${Persian.loanId(loan.id)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: const Color(0xFFD8E1E7)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        identity,
                        const SizedBox(height: AppSpacing.md),
                        StatusBadge(loan.status),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: AppSpacing.md),
                      StatusBadge(loan.status),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final compact = constraints.maxWidth < 620;
                      final status = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'وضعیت فعلی درخواست',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(color: AppColors.muted),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            statusLabel(loan.status),
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      );
                      final step = Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: statusBackground(loan.status),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: color.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          _currentStep == 0
                              ? 'وضعیت در حال تعیین'
                              : 'مرحله ${Persian.digits(_currentStep)} از ۵',
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                      if (compact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            status,
                            const SizedBox(height: AppSpacing.sm),
                            step,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: status),
                          step,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _summary,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppColors.ink,
                          height: 1.7,
                        ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      const Expanded(
                        child: SectionTitle('مسیر بررسی درخواست'),
                      ),
                      Text(
                        _currentStep == 0
                            ? 'وضعیت نامشخص'
                            : '${Persian.digits(_currentStep)} از ۵ مرحله',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ProcessStepRibbon(loan.status),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: statusBackground(loan.status),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: color.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(statusIcon(loan.status), color: color, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                loan.status == 'NEEDS_FIX'
                                    ? 'اقدام موردنیاز شما'
                                    : 'گام بعدی',
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _nextAction,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(height: 1.6),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Wrap(
                    spacing: AppSpacing.xl,
                    runSpacing: AppSpacing.md,
                    children: [
                      _LoanInfo(
                        label: 'مبلغ درخواست',
                        value: Persian.money(loan.amount),
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      _LoanInfo(
                        label: 'مدت بازپرداخت',
                        value: '${Persian.digits(loan.monthsCount)} ماه',
                        icon: Icons.calendar_month_outlined,
                      ),
                      _LoanInfo(
                        label: 'آخرین به‌روزرسانی',
                        value: Persian.date(lastUpdated),
                        icon: Icons.update_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(Icons.arrow_back_rounded),
                      label: Text(
                        loan.status == 'NEEDS_FIX'
                            ? 'مشاهدهٔ دلیل و اصلاح'
                            : 'مشاهدهٔ جزئیات پرونده',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final class _LoanInfo extends StatelessWidget {
  const _LoanInfo({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: AppColors.teal),
        const SizedBox(width: AppSpacing.xs),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: AppColors.muted),
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
      ],
    );
  }
}

Map<String, dynamic> _map(Map<dynamic, dynamic> value) => <String, dynamic>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
