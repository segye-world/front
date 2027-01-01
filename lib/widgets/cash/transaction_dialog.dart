import 'package:flutter/material.dart';

import '../../models/account_record_model.dart';
import '../../models/schedule_model.dart';
import '../../services/schedule_api.dart';
import '../../services/transaction_parser.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';
import '../common/app_primary_button.dart';
import '../common/app_snackbar.dart';

/// 팝업에서 입력을 마친 수입·지출 내용.
class TransactionInput {
  final int amount;
  final CategoryModel category;
  // 지출 수단(=수입원). 지출에만 있습니다.
  final CategoryModel? sourceCategory;
  // 연결할 일정. 고르지 않았으면 null 입니다.
  final int? scheduleId;
  final DateTime transactionTime;
  final String? memo;

  const TransactionInput({
    required this.amount,
    required this.category,
    required this.sourceCategory,
    required this.scheduleId,
    required this.transactionTime,
    required this.memo,
  });

  bool get isExpense => category.type == 'EXPENSE';
}

/// 수입·지출 입력 팝업을 띄우고, 저장을 누르면 입력한 내용을 돌려줍니다. 닫으면 null 입니다.
/// 서버 저장은 부른 쪽에서 합니다.
///
/// [record] 를 넘기면 그 내역을 채워 수정 팝업으로 띄웁니다.
/// [initialDate] 는 새로 추가할 때 처음 골라 둘 날짜이고, 없으면 오늘입니다.
/// [detected] 를 넘기면 문자·알림에서 읽은 금액·시각·수입/지출을 채워 추가 팝업으로 띄웁니다.
Future<TransactionInput?> showTransactionDialog(
  BuildContext context, {
  required List<CategoryModel> categories,
  required VoidCallback onManageCategories,
  AccountRecordModel? record,
  DateTime? initialDate,
  ParsedTransaction? detected,
}) async {
  final expenseCategories =
      categories.where((category) => category.type == 'EXPENSE').toList();
  final incomeCategories =
      categories.where((category) => category.type == 'INCOME').toList();
  if (record == null && incomeCategories.isEmpty) {
    showAppSnackBar(
      context,
      '수입·지출을 기록하려면 수입원을 먼저 추가해 주세요.',
      action: SnackBarAction(
        label: '카테고리 관리',
        onPressed: onManageCategories,
      ),
    );
    return null;
  }
  return showDialog<TransactionInput>(
    context: context,
    builder: (_) => TransactionDialog(
      expenseCategories: expenseCategories,
      incomeCategories: incomeCategories,
      onManageCategories: onManageCategories,
      record: record,
      initialDate: initialDate,
      detected: detected,
    ),
  );
}

/// 수입·지출을 입력하는 팝업.
class TransactionDialog extends StatefulWidget {
  final List<CategoryModel> expenseCategories;
  // 수입원(=지출 수단) 목록. 수입 추가에서는 카테고리로, 지출 추가에서는 지출 수단으로 쓰인다.
  final List<CategoryModel> incomeCategories;
  final VoidCallback onManageCategories;
  // 수정할 내역. 새로 추가할 때는 null 입니다.
  final AccountRecordModel? record;
  final DateTime? initialDate;
  // 문자·알림에서 읽은 거래. 직접 추가하거나 수정할 때는 null 입니다.
  final ParsedTransaction? detected;

  const TransactionDialog({
    super.key,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.onManageCategories,
    this.record,
    this.initialDate,
    this.detected,
  });

  @override
  State<TransactionDialog> createState() => _TransactionDialogState();
}

class _TransactionDialogState extends State<TransactionDialog> {
  late bool _isExpense;
  final _amountCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  CategoryModel? _selectedCategory;
  CategoryModel? _selectedSourceCategory;
  late DateTime _selectedDate;
  TimeOfDay _selectedTime = TimeOfDay.now();

  /// 시간을 직접 골랐는지. 직접 고른 시간은 일정을 골라도 바꾸지 않습니다.
  bool _isTimePicked = false;

