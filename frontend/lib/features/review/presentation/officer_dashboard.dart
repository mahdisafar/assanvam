import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/staff_loan_queue.dart';
import '../../../core/widgets/status_badge.dart';

final class OfficerDashboard extends StatelessWidget {
  const OfficerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'صف بررسی کارشناسی',
      eyebrow: 'دفتر اعتبار / کارشناس اعتبار',
      activeRoute: '/officer',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const PageHeading(
            title: 'بررسی درخواست‌های وام',
            subtitle:
                'پرونده‌ها را بررسی کنید، اصلاح بخواهید یا تصمیم کارشناسی خود را ثبت کنید.',
          ),
          const SizedBox(height: AppSpacing.lg),
          const InlineMessage(
            message:
                'درخواست‌های تا ۱۰ میلیون تومان پس از تأیید کارشناسی به تأیید نهایی می‌رسند؛ مبالغ بیشتر برای تصمیم مدیر ارسال می‌شوند.',
            isError: false,
          ),
          const SizedBox(height: AppSpacing.lg),
          const StaffLoanQueue(
            statuses: loanStatuses,
            initialStatus: null,
            emptyMessage:
                'در حال حاضر درخواستی در صف بررسی کارشناسی وجود ندارد.',
          ),
        ],
      ),
    );
  }
}
