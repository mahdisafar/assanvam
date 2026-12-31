import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_config.dart';
import 'core/auth/app_controller.dart';
import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_shell.dart';
import 'core/widgets/not_found_page.dart';
import 'core/widgets/state_views.dart';
import 'features/admin/presentation/reporter_dashboard.dart';
import 'features/auth/presentation/login_page.dart';
import 'features/auth/presentation/register_page.dart';
import 'features/loans/data/loan_models.dart';
import 'features/loans/presentation/applicant_dashboard.dart';
import 'features/loans/presentation/loan_detail_page.dart';
import 'features/loans/presentation/loan_form_page.dart';
import 'features/review/presentation/manager_dashboard.dart';
import 'features/review/presentation/officer_dashboard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LoanOfficeApp());
}

final class LoanOfficeApp extends StatefulWidget {
  const LoanOfficeApp({super.key});

  @override
  State<LoanOfficeApp> createState() => _LoanOfficeAppState();
}

class _LoanOfficeAppState extends State<LoanOfficeApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    final api = ApiClient();
    _controller = AppController(api, staffOnly: staffOnly);
    _controller.onSessionExpired = _returnToLogin;
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.onSessionExpired = null;
    _controller.dispose();
    _controller.api.close();
    super.dispose();
  }

  void _returnToLogin() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState
          ?.pushNamedAndRemoveUntil('/login', (_) => false);
    });
  }

  Route<dynamic> _route(RouteSettings settings) {
    final builder = _pageFor(settings);
    return MaterialPageRoute<dynamic>(settings: settings, builder: builder);
  }

  WidgetBuilder _pageFor(RouteSettings settings) {
    final name = settings.name ?? '/';
    if (name == '/login') {
      return (_) => _controller.isAuthenticated
          ? _roleDashboard(_controller.user!.role)
          : const LoginPage();
    }
    if (name == '/register') {
      return (_) => _controller.isAuthenticated
          ? _roleDashboard(_controller.user!.role)
          : staffOnly
              ? const LoginPage()
              : const RegisterPage();
    }
    if (_controller.initializing) return (_) => _AuthGate(_controller);
    if (_controller.initializationError != null &&
        !_controller.isAuthenticated) {
      return (_) => _InitializationFailure(_controller);
    }
    if (!_controller.isAuthenticated) return (_) => const LoginPage();

    final role = _controller.user!.role;
    if (name == '/applicant') {
      return !staffOnly && role == 'applicant'
          ? (_) => const ApplicantDashboard()
          : (_) => const _AccessDeniedPage();
    }
    if (name == '/officer') {
      return role == 'officer'
          ? (_) => const OfficerDashboard()
          : (_) => const _AccessDeniedPage();
    }
    if (name == '/manager') {
      return role == 'manager'
          ? (_) => const ManagerDashboard()
          : (_) => const _AccessDeniedPage();
    }
    if (name == '/reporter') {
      return role == 'reporter'
          ? (_) => const ReporterDashboard()
          : (_) => const _AccessDeniedPage();
    }
    if (name == '/loans/new') {
      return !staffOnly && role == 'applicant'
          ? (_) => const LoanFormPage()
          : (_) => const _AccessDeniedPage();
    }
    final editMatch = RegExp(r'^/loans/(\d+)/edit$').firstMatch(name);
    if (editMatch != null) {
      final id = int.tryParse(editMatch.group(1)!);
      if (staffOnly || role != 'applicant' || id == null) {
        return (_) => const _AccessDeniedPage();
      }
      final arguments = settings.arguments;
      return (_) => LoanFormPage(
            loanId: id,
            loan: arguments is LoanDetailModel ? arguments : null,
          );
    }
    final detailMatch = RegExp(r'^/loans/(\d+)$').firstMatch(name);
    if (detailMatch != null) {
      final id = int.tryParse(detailMatch.group(1)!);
      if (id == null) return (_) => const NotFoundPage();
      return (_) => LoanDetailPage(loanId: id);
    }
    return (_) => const NotFoundPage();
  }

  Widget _roleDashboard(String role) => switch (role) {
        'applicant' =>
          staffOnly ? const LoginPage() : const ApplicantDashboard(),
        'officer' => const OfficerDashboard(),
        'manager' => const ManagerDashboard(),
        'reporter' => const ReporterDashboard(),
        _ => const LoginPage(),
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => MaterialApp(
        title: staffOnly ? staffProductName : 'دفتر اعتبار',
        navigatorKey: _navigatorKey,
        debugShowCheckedModeBanner: false,
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AppTheme.light(),
        scrollBehavior: const _AppScrollBehavior(),
        builder: (context, child) =>
            SessionScope(controller: _controller, child: child!),
        home: _AuthGate(_controller),
        onGenerateRoute: _route,
      ),
    );
  }
}

final class _AuthGate extends StatelessWidget {
  const _AuthGate(this.controller);

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    if (controller.initializing) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LedgerMark(),
              SizedBox(height: AppSpacing.lg),
              LoadingState('در حال آماده‌سازی میز کار…'),
            ],
          ),
        ),
      );
    }
    if (controller.initializationError != null && !controller.isAuthenticated) {
      return _InitializationFailure(controller);
    }
    if (!controller.isAuthenticated) return const LoginPage();
    return switch (controller.user!.role) {
      'applicant' => staffOnly ? const LoginPage() : const ApplicantDashboard(),
      'officer' => const OfficerDashboard(),
      'manager' => const ManagerDashboard(),
      'reporter' => const ReporterDashboard(),
      _ => const LoginPage(),
    };
  }
}

final class _InitializationFailure extends StatelessWidget {
  const _InitializationFailure(this.controller);

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorState(
                message: controller.initializationError ??
                    'آماده‌سازی سامانه ممکن نشد.',
                onRetry: controller.initialize,
              ),
              TextButton.icon(
                onPressed: controller.logout,
                icon: const Icon(Icons.login_outlined),
                label: const Text('ورود با حساب دیگر'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _AccessDeniedPage extends StatelessWidget {
  const _AccessDeniedPage();

  @override
  Widget build(BuildContext context) {
    final controller = SessionScope.of(context);
    return AppShell(
      title: 'دسترسی مجاز نیست',
      eyebrow: 'دفتر اعتبار / کنترل دسترسی',
      activeRoute: controller.homeRoute,
      child: Center(
        child: SingleChildScrollView(
          child: EmptyState(
            title: 'این بخش برای نقش شما مجاز نیست',
            message:
                'هر کاربر فقط به میز کار و امکانات مرتبط با نقش سازمانی خود دسترسی دارد.',
            icon: Icons.lock_outline,
            action: FilledButton.icon(
              onPressed: () => Navigator.of(context)
                  .pushNamedAndRemoveUntil(controller.homeRoute, (_) => false),
              icon: const Icon(Icons.dashboard_outlined),
              label: const Text('بازگشت به میز کار'),
            ),
          ),
        ),
      ),
    );
  }
}

final class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}
