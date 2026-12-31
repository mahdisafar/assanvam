import 'package:flutter/foundation.dart';

import '../network/api_client.dart';
import '../../features/loans/data/loan_models.dart';

final class AppController extends ChangeNotifier {
  AppController(this.api, {this.staffOnly = false}) {
    api.onUnauthorized = _handleUnauthorized;
  }

  final ApiClient api;
  final bool staffOnly;
  UserModel? user;
  bool initializing = true;
  String? initializationError;
  void Function()? onSessionExpired;

  bool get isAuthenticated => user != null;
  String get homeRoute => switch (user?.role) {
        'applicant' => '/applicant',
        'officer' => '/officer',
        'manager' => '/manager',
        'reporter' => '/reporter',
        _ => '/login',
      };

  Future<void> initialize() async {
    initializing = true;
    initializationError = null;
    notifyListeners();
    try {
      await api.loadToken();
      if (api.hasToken) {
        final current = UserModel.fromJson(await api.getMap('/api/auth/me'));
        if (!_allowsRole(current.role) || !current.isActive) {
          await api.clearToken();
          user = null;
          initializationError = !current.isActive
              ? 'حساب شما غیرفعال است. با مدیر سامانه تماس بگیرید.'
              : 'این نسخه برای کارکنان است. با حساب کارشناس، مدیر یا گزارش‌گر وارد شوید.';
        } else {
          user = current;
        }
      }
    } on ApiException catch (error) {
      initializationError = error.message;
      if (error.isUnauthorized) user = null;
    } catch (_) {
      initializationError = 'آماده‌سازی سامانه ممکن نشد. دوباره تلاش کنید.';
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  Future<UserModel> login(String email, String password) async {
    final response = await api.postMap(
      '/api/auth/login',
      body: {'email': email.trim(), 'password': password},
    );
    final token = response['access_token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('نشست کاربری از سرور دریافت نشد.');
    }
    final rawUser = response['user'];
    if (rawUser is! Map) {
      throw const ApiException('اطلاعات کاربر در پاسخ سرور موجود نیست.');
    }
    final loggedInUser = UserModel.fromJson(_map(rawUser));
    if (!loggedInUser.isActive) {
      throw const ApiException(
        'حساب شما غیرفعال است. با مدیر سامانه تماس بگیرید.',
      );
    }
    if (!_allowsRole(loggedInUser.role)) {
      throw ApiException(
        staffOnly
            ? 'نسخهٔ دسکتاپ برای کارکنان است. با حساب کارشناس، مدیر یا گزارش‌گر وارد شوید.'
            : 'نقش حساب کاربری معتبر نیست.',
      );
    }
    await api.saveToken(token);
    user = loggedInUser;
    notifyListeners();
    return user!;
  }

  Future<UserModel> register({
    required String name,
    required String email,
    required String password,
  }) async {
    if (staffOnly) {
      throw const ApiException(
        'ثبت‌نام از نسخهٔ دسکتاپ کارکنان در دسترس نیست.',
      );
    }
    final response = await api.postMap(
      '/api/auth/register',
      body: {'name': name.trim(), 'email': email.trim(), 'password': password},
    );
    return UserModel.fromJson(response);
  }

  Future<void> logout() async {
    try {
      await api.clearToken();
    } finally {
      user = null;
      initializationError = null;
      notifyListeners();
    }
  }

  void _handleUnauthorized() {
    user = null;
    initializationError = null;
    notifyListeners();
    onSessionExpired?.call();
  }

  bool _allowsRole(String role) => staffOnly
      ? const {'officer', 'manager', 'reporter'}.contains(role)
      : true;
}

Map<String, dynamic> _map(Map<dynamic, dynamic> value) => <String, dynamic>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };
