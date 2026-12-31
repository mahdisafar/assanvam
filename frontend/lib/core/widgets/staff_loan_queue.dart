import 'package:flutter/material.dart';

import '../../features/loans/data/loan_models.dart';
import '../../features/review/presentation/review_actions.dart';
import '../network/api_client.dart';
import '../theme/app_theme.dart';
import '../utils/persian.dart';
import 'app_shell.dart';
import 'loan_list_tile.dart';
import 'state_views.dart';
import 'status_badge.dart';

final class StaffLoanQueue extends StatefulWidget {
  const StaffLoanQueue({
    super.key,
    required this.statuses,
    required this.initialStatus,
    this.statusLabels = const {},
    this.emptyMessage = 'پرونده‌ای با این وضعیت وجود ندارد.',
  });

  final List<String> statuses;
  final String? initialStatus;
  final Map<String, String> statusLabels;
  final String emptyMessage;

  @override
  State<StaffLoanQueue> createState() => _StaffLoanQueueState();
}

class _StaffLoanQueueState extends State<StaffLoanQueue> {
  final TextEditingController _searchController = TextEditingController();
  String? _status;
  String? _loanId;
  String? _searchError;
  int _page = 1;
  int _loadSequence = 0;
  static const _pageSize = 20;
  LoanPageModel? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final requestSequence = ++_loadSequence;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final json = await SessionScope.of(context).api.getMap(
        '/api/officer/loans',
        query: {
          'status': _status,
          'loan_id': _loanId,
          'page': _page,
          'page_size': _pageSize,
        },
      );
      final data = LoanPageModel.fromJson(json);
      if (!mounted || requestSequence != _loadSequence) return;
      if (data.items.isEmpty && data.total > 0 && _page > 1) {
        setState(() => _page = data.pageCount);
        await _load();
        return;
      }
      setState(() => _data = data);
    } on ApiException catch (error) {
      if (mounted && requestSequence == _loadSequence) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted && requestSequence == _loadSequence) {
        setState(() => _error = 'صف بررسی دریافت نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted && requestSequence == _loadSequence) {
        setState(() => _loading = false);
      }
    }
  }

  void _selectStatus(String? status) {
    if (_status == status) return;
    setState(() {
      _status = status;
      _page = 1;
    });
    _load();
  }

  void _search() {
    final normalized = Persian.normalizeDigits(_searchController.text).trim();
    final withoutPrefix = normalized.replaceFirst(
      RegExp(r'^AV\s*[-–]?\s*', caseSensitive: false),
      '',
    );
    final candidate = withoutPrefix.replaceAll(RegExp(r'[,٬\s]'), '');
    if (candidate.isNotEmpty && !RegExp(r'^[1-9]\d*$').hasMatch(candidate)) {
      setState(() => _searchError = 'کد پیگیری باید یک شناسهٔ عددی مثبت باشد.');
      return;
    }
    setState(() {
      _searchError = null;
      _loanId = candidate.isEmpty ? null : candidate;
      _page = 1;
    });
    _load();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _status = null;
      _loanId = null;
      _searchError = null;
      _page = 1;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final searchField = TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'کد پیگیری',
                hintText: 'مثلاً AV-۱۲۳',
                prefixIcon: const Icon(Icons.search),
                errorText: _searchError,
                suffixIcon: IconButton(
                  tooltip: 'جست‌وجو',
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            );
            final toolbarButtons = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'پاک کردن فیلترها',
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined),
                ),
                IconButton(
                  tooltip: 'تازه‌سازی صف',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            );
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [searchField, Align(child: toolbarButtons)],
              );
            }
            return Row(
              children: [
                Expanded(child: searchField),
                const SizedBox(width: AppSpacing.sm),
                toolbarButtons,
              ],
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),
        const SectionTitle('پالایش بر اساس وضعیت'),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('همه وضعیت‌ها'),
              selected: _status == null,
              onSelected: (_) => _selectStatus(null),
            ),
            for (final status in widget.statuses)
              ChoiceChip(
                label: Text(widget.statusLabels[status] ?? statusLabel(status)),
                selected: _status == status,
                onSelected: (_) => _selectStatus(status),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (_loading)
          const LoadingState('در حال دریافت صف بررسی…')
        else if (_error != null)
          ErrorState(message: _error!, onRetry: _load)
        else if (data == null || data.items.isEmpty)
          EmptyState(
            title: 'صف بررسی خالی است',
            message: widget.emptyMessage,
            icon: Icons.inbox_outlined,
          )
        else ...[
          SectionTitle(
            'فهرست پرونده‌ها',
            trailing: Text('${Persian.digits(data.total)} پرونده'),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final loan in data.items) ...[
            LoanListTile(
              loan: loan,
              showApplicant: true,
              onTap: () => Navigator.of(context).pushNamed('/loans/${loan.id}'),
              trailing: ReviewActions(loan: loan, onChanged: _load),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (data.pageCount > 1) ...[
            const Divider(height: 28),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  onPressed: _page <= 1
                      ? null
                      : () {
                          setState(() => _page--);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('صفحه قبل'),
                ),
                Text(
                  'صفحه ${Persian.digits(data.page)} از ${Persian.digits(data.pageCount)}',
                ),
                OutlinedButton.icon(
                  onPressed: _page >= data.pageCount
                      ? null
                      : () {
                          setState(() => _page++);
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('صفحه بعد'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}
