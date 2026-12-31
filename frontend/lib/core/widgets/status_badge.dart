import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/persian.dart';

const Map<String, String> loanStatusLabels = {
  'SUBMITTED': 'ثبت‌شده',
  'UNDER_REVIEW': 'در حال بررسی',
  'NEEDS_FIX': 'نیازمند اصلاح',
  'OFFICER_APPROVED': 'تأیید کارشناسی',
  'APPROVED': 'تأیید نهایی',
  'REJECTED': 'ردشده',
  'PAID': 'پرداخت‌شده',
  'AUTO_ESCALATED': 'ارجاع خودکار',
};

const List<String> loanStatuses = [
  'SUBMITTED',
  'UNDER_REVIEW',
  'NEEDS_FIX',
  'OFFICER_APPROVED',
  'APPROVED',
  'REJECTED',
  'PAID',
  'AUTO_ESCALATED',
];

String statusLabel(String? status) => loanStatusLabels[status] ?? 'نامشخص';

Color statusColor(String? status) => switch (status) {
      'SUBMITTED' => AppColors.ink,
      'UNDER_REVIEW' || 'AUTO_ESCALATED' => AppColors.teal,
      'NEEDS_FIX' => AppColors.brass,
      'OFFICER_APPROVED' || 'APPROVED' => AppColors.success,
      'REJECTED' => AppColors.danger,
      'PAID' => AppColors.success,
      _ => AppColors.muted,
    };

Color statusBackground(String? status) => switch (status) {
      'SUBMITTED' => const Color(0xFFE7ECF1),
      'UNDER_REVIEW' || 'AUTO_ESCALATED' => AppColors.paleTeal,
      'NEEDS_FIX' => AppColors.paleBrass,
      'OFFICER_APPROVED' || 'APPROVED' || 'PAID' => AppColors.paleSuccess,
      'REJECTED' => AppColors.paleDanger,
      _ => AppColors.paper,
    };

IconData statusIcon(String? status) => switch (status) {
      'SUBMITTED' => Icons.outbox_outlined,
      'UNDER_REVIEW' => Icons.manage_search_outlined,
      'NEEDS_FIX' => Icons.edit_note_outlined,
      'OFFICER_APPROVED' => Icons.fact_check_outlined,
      'APPROVED' => Icons.verified_outlined,
      'REJECTED' => Icons.cancel_outlined,
      'PAID' => Icons.payments_outlined,
      'AUTO_ESCALATED' => Icons.call_split_outlined,
      _ => Icons.help_outline,
    };

final class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key, this.compact = false});

  final String? status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: statusBackground(status),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(status), size: compact ? 13 : 15, color: color),
          SizedBox(width: compact ? 4 : 6),
          Flexible(
            child: Text(
              statusLabel(status),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: compact ? 10 : 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

final class ProcessStepRibbon extends StatelessWidget {
  const ProcessStepRibbon(this.status, {super.key});

  final String? status;
  static const steps = [
    'ثبت درخواست',
    'بررسی کارشناسی',
    'تأیید کارشناسی',
    'تصمیم نهایی',
    'پرداخت',
  ];

  @override
  Widget build(BuildContext context) {
    final current = switch (status) {
      'SUBMITTED' => 0,
      'UNDER_REVIEW' || 'NEEDS_FIX' || 'AUTO_ESCALATED' => 1,
      'OFFICER_APPROVED' => 2,
      'APPROVED' => 3,
      'PAID' => 4,
      'REJECTED' => 1,
      _ => -1,
    };
    final labels = List<String>.of(steps);
    if (status == 'NEEDS_FIX') labels[1] = 'نیازمند اصلاح';
    if (status == 'AUTO_ESCALATED') labels[1] = 'ارجاع خودکار';
    if (status == 'REJECTED') labels[1] = 'درخواست رد شد';

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 640;
        return Semantics(
          container: true,
          label: 'مراحل بررسی درخواست وام، وضعیت فعلی: ${statusLabel(status)}',
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.paper.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.line),
            ),
            child: compact
                ? Column(
                    children: [
                      for (var index = 0; index < steps.length; index++) ...[
                        _CompactStep(
                          number: index + 1,
                          label: labels[index],
                          isDone: current > index,
                          isCurrent: current == index,
                          rejected: status == 'REJECTED' && index == current,
                          status: status,
                        ),
                        if (index < steps.length - 1)
                          _CompactConnector(isDone: current > index),
                      ],
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var index = 0; index < steps.length; index++) ...[
                        Expanded(
                          child: _Step(
                            number: index + 1,
                            label: labels[index],
                            isDone: current > index,
                            isCurrent: current == index,
                            rejected: status == 'REJECTED' && index == current,
                            status: status,
                          ),
                        ),
                        if (index < steps.length - 1)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 15),
                              child: Container(
                                height: 2,
                                color: current > index
                                    ? AppColors.teal
                                    : AppColors.line,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }
}

final class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.label,
    required this.isDone,
    required this.isCurrent,
    required this.rejected,
    required this.status,
  });

  final int number;
  final String label;
  final bool isDone;
  final bool isCurrent;
  final bool rejected;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final color = _stepColor(
      status: status,
      isDone: isDone,
      isCurrent: isCurrent,
      rejected: rejected,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepDot(
          number: number,
          color: color,
          isDone: isDone,
          isCurrent: isCurrent,
          rejected: rejected,
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            height: 1.4,
            color: isCurrent ? AppColors.ink : AppColors.muted,
            fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

final class _CompactStep extends StatelessWidget {
  const _CompactStep({
    required this.number,
    required this.label,
    required this.isDone,
    required this.isCurrent,
    required this.rejected,
    required this.status,
  });

  final int number;
  final String label;
  final bool isDone;
  final bool isCurrent;
  final bool rejected;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final color = _stepColor(
      status: status,
      isDone: isDone,
      isCurrent: isCurrent,
      rejected: rejected,
    );
    return Row(
      children: [
        _StepDot(
          number: number,
          color: color,
          isDone: isDone,
          isCurrent: isCurrent,
          rejected: rejected,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: isCurrent ? AppColors.ink : AppColors.muted,
              fontSize: 13,
              fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        if (isCurrent)
          Text(
            rejected ? 'پایان بررسی' : 'مرحله فعلی',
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

final class _CompactConnector extends StatelessWidget {
  const _CompactConnector({required this.isDone});

  final bool isDone;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 30,
          child: Center(
            child: Container(
              width: 2,
              height: 18,
              color: isDone ? AppColors.teal : AppColors.line,
            ),
          ),
        ),
        const Expanded(child: SizedBox()),
      ],
    );
  }
}

final class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.color,
    required this.isDone,
    required this.isCurrent,
    required this.rejected,
  });

  final int number;
  final Color color;
  final bool isDone;
  final bool isCurrent;
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    final fillColor = isDone ? AppColors.teal : AppColors.white;
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fillColor,
        border: Border.all(color: color, width: isCurrent ? 2 : 1.2),
      ),
      child: isDone
          ? const Icon(Icons.check, size: 17, color: AppColors.white)
          : rejected
              ? const Icon(Icons.close, size: 17, color: AppColors.danger)
              : Text(
                  Persian.digits(number),
                  style: TextStyle(
                    color: isCurrent ? color : AppColors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
    );
  }
}

Color _stepColor({
  required String? status,
  required bool isDone,
  required bool isCurrent,
  required bool rejected,
}) {
  if (rejected) return AppColors.danger;
  if (isDone) return AppColors.teal;
  if (isCurrent) return statusColor(status);
  return AppColors.line;
}
