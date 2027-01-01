import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/account_record_model.dart';
import '../../models/budget_model.dart';
import '../../routes/routes.dart';
import '../../services/account_record_api.dart';
import '../../services/bank_notification_service.dart';
import '../../services/budget_api.dart';
import '../../services/category_api.dart';
import '../../services/pending_transaction_store.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/cash/month_selector.dart';
import '../../widgets/cash/transaction_dialog.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_snackbar.dart';
import '../../widgets/template/app_top_bar.dart';
import '../../widgets/template/bottom_nav_layout.dart';

class CashDetailScreen extends StatefulWidget {
  const CashDetailScreen({super.key});

  @override
  State<CashDetailScreen> createState() => _CashDetailScreenState();
}

class _CashDetailScreenState extends State<CashDetailScreen>
    with WidgetsBindingObserver {
  static const _primary = AppColors.primary;
  static const _lineColor = AppColors.primary;
  static const _green = AppColors.incomeAccent;
  static const _red = AppColors.expenseAccent;
  static const _blue = AppColors.chartBlue;
  static const _purple = AppColors.chartPurple;

  /// 보고 있는 달의 1일.
  late DateTime _visibleMonth;

  /// 아래 값들을 불러온 달. 조회에 실패해 [_visibleMonth] 와 다르면 내용 대신 다시 시도를 보여 줍니다.
  DateTime? _loadedMonth;

  List<AccountRecordModel> _recentRecords = [];
  Map<String, int> _expenseTotals = {};
  int _monthIncome = 0;
  int _monthExpense = 0;
  bool _isLoading = true;
  List<CategoryModel>? _categories;
  BudgetModel? _budget;

  /// 문자·알림에서 읽었지만 아직 확인하지 않은 거래 수.
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = DateTime.now();
    _visibleMonth = DateTime(now.year, now.month);
    _loadData();
    _loadPendingCount();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadPendingCount();
  }

  Future<void> _loadPendingCount() async {
    await BankNotificationService.collect();
    final pending = await PendingTransactionStore.load();
    if (mounted) setState(() => _pendingCount = pending.length);
  }

  /// 제목에 쓰는 달 이름. 이번 달이면 '이번 달', 아니면 `11월` 처럼 적습니다.
  String get _monthLabel => DateUtils.isSameMonth(_visibleMonth, DateTime.now())
      ? '이번 달'
      : formatMonth(_visibleMonth);

  void _showMonth(DateTime month) {
    setState(() => _visibleMonth = DateTime(month.year, month.month));
    _loadData();
  }

  Future<void> _loadData() async {
    final month = _visibleMonth;
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        AccountRecordApi.fetchMonthly(year: month.year, month: month.month),
        CategoryApi.fetchAll(),
        BudgetApi.fetch(year: month.year, month: month.month),
      ]);

      final monthRecords = results[0] as List<AccountRecordModel>;
      final categories = results[1] as List<CategoryModel>;
      final budget = results[2] as BudgetModel?;

      final monthIncome = monthRecords
          .where((r) => r.categoryType == 'INCOME')
          .fold(0, (sum, r) => sum + r.amount);
      final monthExpense = monthRecords
          .where((r) => r.categoryType == 'EXPENSE')
          .fold(0, (sum, r) => sum + r.amount);

      final expenseTotals = <String, int>{};
      for (final r in monthRecords.where((r) => r.categoryType == 'EXPENSE')) {
        expenseTotals[r.categoryName] = (expenseTotals[r.categoryName] ?? 0) + r.amount;
      }

      // 기다리는 사이 다른 달로 옮겼다면 늦게 도착한 이전 달 결과는 버립니다.
      if (!mounted || month != _visibleMonth) return;
      setState(() {
        _loadedMonth = month;
        _recentRecords = monthRecords.reversed.take(4).toList();
        _expenseTotals = expenseTotals;
        _monthIncome = monthIncome;
        _monthExpense = monthExpense;
        _categories = categories;
        _budget = budget;
      });
    } catch (e, stackTrace) {
      if (mounted && month == _visibleMonth) {
        showErrorSnackBar(
          context,
          e,
          fallback: '가계부 내역을 불러오지 못했습니다.',
          stackTrace: stackTrace,
        );
      }
    } finally {
      if (mounted && month == _visibleMonth) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 하단 바가 본문 위에 떠 있도록 본문을 바 뒤까지 늘립니다.
      extendBody: true,
      backgroundColor: Colors.white,
      appBar: const AppTopBar(title: '소비 상세 페이지', showBack: false),
      body: SafeArea(
        child: Column(
          children: [
            // 불러오는 동안에도 달을 계속 넘길 수 있도록 목록 밖에 둡니다.
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: MonthSelector(
                month: _visibleMonth,
                onPrevious: () =>
                    _showMonth(DateTime(_visibleMonth.year, _visibleMonth.month - 1)),
                onNext: () =>
                    _showMonth(DateTime(_visibleMonth.year, _visibleMonth.month + 1)),
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: _primary, strokeWidth: 2))
                  : _loadedMonth != _visibleMonth
                  ? Center(
                      child: TextButton(
                        onPressed: _loadData,
                        child: const Text('다시 시도'),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _TopActionButton(
                                label: '+ 수입·지출 추가',
                                backgroundColor: _primary,
                                textColor: Colors.white,
                                onTap: _showAddTransactionDialog,
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: _TopActionButton(
                                label: '전체 보기',
                                backgroundColor: Colors.white,
                                textColor: _lineColor,
                                onTap: () => _openAllRecords(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _TopActionButton(
                          label: _pendingCount == 0
                              ? '문자·알림 등록'
                              : '문자·알림 등록 · 확인할 거래 $_pendingCount건',
                          backgroundColor: AppColors.primaryTint,
                          textColor: _lineColor,
                          onTap: _openTransactionInbox,
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: _MonthlySummaryCard(
                                title: '$_monthLabel 총 수입',
                                amount: _monthIncome,
                                accentColor: _green,
                                chartIcon: Icons.show_chart,
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              child: _MonthlySummaryCard(
                                title: '$_monthLabel 총 지출',
                                amount: _monthExpense,
                                accentColor: _red,
                                chartIcon: Icons.trending_down,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        _OutlinedSection(
                          child: _BudgetGoalSection(
                            monthLabel: _monthLabel,
                            budget: _budget,
                            monthExpense: _monthExpense,
                            onEdit: _showEditBudgetDialog,
                          ),
                        ),
                        const SizedBox(height: 18),
                        _OutlinedSection(
                          child: _CategoryExpenseChart(
                            monthLabel: _monthLabel,
                            totals: _expenseTotals,
                            colors: const [_blue, _green, _red, _purple],
                          ),
                        ),
                        const SizedBox(height: 18),
                        _OutlinedSection(
                          height: 310,
                          child: _RecentRecords(
                            records: _recentRecords,
                            onViewAll: () => _openAllRecords(context),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const AppBottomNavBar(currentItem: AppNavItem.cash),
    );
  }

  void _openAllRecords(BuildContext context) {
    Navigator.of(context)
        .pushNamed(Routes.cashRecords, arguments: _visibleMonth)
        .then((_) {
      if (mounted) _loadData();
    });
  }

  Future<void> _openTransactionInbox() async {
    await Navigator.of(context).pushNamed(Routes.transactionInbox);
    if (!mounted) return;
    await Future.wait([_loadData(), _loadPendingCount()]);
  }

  Future<void> _showEditBudgetDialog() async {
    final month = _visibleMonth;
    final result = await showDialog<int>(
      context: context,
      builder: (_) => _BudgetGoalDialog(
        monthLabel: _monthLabel,
        initialAmount: _budget?.limitAmount,
      ),
    );
    if (result == null) return;
    try {
      final saved = await BudgetApi.upsert(year: month.year, month: month.month, limitAmount: result);
      // 저장하는 사이 다른 달로 옮겼다면 그 달의 목표를 덮지 않습니다.
      if (!mounted || month != _visibleMonth) return;
      setState(() => _budget = saved);
    } catch (e, stackTrace) {
      if (mounted) {
        showErrorSnackBar(
          context,
          e,
          fallback: '지출 목표 저장에 실패했습니다.',
          stackTrace: stackTrace,
        );
      }
    }
  }

  Future<void> _showAddTransactionDialog() async {
    final categories = _categories;
    if (categories == null) {
      showAppSnackBar(context, '카테고리를 불러온 뒤 다시 시도해 주세요.');
      return;
    }
    final input = await showTransactionDialog(
      context,
      categories: categories,
      onManageCategories: _openCategoryManagement,
    );
    if (input == null) return;
    try {
      await AccountRecordApi.create(
        amount: input.amount,
        categoryId: input.category.id,
        sourceCategoryId: input.sourceCategory?.id,
        scheduleId: input.scheduleId,
        transactionTime: input.transactionTime,
        memo: input.memo,
      );
      if (!mounted) return;
      // 다른 달의 내역을 추가했으면 그 달로 옮겨, 방금 추가한 내역이 보이게 합니다.
      _showMonth(input.transactionTime);
      showAppSnackBar(context, input.isExpense ? '지출을 추가했습니다.' : '수입을 추가했습니다.');
    } catch (e, stackTrace) {
      if (mounted) {
        showErrorSnackBar(
          context,
          e,
          fallback: '가계부 기록에 실패했습니다.',
          stackTrace: stackTrace,
        );
      }
    }
  }

  Future<void> _openCategoryManagement() async {
    if (!mounted) return;
    await Navigator.of(context).pushNamed(Routes.myExpenseCategory);
    if (mounted) await _loadData();
  }
}

class _TopActionButton extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback onTap;

  const _TopActionButton({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.card),
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border.all(color: _CashDetailScreenState._lineColor, width: 1),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Text(label, style: AppTextStyles.body.copyWith(color: textColor, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _MonthlySummaryCard extends StatelessWidget {
  final String title;
  final int amount;
  final Color accentColor;
  final IconData chartIcon;

  const _MonthlySummaryCard({
    required this.title,
    required this.amount,
    required this.accentColor,
    required this.chartIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 94,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _CashDetailScreenState._lineColor, width: 1),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(chartIcon, size: 18, color: accentColor),
          const Spacer(),
          Text(title, style: AppTextStyles.small.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(_formatWon(amount), style: AppTextStyles.subtitle.copyWith(color: _CashDetailScreenState._lineColor)),
        ],
      ),
    );
  }
}

class _OutlinedSection extends StatelessWidget {
  final Widget child;
  final double? height;

  const _OutlinedSection({required this.child, this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _CashDetailScreenState._lineColor, width: 1),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: child,
    );
  }
}

class _CategoryExpenseChart extends StatelessWidget {
  final String monthLabel;
  final Map<String, int> totals;
  final List<Color> colors;

  const _CategoryExpenseChart({
    required this.monthLabel,
    required this.totals,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final entries = totals.entries.toList(growable: false);
    final total = entries.fold<int>(0, (sum, entry) => sum + entry.value);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.credit_card, size: 16, color: _CashDetailScreenState._lineColor),
            const SizedBox(width: 6),
            Text('카테고리별 지출', style: AppTextStyles.caption.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 20),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('$monthLabel 지출 내역이 없어요.', style: AppTextStyles.caption)),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _CategoryPieChart(entries: entries, colors: colors, total: total),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: entries.asMap().entries.map((indexed) {
                    final color = colors[indexed.key % colors.length];
                    final name = indexed.value.key;
                    final amount = indexed.value.value;
                    final percent = total == 0 ? 0 : (amount / total * 100).round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _CategoryLegendRow(
                        color: color,
                        name: name,
                        amount: amount,
                        percent: percent,
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// 카테고리별 지출 비중을 보여주는 원형(도넛) 차트.
class _CategoryPieChart extends StatelessWidget {
  final List<MapEntry<String, int>> entries;
  final List<Color> colors;
  final int total;

  const _CategoryPieChart({required this.entries, required this.colors, required this.total});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 72,
      height: 72,
      child: CustomPaint(
        painter: _PieChartPainter(
          values: entries.map((e) => e.value.toDouble()).toList(),
          colors: colors,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('합계', style: AppTextStyles.tiny.copyWith(color: AppColors.textTertiary)),
                  Text(
                    _formatWon(total),
                    style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700, color: _CashDetailScreenState._lineColor),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PieChartPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;

  const _PieChartPainter({required this.values, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;

    final rect = Offset.zero & size;
    var startAngle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweepAngle = values[i] / total * 2 * math.pi;
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.fill;
      canvas.drawArc(rect, startAngle, sweepAngle, true, paint);
      startAngle += sweepAngle;
    }

    // 도넛 모양으로 보이도록 가운데를 흰색 원으로 뚫습니다.
    final holePaint = Paint()..color = Colors.white;
    canvas.drawCircle(size.center(Offset.zero), size.shortestSide / 2 * 0.56, holePaint);
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

class _CategoryLegendRow extends StatelessWidget {
  final Color color;
  final String name;
  final int amount;
  final int percent;

  const _CategoryLegendRow({
    required this.color,
    required this.name,
    required this.amount,
    required this.percent,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.circle, color: color, size: 8),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.small.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 6),
        Text('$percent%', style: AppTextStyles.tiny.copyWith(color: AppColors.textTertiary)),
        const SizedBox(width: 6),
        Text(_formatWon(amount), style: AppTextStyles.tiny.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _RecentRecords extends StatelessWidget {
  final List<AccountRecordModel> records;
  final VoidCallback onViewAll;

  const _RecentRecords({required this.records, required this.onViewAll});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('최근 거래', style: AppTextStyles.caption.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700)),
            InkWell(onTap: onViewAll, child: const Text('전체 보기', style: AppTextStyles.label)),
          ],
        ),
        const SizedBox(height: 12),
        if (records.isEmpty)
          Expanded(child: Center(child: Text('최근 거래가 없어요.', style: AppTextStyles.caption)))
        else
          ...records.map((record) => _RecentRecordTile(record: record)),
      ],
    );
  }
}

class _RecentRecordTile extends StatelessWidget {
  final AccountRecordModel record;

  const _RecentRecordTile({required this.record});

  @override
  Widget build(BuildContext context) {
    final isIncome = record.categoryType == 'INCOME';
    final amountText = isIncome ? '+${_formatNumber(record.amount)}' : '-${_formatNumber(record.amount)}';
    // 높이가 정해진 영역이라 줄을 늘리지 않고 일정 이름과 메모를 한 줄에 적습니다.
    final detail = [
      if (record.scheduleTitle != null) record.scheduleTitle!,
      if (record.memo != null && record.memo!.isNotEmpty) record.memo!,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(record.categoryName, style: AppTextStyles.caption.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  detail.isEmpty ? (isIncome ? '수입' : '지출') : detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.tiny.copyWith(color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          Text(
            amountText,
            style: AppTextStyles.small.copyWith(
              color: isIncome ? AppColors.income : AppColors.expense,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetGoalSection extends StatelessWidget {
  final String monthLabel;
  final BudgetModel? budget;
  final int monthExpense;
  final VoidCallback onEdit;

  const _BudgetGoalSection({
    required this.monthLabel,
    required this.budget,
    required this.monthExpense,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final limit = budget?.limitAmount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.flag_outlined, size: 16, color: _CashDetailScreenState._lineColor),
                const SizedBox(width: 6),
                Text('$monthLabel 지출 목표', style: AppTextStyles.caption.copyWith(color: _CashDetailScreenState._lineColor, fontWeight: FontWeight.w700)),
              ],
            ),
            InkWell(
              onTap: onEdit,
              child: Text(limit == null ? '목표 설정' : '수정', style: AppTextStyles.label),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (limit == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('$monthLabel 지출 목표를 설정해 보세요.', style: AppTextStyles.caption),
          )
        else ...[
          Builder(builder: (context) {
            final remaining = limit - monthExpense;
            final isOverBudget = remaining < 0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BudgetProgressBar(spent: monthExpense, limit: limit),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_formatWon(monthExpense)} / ${_formatWon(limit)}',
                      style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w700, color: _CashDetailScreenState._lineColor),
                    ),
                    Text(
                      isOverBudget ? '${_formatWon(-remaining)} 초과' : '${_formatWon(remaining)} 남음',
                      style: AppTextStyles.small.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isOverBudget ? _CashDetailScreenState._red : _CashDetailScreenState._green,
                      ),
                    ),
                  ],
                ),
              ],
            );
          }),
        ],
      ],
    );
  }
}

/// 목표 대비 지출 막대.
///
/// 목표 이내일 때는 지출한 만큼만 브랜드 색으로 채우고 나머지는 빈 트랙으로 둡니다.
/// 목표를 넘으면 "얼마나 넘었는지"가 그대로 드러나야 하므로, 막대 전체 폭을
/// 지출액 기준으로 다시 잡고 목표까지는 회색, 넘은 만큼은 빨간색으로 이어 붙입니다.
class _BudgetProgressBar extends StatelessWidget {
  final int spent;
  final int limit;

  const _BudgetProgressBar({required this.spent, required this.limit});

  @override
  Widget build(BuildContext context) {
    final isOverBudget = spent > limit;

    final segments = <Widget>[];
    if (isOverBudget) {
      segments.add(Expanded(flex: limit, child: Container(color: Colors.grey.shade400)));
      segments.add(Expanded(flex: spent - limit, child: Container(color: _CashDetailScreenState._red)));
    } else {
      if (spent > 0) {
        segments.add(Expanded(flex: spent, child: Container(color: _CashDetailScreenState._primary)));
      }
      final remaining = limit - spent;
      if (remaining > 0) {
        segments.add(Expanded(flex: remaining, child: const SizedBox.shrink()));
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Container(
        height: 8,
        color: AppColors.inputFill,
        child: Row(children: segments),
      ),
    );
  }
}

class _BudgetGoalDialog extends StatefulWidget {
  final String monthLabel;
  final int? initialAmount;

  const _BudgetGoalDialog({required this.monthLabel, this.initialAmount});

  @override
  State<_BudgetGoalDialog> createState() => _BudgetGoalDialogState();
}

class _BudgetGoalDialogState extends State<_BudgetGoalDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialAmount?.toString() ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '${widget.monthLabel} 지출 목표',
      confirmLabel: '저장',
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(suffixText: '원', hintText: '목표 금액을 입력하세요'),
      ),
      onConfirm: () {
        final amount = int.tryParse(_controller.text.trim());
        if (amount == null || amount <= 0) {
          showAppSnackBar(context, '올바른 금액을 입력해 주세요.');
          return;
        }
        Navigator.pop(context, amount);
      },
    );
  }
}

String _formatWon(int amount) => '₩${_formatNumber(amount)}';

String _formatNumber(int value) {
  final text = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i != 0 && (text.length - i) % 3 == 0) buffer.write(',');
    buffer.write(text[i]);
  }
  return buffer.toString();
}
