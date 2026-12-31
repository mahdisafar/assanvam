import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/persian.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/loan_models.dart';

final class LoanFormPage extends StatefulWidget {
  const LoanFormPage({super.key, this.loan, this.loanId});

  final LoanDetailModel? loan;
  final int? loanId;

  @override
  State<LoanFormPage> createState() => _LoanFormPageState();
}

class _LoanFormPageState extends State<LoanFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _purpose = TextEditingController();
  final _guarantors = <_GuarantorFields>[];
  int _months = 12;
  bool _busy = false;
  bool _loading = false;
  String? _error;
  String? _loadError;

  bool get _editing => widget.loan != null || widget.loanId != null;

  @override
  void initState() {
    super.initState();
    _amount.addListener(_amountChanged);
    if (widget.loan != null) {
      _prefill(widget.loan!);
    } else if (widget.loanId != null) {
      _loading = true;
      _loadLoan(widget.loanId!);
    } else {
      _guarantors.addAll([_GuarantorFields(), _GuarantorFields()]);
    }
  }

  void _amountChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLoan(int id) async {
    try {
      final json = await SessionScope.of(context).api.getMap('/api/loans/$id');
      if (!mounted) return;
      final loan = LoanDetailModel.fromJson(json);
      if (loan.status != 'NEEDS_FIX') {
        setState(() {
          _loadError =
              'این پرونده در وضعیت «نیازمند اصلاح» نیست و امکان ویرایش ندارد.';
        });
        return;
      }
      _prefill(loan);
      setState(() {});
    } on ApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'اطلاعات پرونده دریافت نشد.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _prefill(LoanDetailModel loan) {
    _amount.text = Persian.digits(loan.amount).replaceAll('٬', '');
    _purpose.text = loan.purpose;
    _months = loan.monthsCount.clamp(1, 60);
    for (final guarantor in loan.guarantors) {
      _guarantors.add(
        _GuarantorFields(
          name: guarantor.name,
          nationalCode: guarantor.nationalCode,
        ),
      );
    }
    if (_guarantors.isEmpty) {
      _guarantors.addAll([_GuarantorFields(), _GuarantorFields()]);
    }
  }

  @override
  void dispose() {
    _amount
      ..removeListener(_amountChanged)
      ..dispose();
    _purpose.dispose();
    for (final guarantor in _guarantors) {
      guarantor.dispose();
    }
    super.dispose();
  }

  void _addGuarantor() {
    setState(() => _guarantors.add(_GuarantorFields()));
  }

  void _removeGuarantor(int index) {
    if (_guarantors.length <= 2) return;
    setState(() {
      _guarantors.removeAt(index).dispose();
    });
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final amount = Persian.parseInteger(_amount.text);
    if (amount == null) return;
    final guarantors = _guarantors
        .map(
          (fields) => GuarantorDraft(
            name: fields.name.text.trim(),
            nationalCode: Persian.normalizeDigits(fields.nationalCode.text)
                .trim()
                .padLeft(10, '0'),
          ),
        )
        .toList(growable: false);
    final draft = LoanDraft(
      amount: amount,
      purpose: _purpose.text,
      monthsCount: _months,
      guarantors: guarantors,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final api = SessionScope.of(context).api;
      final Map<String, dynamic> response;
      if (_editing) {
        final id = widget.loan?.id ?? widget.loanId!;
        response = await api.patchMap('/api/loans/$id', body: draft.toJson());
      } else {
        response = await api.postMap('/api/loans', body: draft.toJson());
      }
      final saved = LoanDetailModel.fromJson(response);
      if (!mounted) return;
      showAppSnackBar(
        context,
        _editing
            ? 'اصلاحات ثبت و پرونده دوباره ارسال شد.'
            : 'درخواست وام با موفقیت ثبت شد.',
      );
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pushReplacementNamed('/loans/${saved.id}');
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'ثبت درخواست انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).user!;
    final amount = Persian.parseInteger(_amount.text) ?? 0;
    final estimatedInstallment = amount == 0 ? 0 : (amount / _months).ceil();
    return AppShell(
      title: _editing ? 'اصلاح و ارسال مجدد' : 'درخواست وام جدید',
      eyebrow: 'دفتر اعتبار / ثبت درخواست',
      activeRoute: '/loans/new',
      child: _loading
          ? const LoadingState('در حال دریافت اطلاعات پرونده…')
          : _loadError != null
              ? ErrorState(
                  message: _loadError!,
                  onRetry: widget.loanId == null
                      ? null
                      : () {
                          setState(() {
                            _loading = true;
                            _loadError = null;
                          });
                          _loadLoan(widget.loanId!);
                        },
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  child: AbsorbPointer(
                    absorbing: _busy,
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PageHeading(
                            title: _editing
                                ? 'اصلاح اطلاعات پرونده ${Persian.loanId(widget.loan?.id ?? widget.loanId)}'
                                : 'ثبت درخواست وام',
                            subtitle: _editing
                                ? 'اطلاعات و ضامنان را به‌روزرسانی کنید. با ارسال مجدد، پرونده به وضعیت ثبت‌شده برمی‌گردد.'
                                : 'مبلغ، مدت بازپرداخت و ضامنان درخواست را وارد کنید.',
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          const ProcessStepRibbon('SUBMITTED'),
                          const SizedBox(height: AppSpacing.md),
                          LedgerCard(
                            accent: AppColors.teal,
                            child: InfoRow(
                              label: 'سقف اعتبار شما',
                              value: Text(
                                Persian.money(user.creditLimit),
                                style: const TextStyle(
                                  color: AppColors.teal,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SectionTitle('مشخصات درخواست'),
                                const SizedBox(height: AppSpacing.md),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final amountField = TextFormField(
                                      controller: _amount,
                                      enabled: !_busy,
                                      keyboardType: TextInputType.number,
                                      textDirection: TextDirection.ltr,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9۰-۹٠-٩]'),
                                        ),
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'مبلغ وام (تومان)',
                                        prefixIcon:
                                            Icon(Icons.payments_outlined),
                                      ),
                                      validator: (value) {
                                        final parsed =
                                            Persian.parseInteger(value);
                                        if (parsed == null || parsed <= 0) {
                                          return 'مبلغ معتبر وارد کنید.';
                                        }
                                        if (parsed > user.creditLimit) {
                                          return 'مبلغ بیشتر از سقف اعتبار شماست.';
                                        }
                                        return null;
                                      },
                                    );
                                    final monthsField =
                                        DropdownButtonFormField<int>(
                                      initialValue: _months,
                                      isExpanded: true,
                                      decoration: const InputDecoration(
                                        labelText: 'مدت بازپرداخت',
                                        prefixIcon: Icon(
                                          Icons.schedule_outlined,
                                        ),
                                      ),
                                      items: [
                                        for (var month = 1;
                                            month <= 60;
                                            month++)
                                          DropdownMenuItem(
                                            value: month,
                                            child: Text(
                                              '${Persian.digits(month)} ماه',
                                            ),
                                          ),
                                      ],
                                      onChanged: _busy
                                          ? null
                                          : (value) => setState(
                                                () => _months = value ?? 12,
                                              ),
                                    );
                                    if (constraints.maxWidth >= 560) {
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: amountField),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(child: monthsField),
                                        ],
                                      );
                                    }
                                    return Column(
                                      children: [
                                        amountField,
                                        const SizedBox(height: AppSpacing.md),
                                        monthsField,
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: AppSpacing.md),
                                TextFormField(
                                  controller: _purpose,
                                  enabled: !_busy,
                                  minLines: 3,
                                  maxLines: 5,
                                  textInputAction: TextInputAction.newline,
                                  decoration: const InputDecoration(
                                    labelText: 'شرح منظور از وام',
                                    alignLabelWithHint: true,
                                    prefixIcon: Icon(Icons.notes_outlined),
                                  ),
                                  validator: (value) {
                                    if ((value?.trim() ?? '').isEmpty) {
                                      return 'شرح منظور از وام را وارد کنید.';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'مبلغ باید حداکثر برابر با ${Persian.money(user.creditLimit)} و مدت بین ۱ تا ۶۰ ماه باشد.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          LedgerCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SectionTitle(
                                  'ضامنان درخواست',
                                  trailing: Text(
                                    'حداقل ${Persian.digits(2)} نفر',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: AppColors.muted),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'نام و کد ملی هر ضامن را وارد کنید. کد ملی باید ۱۰ رقم باشد.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: AppColors.muted,
                                        height: 1.8,
                                      ),
                                ),
                                const SizedBox(height: AppSpacing.md),
                                for (var index = 0;
                                    index < _guarantors.length;
                                    index++) ...[
                                  _GuarantorCard(
                                    key: ValueKey('guarantor-$index'),
                                    fields: _guarantors[index],
                                    index: index,
                                    canRemove: _guarantors.length > 2,
                                    onRemove: () => _removeGuarantor(index),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                                OutlinedButton.icon(
                                  onPressed: _busy ? null : _addGuarantor,
                                  icon:
                                      const Icon(Icons.person_add_alt_outlined),
                                  label: const Text('افزودن ضامن'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.ink,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final summary = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'خلاصه درخواست',
                                      style: TextStyle(
                                        color: AppColors.brass,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      Persian.money(amount),
                                      style: const TextStyle(
                                        color: AppColors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 20,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${Persian.digits(_months)} ماه • ${Persian.digits(_guarantors.length)} ضامن',
                                      style: const TextStyle(
                                        color: Color(0xFFC6D2DB),
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'قسط تقریبی بدون احتساب هزینه: ${Persian.money(estimatedInstallment)}',
                                      style: const TextStyle(
                                        color: Color(0xFFC6D2DB),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                );
                                final button = FilledButton.icon(
                                  onPressed: _busy ? null : _submit,
                                  icon: _busy
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.white,
                                          ),
                                        )
                                      : const Icon(Icons.send_outlined),
                                  label: Text(
                                    _busy
                                        ? 'در حال ارسال…'
                                        : _editing
                                            ? 'ثبت اصلاحات و ارسال مجدد'
                                            : 'ثبت درخواست',
                                  ),
                                );
                                if (constraints.maxWidth >= 600) {
                                  return Row(
                                    children: [
                                      Expanded(child: summary),
                                      const SizedBox(width: AppSpacing.lg),
                                      button,
                                    ],
                                  );
                                }
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    summary,
                                    const SizedBox(height: AppSpacing.md),
                                    button,
                                  ],
                                );
                              },
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            InlineMessage(message: _error!),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.arrow_forward, size: 18),
                              label: const Text('انصراف'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }
}

final class _GuarantorFields {
  _GuarantorFields({String name = '', String nationalCode = ''})
      : name = TextEditingController(text: name),
        nationalCode = TextEditingController(text: nationalCode);

  final TextEditingController name;
  final TextEditingController nationalCode;

  void dispose() {
    name.dispose();
    nationalCode.dispose();
  }
}

final class _GuarantorCard extends StatelessWidget {
  const _GuarantorCard({
    super.key,
    required this.fields,
    required this.index,
    required this.canRemove,
    required this.onRemove,
  });

  final _GuarantorFields fields;
  final int index;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final nameField = TextFormField(
      controller: fields.name,
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(
        labelText: 'نام و نام خانوادگی ضامن',
        prefixIcon: Icon(Icons.person_outline),
      ),
      validator: (value) {
        if ((value?.trim() ?? '').length < 3) return 'نام ضامن را وارد کنید.';
        return null;
      },
    );
    final codeField = TextFormField(
      controller: fields.nationalCode,
      keyboardType: TextInputType.number,
      textDirection: TextDirection.ltr,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9۰-۹٠-٩]')),
        LengthLimitingTextInputFormatter(10),
      ],
      decoration: const InputDecoration(
        labelText: 'کد ملی',
        prefixIcon: Icon(Icons.badge_outlined),
      ),
      validator: (value) {
        final normalized = Persian.normalizeDigits(value).trim();
        if (!RegExp(r'^[0-9]{10}$').hasMatch(normalized)) {
          return 'کد ملی ۱۰ رقمی وارد کنید.';
        }
        return null;
      },
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.paper.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 25,
                height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.paleBrass,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  Persian.digits(index + 1),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'ضامن',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'حذف ضامن',
                  onPressed: onRemove,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                    size: 20,
                  ),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 520) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: nameField),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(flex: 2, child: codeField),
                  ],
                );
              }
              return Column(
                children: [nameField, const SizedBox(height: 10), codeField],
              );
            },
          ),
        ],
      ),
    );
  }
}
