import 'package:flutter/material.dart';

import '../../features/loans/data/loan_models.dart';
import '../theme/app_theme.dart';
import '../utils/persian.dart';
import 'status_badge.dart';

final class LoanListTile extends StatelessWidget {
  const LoanListTile({
    super.key,
    required this.loan,
    this.onTap,
    this.trailing,
    this.showApplicant = false,
  });

  final LoanDetailModel loan;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showApplicant;

  @override
  Widget build(BuildContext context) {
    final details = <Widget>[
      _Detail(Icons.calendar_today_outlined, Persian.date(loan.createdAt)),
      _Detail(
        Icons.schedule_outlined,
        '${Persian.digits(loan.monthsCount)} ماه',
      ),
      if (showApplicant) _Detail(Icons.person_outline, loan.applicantName),
    ];
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final header = Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppColors.paleTeal,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.request_quote_outlined,
                          color: AppColors.teal,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'پرونده ${Persian.loanId(loan.id)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Persian.money(loan.amount),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: AppColors.teal,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      StatusBadge(loan.status, compact: true),
                    ],
                  );
                  if (constraints.maxWidth >= 480) return header;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: AppColors.paleTeal,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: const Icon(
                              Icons.request_quote_outlined,
                              color: AppColors.teal,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'پرونده ${Persian.loanId(loan.id)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  Persian.money(loan.amount),
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: AppColors.teal,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      StatusBadge(loan.status, compact: true),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                loan.purpose,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(height: 1.8),
              ),
              if (loan.rejectionReason != null &&
                  (loan.status == 'NEEDS_FIX' ||
                      loan.status == 'REJECTED')) ...[
                const SizedBox(height: AppSpacing.sm),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: loan.status == 'REJECTED'
                        ? AppColors.paleDanger
                        : AppColors.paleBrass,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    loan.rejectionReason!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: loan.status == 'REJECTED'
                              ? AppColors.danger
                              : AppColors.ink,
                          height: 1.7,
                        ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(spacing: AppSpacing.md, runSpacing: 6, children: details),
              if (trailing != null) ...[
                const Divider(height: 22),
                Align(alignment: Alignment.centerRight, child: trailing!),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

final class _Detail extends StatelessWidget {
  const _Detail(this.icon, this.value);

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.muted),
          ),
        ),
      ],
    );
  }
}
