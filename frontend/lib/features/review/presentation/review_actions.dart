import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/persian.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../loans/data/loan_models.dart';

final class ReviewActions extends StatefulWidget {
  const ReviewActions({super.key, required this.loan, required this.onChanged});

  final LoanDetailModel loan;
  final Future<void> Function() onChanged;

  @override
  State<ReviewActions> createState() => _ReviewActionsState();
}

class _ReviewActionsState extends State<ReviewActions> {
  bool _busy = false;
  String? _error;

  Future<void> _changeStatus(
    String status, {
    String? note,
    required String successMessage,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.of(context).api.patchMap(
        '/api/loans/${widget.loan.id}/status',
        body: {'new_status': status, if (note != null) 'note': note},
      );
      if (!mounted) return;
      showAppSnackBar(context, successMessage);
      await widget.onChanged();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تغییر وضعیت انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askForReason({
    required String title,
    required String label,
    required String buttonLabel,
  }) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            minLines: 3,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: label,
              alignLabelWithHint: true,
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'وارد کردن دلیل الزامی است.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: Text(buttonLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _startReview() => _changeStatus(
        'UNDER_REVIEW',
        successMessage: 'بررسی کارشناسی این پرونده آغاز شد.',
      );

  Future<void> _requestFix() async {
    final note = await _askForReason(
      title: 'درخواست اصلاح پرونده',
      label: 'مواردی که متقاضی باید اصلاح کند',
      buttonLabel: 'ارسال درخواست اصلاح',
    );
    if (note == null || !mounted) return;
    await _changeStatus(
      'NEEDS_FIX',
      note: note,
      successMessage: 'درخواست اصلاح برای متقاضی ثبت شد.',
    );
  }

  Future<void> _reject() async {
    final note = await _askForReason(
      title: 'رد درخواست وام',
      label: 'دلیل رد پرونده',
      buttonLabel: 'ثبت رد پرونده',
    );
    if (note == null || !mounted) return;
    await _changeStatus(
      'REJECTED',
      note: note,
      successMessage: 'پرونده رد شد و دلیل آن ثبت گردید.',
    );
  }

  Future<void> _officerApprove() => _changeStatus(
        'OFFICER_APPROVED',
        successMessage: widget.loan.amount <= 10000000
            ? 'تأیید کارشناسی ثبت و پرونده به تأیید نهایی رسید.'
            : 'تأیید کارشناسی ثبت و پرونده برای تصمیم مدیر ارسال شد.',
      );

  Future<void> _managerApprove() async {
    final note = await _askForReason(
      title: 'تأیید نهایی وام',
      label: 'دلیل و یادداشت تأیید نهایی',
      buttonLabel: 'ثبت تأیید نهایی',
    );
    if (note == null || !mounted) return;
    await _changeStatus(
      'APPROVED',
      note: note,
      successMessage: 'تأیید نهایی ثبت شد. پرونده آماده پرداخت است.',
    );
  }

  Future<void> _pay() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأیید ثبت پرداخت'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'پرداخت مبلغ ${Persian.money(widget.loan.amount)} برای پرونده ${Persian.loanId(widget.loan.id)} ثبت شود؟',
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'با ثبت پرداخت، برنامه اقساط متناسب با مدت درخواست ایجاد می‌شود و این کار قابل بازگشت نیست.',
              style: TextStyle(color: AppColors.muted, height: 1.8),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('تأیید و ثبت پرداخت'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SessionScope.of(context)
          .api
          .postMap('/api/loans/${widget.loan.id}/pay');
      if (!mounted) return;
      showAppSnackBar(context, 'پرداخت ثبت و برنامه اقساط ایجاد شد.');
      await widget.onChanged();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'ثبت پرداخت انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = SessionScope.of(context).user!.role;
    final status = widget.loan.status;
    final buttons = <Widget>[
      if (role == 'officer' &&
          (status == 'SUBMITTED' || status == 'AUTO_ESCALATED'))
        FilledButton.icon(
          onPressed: _busy ? null : _startReview,
          icon: const Icon(Icons.play_arrow_outlined),
          label: const Text('شروع بررسی'),
        ),
      if (role == 'officer' && status == 'UNDER_REVIEW') ...[
        OutlinedButton.icon(
          onPressed: _busy ? null : _requestFix,
          icon: const Icon(Icons.edit_note_outlined),
          label: const Text('درخواست اصلاح'),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _reject,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
          ),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('رد پرونده'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _officerApprove,
          icon: const Icon(Icons.verified_outlined),
          label: Text(
            widget.loan.amount <= 10000000
                ? 'تأیید نهایی'
                : 'تأیید و ارسال به مدیر',
          ),
        ),
      ],
      if (role == 'manager' && status == 'OFFICER_APPROVED') ...[
        OutlinedButton.icon(
          onPressed: _busy ? null : _reject,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
          ),
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('رد پرونده'),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _managerApprove,
          icon: const Icon(Icons.verified_user_outlined),
          label: const Text('تأیید نهایی'),
        ),
      ],
      if (role == 'manager' && status == 'APPROVED')
        FilledButton.icon(
          onPressed: _busy ? null : _pay,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('ثبت پرداخت و ایجاد اقساط'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final button in buttons)
              if (_busy)
                Opacity(opacity: 0.6, child: IgnorePointer(child: button))
              else
                button,
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: AppSpacing.sm),
          const LinearProgressIndicator(minHeight: 2),
        ],
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          InlineMessage(message: _error!),
        ],
      ],
    );
  }
}
