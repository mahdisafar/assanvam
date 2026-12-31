import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/persian.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../../review/presentation/review_actions.dart';
import '../data/loan_models.dart';

final class LoanDetailPage extends StatefulWidget {
  const LoanDetailPage({super.key, required this.loanId});

  final int loanId;

  @override
  State<LoanDetailPage> createState() => _LoanDetailPageState();
}

class _LoanDetailPageState extends State<LoanDetailPage> {
  LoanDetailModel? _loan;
  List<StatusHistoryModel> _history = const [];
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
      final api = SessionScope.of(context).api;
      final loanJson = await api.getMap('/api/loans/${widget.loanId}');
      final historyJson = await api.getList(
        '/api/loans/${widget.loanId}/history',
      );
      if (!mounted) return;
      final loan = LoanDetailModel.fromJson(loanJson);
      final history = historyJson
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => StatusHistoryModel.fromJson(_map(item)))
          .toList();
      setState(() {
        _loan = loan;
        _history = history.isEmpty ? loan.history : history;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'جزئیات پرونده دریافت نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editLoan() async {
    final changed = await Navigator.of(context)
        .pushNamed('/loans/${widget.loanId}/edit', arguments: _loan);
    if (changed == true && mounted) {
      showAppSnackBar(
        context,
        'نسخه به‌روزرسانی‌شده پرونده نمایش داده می‌شود.',
      );
      await _load();
    }
  }

  String get _activeRoute => switch (SessionScope.of(context).user!.role) {
        'applicant' => '/applicant',
        'officer' => '/officer',
        'manager' => '/manager',
        _ => '/reporter',
      };

  @override
  Widget build(BuildContext context) {
    final loan = _loan;
    final user = SessionScope.of(context).user!;
    final canEdit = user.role == 'applicant' &&
        loan != null &&
        loan.status == 'NEEDS_FIX' &&
        loan.applicantId == user.id;
    return AppShell(
      title:
          loan == null ? 'جزئیات پرونده' : 'پرونده ${Persian.loanId(loan.id)}',
      eyebrow: 'دفتر اعتبار / جزئیات درخواست',
      activeRoute: _activeRoute,
      actions: [
        IconButton(
          tooltip: 'به‌روزرسانی',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh_outlined),
        ),
      ],
      child: _loading
          ? const LoadingState('در حال دریافت جزئیات پرونده…')
          : _error != null
              ? ErrorState(message: _error!, onRetry: _load)
              : loan == null
                  ? const EmptyState(
                      title: 'پرونده پیدا نشد',
                      message: 'اطلاعات این درخواست در دسترس نیست.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          PageHeading(
                            title: 'پرونده ${Persian.loanId(loan.id)}',
                            subtitle:
                                'درخواست ${loan.applicantName} • ثبت‌شده در ${Persian.date(loan.createdAt)}',
                            action: StatusBadge(loan.status),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          ProcessStepRibbon(loan.status),
                          const SizedBox(height: AppSpacing.md),
                          _LoanOverview(loan: loan),
                          if (loan.rejectionReason != null &&
                              (loan.status == 'NEEDS_FIX' ||
                                  loan.status == 'REJECTED')) ...[
                            const SizedBox(height: AppSpacing.md),
                            InlineMessage(
                              message: loan.status == 'NEEDS_FIX'
                                  ? 'دلیل نیازمند اصلاح: ${loan.rejectionReason}'
                                  : 'دلیل رد پرونده: ${loan.rejectionReason}',
                            ),
                          ],
                          if (canEdit) ...[
                            const SizedBox(height: AppSpacing.md),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _editLoan,
                                icon: const Icon(Icons.edit_outlined),
                                label:
                                    const Text('ویرایش اطلاعات و ارسال مجدد'),
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          ReviewActions(loan: loan, onChanged: _load),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SectionTitle('مشخصات درخواست'),
                                const SizedBox(height: AppSpacing.sm),
                                InfoRow(
                                  label: 'مبلغ درخواست',
                                  value: Text(Persian.money(loan.amount)),
                                ),
                                InfoRow(
                                  label: 'مدت بازپرداخت',
                                  value: Text(
                                    '${Persian.digits(loan.monthsCount)} ماه',
                                  ),
                                ),
                                InfoRow(
                                  label: 'متقاضی',
                                  value: Text(loan.applicantName),
                                ),
                                InfoRow(
                                  label: 'تاریخ ثبت',
                                  value: Text(Persian.dateTime(loan.createdAt)),
                                ),
                                InfoRow(
                                  label: 'آخرین تغییر',
                                  value: Text(Persian.dateTime(loan.updatedAt)),
                                ),
                                InfoRow(
                                    label: 'شرح منظور',
                                    value: Text(loan.purpose)),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SectionTitle(
                                  'ضامنان',
                                  trailing: Text(
                                    Persian.digits(loan.guarantors.length),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                if (loan.guarantors.isEmpty)
                                  const Text(
                                      'ضامنی برای این پرونده ثبت نشده است.')
                                else
                                  for (var index = 0;
                                      index < loan.guarantors.length;
                                      index++) ...[
                                    _GuarantorRow(
                                      guarantor: loan.guarantors[index],
                                      index: index,
                                    ),
                                    if (index != loan.guarantors.length - 1)
                                      const Divider(height: 22),
                                  ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SectionTitle(
                                  'برنامه اقساط',
                                  trailing: Text(
                                    Persian.digits(loan.installments.length),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                if (loan.installments.isEmpty)
                                  const EmptyState(
                                    title: 'برنامه اقساطی وجود ندارد',
                                    message:
                                        'پس از ثبت پرداخت توسط مدیر، اقساط در این بخش نمایش داده می‌شوند.',
                                    icon: Icons.event_note_outlined,
                                  )
                                else
                                  for (var index = 0;
                                      index < loan.installments.length;
                                      index++) ...[
                                    _InstallmentRow(
                                      installment: loan.installments[index],
                                      index: index,
                                    ),
                                    if (index != loan.installments.length - 1)
                                      const Divider(height: 20),
                                  ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SectionTitle('تاریخچه وضعیت پرونده'),
                                const SizedBox(height: AppSpacing.md),
                                if (_history.isEmpty)
                                  const EmptyState(
                                    title: 'رویدادی ثبت نشده',
                                    message:
                                        'تغییرات بعدی پرونده در این خط زمانی نمایش داده می‌شوند.',
                                    icon: Icons.history_outlined,
                                  )
                                else
                                  for (var index = 0;
                                      index < _history.length;
                                      index++)
                                    _HistoryEntry(
                                      entry: _history[index],
                                      isLast: index == _history.length - 1,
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

final class _LoanOverview extends StatelessWidget {
  const _LoanOverview({required this.loan});

  final LoanDetailModel loan;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.brass, width: 0.6),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final amount = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مبلغ درخواست وام',
                style: TextStyle(color: Color(0xFFC6D2DB), fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                Persian.money(loan.amount),
                style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${Persian.digits(loan.monthsCount)} ماه • ${Persian.digits(loan.guarantors.length)} ضامن',
                style: const TextStyle(color: Color(0xFFC6D2DB), fontSize: 12),
              ),
            ],
          );
          final stamp = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'مهر وضعیت پرونده',
                style: TextStyle(
                  color: AppColors.brass,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              StatusBadge(loan.status),
            ],
          );
          if (constraints.maxWidth >= 540) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: amount),
                const SizedBox(width: AppSpacing.lg),
                stamp,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              amount,
              const SizedBox(height: AppSpacing.md),
              Align(alignment: Alignment.centerRight, child: stamp),
            ],
          );
        },
      ),
    );
  }
}