  /// 고른 날짜의 일정. 관련 일정 목록에 시작 시각 순으로 보여 줍니다.
  List<ScheduleModel> _schedules = const [];
  bool _isLoadingSchedules = false;
  bool _scheduleLoadFailed = false;
  int? _selectedScheduleId;

  List<CategoryModel> get _activeCategories =>
      _isExpense ? widget.expenseCategories : widget.incomeCategories;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    if (record == null) {
      final detected = widget.detected;
      _selectedDate = detected?.time ?? widget.initialDate ?? DateTime.now();
      if (detected == null) {
        _isExpense = widget.expenseCategories.isNotEmpty;
      } else {
        _isExpense = detected.direction == TransactionDirection.expense;
        _selectedTime = TimeOfDay.fromDateTime(detected.time);
        // 실제 거래 시각이므로 일정을 골라도 그대로 둡니다.
        _isTimePicked = true;
        _amountCtrl.text = detected.amount.toString();
      }
      _selectedCategory = _activeCategories.firstOrNull;
      _selectedSourceCategory = widget.incomeCategories.firstOrNull;
    } else {
      _fillFrom(record);
    }
    _loadSchedules();
  }

  void _fillFrom(AccountRecordModel record) {
    _selectedDate = record.transactionTime;
    _selectedTime = TimeOfDay.fromDateTime(record.transactionTime);
    // 이미 저장된 시간이므로 일정을 바꿔도 그대로 둡니다.
    _isTimePicked = true;
    _isExpense = record.categoryType == 'EXPENSE';
    _selectedCategory = _activeCategories
        .where((category) => category.id == record.categoryId)
        .firstOrNull;
    _selectedSourceCategory = widget.incomeCategories
        .where((category) => category.id == record.sourceCategoryId)
        .firstOrNull;
    _selectedScheduleId = record.scheduleId;
    _amountCtrl.text = record.amount.toString();
    _memoCtrl.text = record.memo ?? '';
  }

  Future<void> _loadSchedules() async {
    final date = _selectedDate;
    setState(() {
      _schedules = const [];
      _isLoadingSchedules = true;
      _scheduleLoadFailed = false;
    });
    try {
      final schedules = await ScheduleApi.fetchByDate(_dateStr(date));
      // 기다리는 사이 날짜를 또 바꿨다면 늦게 도착한 이전 날짜 결과는 버립니다.
      if (!mounted || date != _selectedDate) return;
      setState(() {
        _schedules = [...schedules]
          ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
        _isLoadingSchedules = false;
      });
    } catch (_) {
      if (!mounted || date != _selectedDate) return;
      setState(() {
        _isLoadingSchedules = false;
        _scheduleLoadFailed = true;
      });
    }
  }

  String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 드롭다운에 넣을 일정. 이미 연결된 일정은 아직 불러오는 중이거나 다른 날짜의 일정이라
  /// 목록에 없어도 넣어, 저장할 때 연결이 풀리지 않게 합니다.
  List<int?> get _scheduleOptions {
    final ids = _schedules.map((schedule) => schedule.id).toList();
    return [
      null,
      if (_selectedScheduleId != null && !ids.contains(_selectedScheduleId))
        _selectedScheduleId,
      ...ids,
    ];
  }

  String _scheduleLabel(int? id) {
    if (id == null) return '선택 안 함';
    return _schedules.where((schedule) => schedule.id == id).firstOrNull?.label ??
        widget.record?.scheduleTitle ??
        '연결된 일정';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  // 지출 수단(=돈이 빠져나가는 수입원)은 지출에만 필요합니다.
  // 수입은 수입원 카테고리를 고르는 것만으로 기록되므로 지출 수단을 요구하지 않습니다.
  void _changeType(bool isExpense) {
    setState(() {
      _isExpense = isExpense;
      _selectedCategory = _activeCategories.firstOrNull;
      if (isExpense) {
        _selectedSourceCategory ??= widget.incomeCategories.firstOrNull;
      }
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked == null || DateUtils.isSameDay(picked, _selectedDate)) return;
    setState(() {
      _selectedDate = picked;
      // 앞에서 고른 일정은 이전 날짜의 일정이므로 선택을 풉니다.
      _selectedScheduleId = null;
    });
    await _loadSchedules();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked == null) return;
    setState(() {
      _selectedTime = picked;
      _isTimePicked = true;
    });
  }

  void _selectSchedule(int? id) {
    final schedule = _schedules.where((schedule) => schedule.id == id).firstOrNull;
    setState(() {
      _selectedScheduleId = id;
      if (schedule != null && !_isTimePicked) {
        _selectedTime = TimeOfDay(
          hour: schedule.startMinute ~/ 60,
          minute: schedule.startMinute % 60,
        );
      }
    });
  }

  /// 고를 일정이 없는 이유를 드롭다운 아래에 알려 줍니다.
  Widget _buildScheduleStatus() {
    if (_scheduleLoadFailed) {
      return Row(children: [
        const Expanded(
          child: Text('일정을 불러오지 못했습니다.', style: AppTextStyles.caption),
        ),
        TextButton(onPressed: _loadSchedules, child: const Text('다시 시도')),
      ]);
    }
    if (_schedules.isNotEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        _isLoadingSchedules ? '일정을 불러오는 중입니다.' : '이 날짜에 등록된 일정이 없습니다.',
        style: AppTextStyles.caption,
      ),
    );
  }

  String get _formattedDate =>
      '${_selectedDate.month}월 ${_selectedDate.day}일';

  String get _formattedTime {
    final hour = _selectedTime.hour.toString().padLeft(2, '0');
    final minute = _selectedTime.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = _isExpense ? AppColors.expenseAccent : AppColors.incomeAccent;
    final selectedCategory = _selectedCategory;
    return Dialog(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
            child: Row(children: [
              _TypeTab(label: '지출 내역', isActive: _isExpense, activeColor: AppColors.expenseAccent, onTap: () => _changeType(true)),
              _TypeTab(label: '수입 내역', isActive: !_isExpense, activeColor: AppColors.incomeAccent, onTap: () => _changeType(false)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _AmountField(controller: _amountCtrl, isExpense: _isExpense, color: activeColor),
              const SizedBox(height: 18),
              const _DialogLabel('날짜 · 시간'),
              Row(children: [
                Expanded(
                  child: _PickerField(
                    icon: Icons.calendar_today_outlined,
                    label: _formattedDate,
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PickerField(
                    icon: Icons.access_time,
                    label: _formattedTime,
                    onTap: _pickTime,
                  ),
                ),
              ]),
              const SizedBox(height: 18),
              const _DialogLabel('관련 일정(선택)'),
              _FormDropdown<int?>(
                icon: Icons.event_note_outlined,
                value: _selectedScheduleId,
                items: _scheduleOptions,
                labelOf: _scheduleLabel,
                onChanged: _selectSchedule,
              ),
              _buildScheduleStatus(),
              const SizedBox(height: 18),
              _DialogLabel(_isExpense ? '지출 카테고리' : '수입원 카테고리'),
              if (selectedCategory != null)
                _FormDropdown<CategoryModel>(
                  icon: Icons.sell_outlined,
                  value: selectedCategory,
                  items: _activeCategories,
                  labelOf: (category) => category.name,
                  onChanged: (category) => setState(() => _selectedCategory = category),
                )
              else
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onManageCategories();
                  },
                  child: const Text('지출 카테고리 추가하기'),
                ),
              if (_isExpense && widget.incomeCategories.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _DialogLabel('지출 수단'),
                _FormDropdown<CategoryModel?>(
                  icon: Icons.account_balance_wallet_outlined,
                  value: _selectedSourceCategory,
                  items: [
                    // 지출 수단 없이 저장된 예전 내역은 고르기 전까지 비워 둡니다.
                    if (_selectedSourceCategory == null) null,
                    ...widget.incomeCategories,
                  ],
                  labelOf: (source) => source?.name ?? '선택 안 함',
                  onChanged: (source) => setState(() => _selectedSourceCategory = source),
                ),
              ],
              const SizedBox(height: 18),
              const _DialogLabel('메모(선택)'),
              TextField(
                controller: _memoCtrl,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '메모를 입력하세요',
                  filled: true,
                  fillColor: AppColors.inputFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    borderSide: const BorderSide(color: AppColors.inputBorder),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              AppPrimaryButton(
                backgroundColor: activeColor,
                label: widget.record != null
                    ? '수정 저장하기'
                    : widget.detected != null
                        ? '확인하고 등록하기'
                        : '기록 저장하기',
                onPressed: selectedCategory == null
                    ? null
                    : () {
                        final amount = int.tryParse(_amountCtrl.text.trim()) ?? 0;
                        if (amount <= 0) {
                          showAppSnackBar(context, '금액을 입력해 주세요.');
                          return;
                        }
                        final transactionTime = DateTime(
                          _selectedDate.year,
                          _selectedDate.month,
                          _selectedDate.day,
                          _selectedTime.hour,
                          _selectedTime.minute,
                        );
                        final memo = _memoCtrl.text.trim();
                        Navigator.pop(
                          context,
                          TransactionInput(
                            amount: amount,
                            category: selectedCategory,
                            sourceCategory: _isExpense ? _selectedSourceCategory : null,
                            scheduleId: _selectedScheduleId,
                            transactionTime: transactionTime,
                            memo: memo.isEmpty ? null : memo,
                          ),
                        );
                      },
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _DialogLabel extends StatelessWidget {
  final String text;
  const _DialogLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w600)),
  );
}

/// 날짜/시간처럼 탭하면 시스템 피커가 뜨는 입력 필드.
/// 다른 폼 필드와 같은 테두리·모서리를 써서 하나의 폼처럼 보이게 합니다.
class _PickerField extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PickerField({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.inputFill,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(color: AppColors.inputBorder),
        ),
        child: Row(children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 카테고리/지출 수단처럼 아이콘 + 드롭다운을 하나의 카드형 필드로 묶어 보여줍니다.
class _FormDropdown<T> extends StatelessWidget {
  final IconData icon;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  const _FormDropdown({
    required this.icon,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.inputFill,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.inputBorder),
      ),
      child: DropdownButtonFormField<T>(
        value: value,
        isExpanded: true,
        icon: const Icon(Icons.expand_more, size: AppIconSize.inline, color: AppColors.textTertiary),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          prefixIcon: Icon(icon, size: 18, color: AppColors.primary),
        ),
        style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
        items: items
            .map(
              (item) => DropdownMenuItem(
                value: item,
                child: Text(
                  labelOf(item),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        // T 가 null 을 허용하면 '선택 안 함'처럼 값이 null 인 항목도 고를 수 있습니다.
        onChanged: (next) => onChanged(next as T),
      ),
    );
  }
}

class _AmountField extends StatelessWidget {
  final TextEditingController controller;
  final bool isExpense;
  final Color color;
  const _AmountField({required this.controller, required this.isExpense, required this.color});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    decoration: BoxDecoration(color: AppColors.inputFill, borderRadius: BorderRadius.circular(AppRadius.card), border: Border.all(color: AppColors.inputBorder)),
    child: Row(children: [
      Text(isExpense ? '−' : '+', style: AppTextStyles.amount.copyWith(color: color)),
      const SizedBox(width: 4),
      Expanded(child: TextField(controller: controller, keyboardType: TextInputType.number, textAlign: TextAlign.right, style: AppTextStyles.amount, decoration: InputDecoration(border: InputBorder.none, hintText: '0', hintStyle: TextStyle(fontSize: AppTextStyles.amount.fontSize, color: AppColors.textTertiary)))),
      Text('원', style: TextStyle(fontSize: AppTextStyles.subtitle.fontSize, color: AppColors.textTertiary)),
    ]),
  );
}

class _TypeTab extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color activeColor;
  final VoidCallback onTap;

  const _TypeTab({required this.label, required this.isActive, required this.activeColor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isActive ? activeColor.withValues(alpha: 0.08) : AppColors.inputFill,
            border: Border(bottom: BorderSide(color: isActive ? activeColor : Colors.transparent, width: 2)),
          ),
          child: Center(
            child: Text(
              label,
              style: AppTextStyles.body.copyWith(
                fontWeight: FontWeight.w600,
                color: isActive ? activeColor : AppColors.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
