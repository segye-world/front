import 'package:flutter/material.dart';

import '../../models/account_record_model.dart';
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
  final DateTime transactionTime;
  final String? memo;

  const TransactionInput({
    required this.amount,
    required this.category,
    required this.sourceCategory,
    required this.transactionTime,
    required this.memo,
  });

  bool get isExpense => category.type == 'EXPENSE';
}

/// 수입·지출 입력 팝업을 띄우고, 저장을 누르면 입력한 내용을 돌려줍니다. 닫으면 null 입니다.
/// 서버 저장은 부른 쪽에서 합니다.
Future<TransactionInput?> showTransactionDialog(
  BuildContext context, {
  required List<CategoryModel> categories,
  required VoidCallback onManageCategories,
}) async {
  final expenseCategories =
      categories.where((category) => category.type == 'EXPENSE').toList();
  final incomeCategories =
      categories.where((category) => category.type == 'INCOME').toList();
  if (incomeCategories.isEmpty) {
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
    ),
  );
}

/// 수입·지출을 입력하는 팝업.
class TransactionDialog extends StatefulWidget {
  final List<CategoryModel> expenseCategories;
  // 수입원(=지출 수단) 목록. 수입 추가에서는 카테고리로, 지출 추가에서는 지출 수단으로 쓰인다.
  final List<CategoryModel> incomeCategories;
  final VoidCallback onManageCategories;

  const TransactionDialog({
    super.key,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.onManageCategories,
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
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();

  List<CategoryModel> get _activeCategories =>
      _isExpense ? widget.expenseCategories : widget.incomeCategories;

  @override
  void initState() {
    super.initState();
    _isExpense = widget.expenseCategories.isNotEmpty;
    _selectedCategory = _activeCategories.firstOrNull;
    _selectedSourceCategory = widget.incomeCategories.firstOrNull;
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
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) setState(() => _selectedTime = picked);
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
              if (_isExpense && _selectedSourceCategory != null) ...[
                const SizedBox(height: 18),
                const _DialogLabel('지출 수단'),
                _FormDropdown<CategoryModel>(
                  icon: Icons.account_balance_wallet_outlined,
                  value: _selectedSourceCategory!,
                  items: widget.incomeCategories,
                  labelOf: (source) => source.name,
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
                label: '기록 저장하기',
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