final class _GuarantorRow extends StatelessWidget {
  const _GuarantorRow({required this.guarantor, required this.index});

  final GuarantorModel guarantor;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.paper,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              Persian.digits(index + 1),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  guarantor.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    guarantor.nationalCode,
                    textAlign: TextAlign.right,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: guarantor.isApproved
                  ? AppColors.paleSuccess
                  : AppColors.paper,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color:
                    guarantor.isApproved ? AppColors.success : AppColors.line,
              ),
            ),
            child: Text(
              guarantor.isApproved ? 'تأییدشده' : 'در انتظار بررسی',
              style: TextStyle(
                color:
                    guarantor.isApproved ? AppColors.success : AppColors.muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class _InstallmentRow extends StatelessWidget {
  const _InstallmentRow({required this.installment, required this.index});

  final InstallmentModel installment;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: installment.isPaid
                  ? AppColors.paleSuccess
                  : AppColors.paleTeal,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              Persian.digits(index + 1),
              style: TextStyle(
                color: installment.isPaid ? AppColors.success : AppColors.teal,
                fontWeight: FontWeight.w800,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'قسط ${Persian.digits(index + 1)} • ${Persian.money(installment.amount)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'سررسید: ${Persian.monthDate(installment.dueDate)}',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            installment.isPaid ? 'پرداخت‌شده' : 'در انتظار',
            style: TextStyle(
              color: installment.isPaid ? AppColors.success : AppColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

final class _HistoryEntry extends StatelessWidget {
  const _HistoryEntry({required this.entry, required this.isLast});

  final StatusHistoryModel entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final status = entry.newStatus;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor(status),
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                ),
                if (!isLast)
                  Expanded(child: Container(width: 1.5, color: AppColors.line)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (entry.oldStatus != null) ...[
                        StatusBadge(entry.oldStatus, compact: true),
                        const Icon(
                          Icons.arrow_back,
                          size: 13,
                          color: AppColors.muted,
                        ),
                      ],
                      if (status != null) StatusBadge(status, compact: true),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Text(
                    Persian.dateTime(entry.createdAt),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: AppColors.muted),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.changedByName ?? 'سیستم',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (entry.note != null && entry.note!.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.paper,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        entry.note!,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(height: 1.8),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Map<String, dynamic> _map(Map<dynamic, dynamic> value) => <String, dynamic>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
