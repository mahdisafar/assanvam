import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/staff_loan_queue.dart';
import '../../../core/widgets/status_badge.dart';

final class ManagerDashboard extends StatelessWidget {
  const ManagerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'تصمیم‌های نهایی',
      eyebrow: 'دفتر اعتبار / مدیر اعتبارات',
      activeRoute: '/manager',
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const PageHeading(
            title: 'تصمیم نهایی و پرداخت',
            subtitle:
                'پرونده‌های تأییدشده کارشناسی را بررسی کنید و پرداخت وام‌های تأییدشده را ثبت کنید.',
          ),
          const SizedBox(height: AppSpacing.lg),
          const InlineMessage(
            message:
                'برای تأیید یا رد نهایی، دلیل تصمیم الزامی است. ثبت پرداخت، برنامه اقساط پرونده را ایجاد می‌کند.',
            isError: false,
          ),
          const SizedBox(height: AppSpacing.lg),
          const StaffLoanQueue(
            statuses: loanStatuses,
            initialStatus: 'OFFICER_APPROVED',
            statusLabels: {
              'OFFICER_APPROVED': 'در انتظار تأیید نهایی',
              'APPROVED': 'آماده پرداخت',
            },
            emptyMessage: 'پرونده‌ای در این مرحله برای مدیر وجود ندارد.',
          ),
        ],
      ),
    );
  }
}
