final class UserModel {
  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.creditScore,
    required this.isActive,
    this.createdAt,
  });

  final int id;
  final String name;
  final String email;
  final String role;
  final int creditScore;
  final bool isActive;
  final DateTime? createdAt;

  int get creditLimit => creditScore * 100000;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: _integer(json['id']),
      name: _string(json['name']),
      email: _string(json['email']),
      role: _string(json['role']),
      creditScore: _integer(json['credit_score']),
      isActive: _boolean(json['is_active'], fallback: true),
      createdAt: _date(json['created_at']),
    );
  }
}

final class GuarantorModel {
  const GuarantorModel({
    this.id,
    required this.name,
    required this.nationalCode,
    required this.isApproved,
  });

  final int? id;
  final String name;
  final String nationalCode;
  final bool isApproved;

  factory GuarantorModel.fromJson(Map<String, dynamic> json) {
    return GuarantorModel(
      id: _nullableInteger(json['id']),
      name: _string(json['name']),
      nationalCode: _string(json['national_code']),
      isApproved: _boolean(json['is_approved']),
    );
  }
}

final class InstallmentModel {
  const InstallmentModel({
    this.id,
    required this.amount,
    this.dueDate,
    required this.isPaid,
    this.paidAt,
  });

  final int? id;
  final int amount;
  final DateTime? dueDate;
  final bool isPaid;
  final DateTime? paidAt;

  factory InstallmentModel.fromJson(Map<String, dynamic> json) {
    return InstallmentModel(
      id: _nullableInteger(json['id']),
      amount: _integer(json['amount']),
      dueDate: _date(json['due_date']),
      isPaid: _boolean(json['is_paid']),
      paidAt: _date(json['paid_at']),
    );
  }
}

final class StatusHistoryModel {
  const StatusHistoryModel({
    this.id,
    this.oldStatus,
    this.newStatus,
    this.note,
    this.changedBy,
    this.changedByName,
    this.createdAt,
  });

  final int? id;
  final String? oldStatus;
  final String? newStatus;
  final String? note;
  final int? changedBy;
  final String? changedByName;
  final DateTime? createdAt;

  factory StatusHistoryModel.fromJson(Map<String, dynamic> json) {
    return StatusHistoryModel(
      id: _nullableInteger(json['id']),
      oldStatus: _nullableString(json['old_status']),
      newStatus: _nullableString(json['new_status']),
      note: _nullableString(json['note']),
      changedBy: _nullableInteger(json['changed_by']),
      changedByName: _nullableString(json['changed_by_name']),
      createdAt: _date(json['created_at']),
    );
  }
}

final class LoanDetailModel {
  const LoanDetailModel({
    required this.id,
    this.applicantId,
    required this.applicantName,
    required this.amount,
    required this.purpose,
    required this.monthsCount,
    required this.status,
    this.rejectionReason,
    this.createdAt,
    this.updatedAt,
    required this.guarantors,
    required this.installments,
    required this.history,
  });

  final int id;
  final int? applicantId;
  final String applicantName;
  final int amount;
  final String purpose;
  final int monthsCount;
  final String status;
  final String? rejectionReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final List<GuarantorModel> guarantors;
  final List<InstallmentModel> installments;
  final List<StatusHistoryModel> history;

  factory LoanDetailModel.fromJson(Map<String, dynamic> json) {
    return LoanDetailModel(
      id: _integer(json['id']),
      applicantId: _nullableInteger(json['applicant_id']),
      applicantName: _string(json['applicant_name']),
      amount: _integer(json['amount']),
      purpose: _string(json['purpose']),
      monthsCount: _integer(json['months_count']),
      status: _string(json['status']),
      rejectionReason: _nullableString(json['rejection_reason']),
      createdAt: _date(json['created_at']),
      updatedAt: _date(json['updated_at']),
      guarantors: _list(json['guarantors'])
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => GuarantorModel.fromJson(_map(item)))
          .toList(growable: false),
      installments: _list(json['installments'])
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => InstallmentModel.fromJson(_map(item)))
          .toList(growable: false),
      history: _list(json['history'])
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => StatusHistoryModel.fromJson(_map(item)))
          .toList(growable: false),
    );
  }
}

final class LoanPageModel {
  const LoanPageModel({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<LoanDetailModel> items;
  final int total;
  final int page;
  final int pageSize;

  int get pageCount => total <= 0 ? 1 : ((total + pageSize - 1) ~/ pageSize);

  factory LoanPageModel.fromJson(Map<String, dynamic> json) {
    return LoanPageModel(
      items: _list(json['items'])
          .whereType<Map<dynamic, dynamic>>()
          .map((item) => LoanDetailModel.fromJson(_map(item)))
          .toList(growable: false),
      total: _integer(json['total']),
      page: _integer(json['page'], fallback: 1),
      pageSize: _integer(json['page_size'], fallback: 20),
    );
  }
}

final class ReporterSummaryModel {
  const ReporterSummaryModel({
    required this.counts,
    required this.totalAmount,
    required this.totalLoans,
    required this.paidAmount,
  });

  final Map<String, int> counts;
  final int totalAmount;
  final int totalLoans;
  final int paidAmount;

  int countFor(String status) => counts[status] ?? 0;

  factory ReporterSummaryModel.fromJson(Map<String, dynamic> json) {
    final rawCounts = json['counts'];
    final counts = <String, int>{
      if (rawCounts is Map<dynamic, dynamic>)
        for (final entry in rawCounts.entries)
          if (entry.key is String) entry.key as String: _integer(entry.value),
    };
    return ReporterSummaryModel(
      counts: counts,
      totalAmount: _integer(json['total_amount']),
      totalLoans: _integer(json['total_loans']),
      paidAmount: _integer(json['paid_amount']),
    );
  }
}

final class LoanDraft {
  const LoanDraft({
    required this.amount,
    required this.purpose,
    required this.monthsCount,
    required this.guarantors,
  });

  final int amount;
  final String purpose;
  final int monthsCount;
  final List<GuarantorDraft> guarantors;

  Map<String, dynamic> toJson() => {
        'amount': amount,
        'purpose': purpose.trim(),
        'months_count': monthsCount,
        'guarantors': guarantors
            .map((guarantor) => guarantor.toJson())
            .toList(growable: false),
      };
}

final class GuarantorDraft {
  const GuarantorDraft({required this.name, required this.nationalCode});

  final String name;
  final String nationalCode;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'national_code': nationalCode.trim(),
      };
}

Map<String, dynamic> _map(Map<dynamic, dynamic> value) => <String, dynamic>{
      for (final entry in value.entries) entry.key.toString(): entry.value,
    };

List<dynamic> _list(Object? value) => value is List ? value : const [];

int _integer(Object? value, {int fallback = 0}) =>
    _nullableInteger(value) ?? fallback;

int? _nullableInteger(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

bool _boolean(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    return value.toLowerCase() == 'true' || value == '1';
  }
  return fallback;
}

String _string(Object? value) => value?.toString() ?? '';

String? _nullableString(Object? value) {
  final result = value?.toString().trim();
  return result == null || result.isEmpty ? null : result;
}

DateTime? _date(Object? value) {
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim())?.toLocal();
  }
  return null;
}
