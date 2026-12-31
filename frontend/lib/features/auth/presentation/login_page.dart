import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_shell.dart';
import '../../../core/widgets/auth_layout.dart';
import '../../../core/widgets/state_views.dart';

final class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final controller = SessionScope.of(context);
      await controller.login(_email.text, _password.text);
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(controller.homeRoute, (_) => false);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'ورود انجام نشد. دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staffOnly = SessionScope.of(context).staffOnly;
    return AuthLayout(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.paleTeal,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                staffOnly ? 'ورود کارکنان · نسخه دسکتاپ' : 'ورود کاربران',
                style: const TextStyle(
                  color: AppColors.teal,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'به میز کار خود وارد شوید',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800, height: 1.5),
            ),
            const SizedBox(height: 6),
            Text(
              staffOnly
                  ? 'برای بررسی پرونده‌ها با حساب کارشناس، مدیر یا گزارش‌گر وارد شوید.'
                  : 'برای پیگیری پرونده‌ها، اطلاعات حساب خود را وارد کنید.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.muted, height: 1.8),
            ),
            const SizedBox(height: AppSpacing.xl),
            TextFormField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'ایمیل',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (email.isEmpty) return 'ایمیل را وارد کنید.';
                if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                  return 'قالب ایمیل صحیح نیست.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: _obscure,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              textDirection: TextDirection.ltr,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'گذرواژه',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _obscure ? 'نمایش گذرواژه' : 'پنهان کردن گذرواژه',
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'گذرواژه را وارد کنید.';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineMessage(message: _error!),
            ],
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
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
                    : const Icon(Icons.login_outlined),
                label: Text(_busy ? 'در حال ورود…' : 'ورود به سامانه'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const Align(
              alignment: Alignment.center,
              child: Text(
                'دسترسی شما بر اساس نقش سازمانی تعیین می‌شود.',
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ),
            if (!staffOnly) const Divider(height: 36),
            if (!staffOnly)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('حساب کاربری ندارید؟'),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pushNamed('/register'),
                    child: const Text('ثبت‌نام متقاضی'),
                  ),
                ],
              ),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}
