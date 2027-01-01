import 'package:flutter/material.dart';

import '../../models/account_record_model.dart';
import '../../routes/routes.dart';
import '../../services/account_record_api.dart';
import '../../services/bank_notification_service.dart';
import '../../services/category_api.dart';
import '../../services/notification_service.dart';
import '../../services/pending_transaction_store.dart';
import '../../services/transaction_parser.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/cash/bank_notification_card.dart';
import '../../widgets/cash/bank_notification_consent_dialog.dart';
import '../../widgets/cash/transaction_dialog.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_primary_button.dart';
import '../../widgets/common/app_snackbar.dart';
import '../../widgets/template/app_top_bar.dart';
import '../../widgets/template/bottom_nav_layout.dart';

/// 문자·알림에서 읽은 거래를 사용자가 확인하고 등록하는 화면.
///
/// 읽은 거래는 대기 목록에만 쌓입니다. 사용자가 한 건씩 열어 내용을 확인하고
/// 등록 버튼을 눌러야 가계부에 저장됩니다.
class TransactionInboxScreen extends StatefulWidget {
  const TransactionInboxScreen({super.key});

  @override
  State<TransactionInboxScreen> createState() => _TransactionInboxScreenState();
}

class _TransactionInboxScreenState extends State<TransactionInboxScreen>
    with WidgetsBindingObserver {
  List<PendingTransaction>? _items;
  bool _isBusy = false;

  /// 금융 앱 알림 자동 수집 상태. 지원하지 않거나 확인하지 못했으면 null 이고 카드를 숨깁니다.
  BankNotificationStatus? _collecting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.isInboxOpen = true;
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.instance.isInboxOpen = false;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// 그동안 금융 앱 알림에서 모인 거래를 가져와 목록을 다시 보여 줍니다.
  Future<void> _refresh() async {
    await Future.wait([_loadStatus(), _collectAndLoad()]);
  }

  Future<void> _collectAndLoad() async {
    await BankNotificationService.collect();
    await _loadItems();
    await BankNotificationService.dismissAlert();
  }

  Future<void> _loadStatus() async {
    if (!BankNotificationService.isSupported) return;
    try {
      final status = await BankNotificationService.fetchStatus();
      if (mounted) setState(() => _collecting = status);
    } catch (_) {
      // 상태를 몰라도 붙여넣기와 대기 목록은 그대로 쓸 수 있습니다.
    }
  }

  Future<void> _toggleCollecting(bool enabled) async {
    if (enabled &&
        !await showBankNotificationConsent(context, apps: _collecting!.apps)) {
      return;
    }
    await _runCollectingAction(() async {
      await BankNotificationService.setEnabled(enabled);
      await _loadStatus();
      if (enabled && _collecting?.alertAllowed == false) {
        // 거부해도 수집은 계속합니다. 팝업이 뜨지 않는다는 안내만 카드에 남습니다.
        await NotificationService.instance.requestPermission();
        await _loadStatus();
      }
      if (enabled && _collecting?.accessGranted == false) {
        await BankNotificationService.openSettings();
      }
    });
  }

  Future<void> _runCollectingAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (e, stackTrace) {
      if (!mounted) return;
      showErrorSnackBar(
        context,
        e,
        fallback: '금융 앱 알림 자동 수집을 설정하지 못했습니다.',
        stackTrace: stackTrace,
      );
    }
  }

  Future<void> _loadItems() async {
    final items = await PendingTransactionStore.load();
    if (mounted) setState(() => _items = items);
  }

  Future<void> _paste() async {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _PasteDialog(),
    );
    if (text == null || !mounted) return;

    final result = TransactionParser.parse(
      title: '',
      body: text,
      receivedAt: DateTime.now(),
    );
    switch (result.status) {
      case TransactionParseStatus.parsed:
        final added = await PendingTransactionStore.add(result.transaction!);
        await _loadItems();
        if (!mounted) return;
        showAppSnackBar(
          context,
          added ? '확인할 거래에 추가했습니다.' : '이미 확인할 거래에 있습니다.',
        );
      case TransactionParseStatus.ignored:
        showAppSnackBar(context, '거래 내역이 아닌 문자입니다.');
      case TransactionParseStatus.unrecognized:
        showAppSnackBar(
          context,
          '거래 내용을 읽지 못했습니다.',
          action: SnackBarAction(label: '직접 입력', onPressed: () => _register(null)),
        );
    }
  }

  /// 입력 팝업에서 확인을 마친 내용만 저장합니다. [item] 이 null 이면 빈 팝업으로 직접 입력합니다.
  Future<void> _register(PendingTransaction? item) async {
    if (_isBusy || !mounted) return;
    setState(() => _isBusy = true);
    try {
      final categories = await CategoryApi.fetchAll();
      if (!mounted) return;
      final input = await showTransactionDialog(
        context,
        categories: categories,
        onManageCategories: () =>
            Navigator.of(context).pushNamed(Routes.myExpenseCategory),
        detected: item?.transaction,
      );
      if (input == null || !mounted) return;
      if (await _isRecorded(input) && !await _confirmDuplicate()) return;

      await AccountRecordApi.create(
        amount: input.amount,
        categoryId: input.category.id,
        sourceCategoryId: input.sourceCategory?.id,
        scheduleId: input.scheduleId,
        transactionTime: input.transactionTime,
        memo: input.memo,
        importKey: item?.importKey,
      );
      if (item != null) await PendingTransactionStore.remove(item);
      await _loadItems();
      if (!mounted) return;
      showAppSnackBar(context, input.isExpense ? '지출을 등록했습니다.' : '수입을 등록했습니다.');
    } catch (e, stackTrace) {
      if (!mounted) return;
      showErrorSnackBar(
        context,
        e,
        fallback: '가계부에 등록하지 못했습니다.',
        stackTrace: stackTrace,
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// 같은 시각, 같은 금액의 내역이 가계부에 이미 있는지 확인합니다.
  Future<bool> _isRecorded(TransactionInput input) async {
    final time = input.transactionTime;
    final date = '${time.year}-${_twoDigits(time.month)}-${_twoDigits(time.day)}';
    final records = await AccountRecordApi.fetchByDate(date);
    return records.any((AccountRecordModel record) =>
        record.categoryType == input.category.type &&
        record.amount == input.amount &&
        record.transactionTime.hour == time.hour &&
        record.transactionTime.minute == time.minute);
  }

  Future<bool> _confirmDuplicate() async {
    if (!mounted) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: '이미 등록된 거래 같아요',
        content: const Text('같은 시각, 같은 금액의 내역이 가계부에 있습니다.\n그래도 등록할까요?'),
        confirmLabel: '등록',
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _discard(PendingTransaction item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: '목록에서 지우기',
        content: const Text('이 거래를 가계부에 등록하지 않고 지울까요?'),
        confirmLabel: '지우기',
        confirmColor: AppColors.expenseAccent,
        onConfirm: () => Navigator.pop(ctx, true),
      ),
    );
    if (confirmed != true) return;
    await PendingTransactionStore.remove(item);
    await _loadItems();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final collecting = _collecting;
    return Scaffold(
      // 하단 바가 본문 위에 떠 있도록 본문을 바 뒤까지 늘립니다.
      extendBody: true,
      backgroundColor: AppColors.background,
      appBar: const AppTopBar(title: '문자·알림 등록'),
      body: SafeArea(
        child: items == null
            ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
            : RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  children: [
                    const _Notice(),
                    const SizedBox(height: 14),
                    if (collecting != null) ...[
                      BankNotificationCard(
                        status: collecting,
                        onChanged: _toggleCollecting,
                        onOpenSettings: () => _runCollectingAction(
                            BankNotificationService.openSettings),
                        onOpenAlertSettings:
                            NotificationService.instance.openSystemSettings,
                      ),
                      const SizedBox(height: 14),
                    ],
                    AppPrimaryButton(
                      label: '문자 붙여넣기',
                      onPressed: _isBusy ? null : _paste,
                    ),
                    const SizedBox(height: 24),
                    Text('확인할 거래 ${items.length}건', style: AppTextStyles.subtitle),
                    const SizedBox(height: 10),
                    if (items.isEmpty) _EmptyItems(
                        isCollecting: collecting != null &&
                            collecting.enabled &&
                            collecting.accessGranted,
                      ),
                    for (final item in items) ...[
                      _PendingCard(
                        item: item.transaction,
                        source: item.source,
                        maybeOwnTransfer: items.any((other) =>
                            TransactionParser.looksLikeOwnTransfer(
                                item.transaction, other.transaction)),
                        maybeSame: items.any((other) =>
                            !identical(other, item) &&
                            TransactionParser.looksLikeSameTransaction(
                                item.transaction, other.transaction)),
                        onRegister: _isBusy ? null : () => _register(item),
                        onDiscard: _isBusy ? null : () => _discard(item),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
      ),
      bottomNavigationBar: const AppBottomNavBar(currentItem: AppNavItem.cash),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined,
              size: AppIconSize.inline, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              '확인하고 등록한 거래만 가계부에 저장됩니다.\n문자와 알림 원문은 저장하지 않습니다.',
              style: AppTextStyles.caption,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyItems extends StatelessWidget {
  /// 금융 앱 알림을 자동으로 모으는 중인지.
  final bool isCollecting;

  const _EmptyItems({required this.isCollecting});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Text(
        isCollecting
            ? '확인할 거래가 없습니다.\n금융 앱에서 입출금·결제 알림이 오면 여기에 모입니다.'
            : '확인할 거래가 없습니다.\n은행에서 받은 입출금 문자를 붙여넣어 보세요.',
        textAlign: TextAlign.center,
        style: AppTextStyles.caption,
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  final ParsedTransaction item;

  /// 알림을 보낸 앱의 이름. 붙여넣은 문자면 null 입니다.
  final String? source;
  final bool maybeOwnTransfer;
  final bool maybeSame;
  final VoidCallback? onRegister;
  final VoidCallback? onDiscard;

  const _PendingCard({
    required this.item,
    required this.source,
    required this.maybeOwnTransfer,
    required this.maybeSame,
    required this.onRegister,
    required this.onDiscard,
  });

  @override
  Widget build(BuildContext context) {
    final isExpense = item.direction == TransactionDirection.expense;
    final time = item.time;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                isExpense ? '지출' : '수입',
                style: AppTextStyles.label.copyWith(
                  color: isExpense ? AppColors.expense : AppColors.income,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  source ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.caption,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${time.month}월 ${time.day}일 ${_twoDigits(time.hour)}:${_twoDigits(time.minute)}',
                style: AppTextStyles.caption,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_withCommas(item.amount)}원',
            style: AppTextStyles.amount.copyWith(
              color: isExpense ? AppColors.expense : AppColors.income,
            ),
          ),
          if (maybeOwnTransfer) ...[
            const SizedBox(height: 6),
            const Text(
              '내 계좌끼리 옮긴 돈일 수 있어요. 그렇다면 지워 주세요.',
              style: AppTextStyles.caption,
            ),
          ],
          if (maybeSame) ...[
            const SizedBox(height: 6),
            const Text(
              '목록에 있는 다른 거래와 같은 거래일 수 있어요. 그렇다면 하나만 등록해 주세요.',
              style: AppTextStyles.caption,
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: onDiscard,
                    child: const Text('지우기'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppPrimaryButton(label: '확인하기', onPressed: onRegister),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '문자 붙여넣기',
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: 4,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: '입출금 문자 한 건을 붙여넣으세요',
          filled: true,
          fillColor: AppColors.inputFill,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
            borderSide: const BorderSide(color: AppColors.inputBorder),
          ),
        ),
      ),
      confirmLabel: '읽기',
      onConfirm: () {
        final text = _controller.text.trim();
        if (text.isNotEmpty) Navigator.pop(context, text);
      },
    );
  }
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _withCommas(int value) => value
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
