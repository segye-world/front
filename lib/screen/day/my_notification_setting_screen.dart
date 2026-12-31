import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/notification_service.dart';
import '../../services/notification_settings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/common/app_primary_button.dart';
import '../../widgets/common/app_snackbar.dart';
import '../../widgets/template/base_scaffold.dart';
import '../../widgets/template/bottom_nav_layout.dart';

class MyNotificationSettingScreen extends StatefulWidget {
  const MyNotificationSettingScreen({
    super.key,
    this.showDebugTools = kDebugMode,
  });

  /// 알림 확인용 버튼과 예약 목록을 보일지. 디버그 빌드가 아니면 true 여도 보이지 않습니다.
  final bool showDebugTools;

  @override
  State<MyNotificationSettingScreen> createState() =>
      _MyNotificationSettingScreenState();
}

class _MyNotificationSettingScreenState
    extends State<MyNotificationSettingScreen>
    with WidgetsBindingObserver {
  final _service = NotificationService.instance;
  // 저장된 값과 화면에서 바꾸는 중인 값. 둘이 다를 때만 저장 버튼이 켜집니다.
  NotificationSettings? _saved;
  NotificationSettings? _draft;
  bool _permitted = true;
  bool _exactAllowed = true;
  bool _saving = false;
  List<ScheduledNotification> _scheduled = const [];

  bool get _showDebugTools => kDebugMode && widget.showDebugTools;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 시스템 설정에서 권한을 켜고 돌아오면 안내 배너를 갱신합니다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshPermission();
    _refreshAfterResync();
  }

  // 권한이 바뀌어 다시 예약하는 중이면 끝난 뒤의 목록을 보여줍니다.
  Future<void> _refreshAfterResync() async {
    await _service.onResume();
    await _refreshScheduled();
  }

  Future<void> _load() async {
    final settings = await NotificationSettings.load();
    final permitted = await _service.isPermitted();
    final exactAllowed = await _service.canScheduleExact();
    if (!mounted) return;
    setState(() {
      _saved = settings;
      _draft = settings;
      _permitted = permitted;
      _exactAllowed = exactAllowed;
    });
    await _refreshScheduled();
  }

  Future<void> _refreshScheduled() async {
    if (!_showDebugTools) return;
    final scheduled = await _service.fetchScheduled();
    if (mounted) setState(() => _scheduled = scheduled);
  }

  Future<void> _refreshPermission() async {
    final permitted = await _service.isPermitted();
    final exactAllowed = await _service.canScheduleExact();
    if (!mounted) return;
    setState(() {
      _permitted = permitted;
      _exactAllowed = exactAllowed;
    });
  }

  Future<void> _toggle(
    NotificationSettings next, {
    required bool turnedOn,
  }) async {
    // 켜려는데 권한이 없으면 스위치는 꺼진 채로 둡니다.
    if (turnedOn && !await _ensurePermitted()) return;
    if (mounted) setState(() => _draft = next);
  }

  /// 권한이 없으면 먼저 묻고, 거절하면 설정 앱으로 안내합니다.
  Future<bool> _ensurePermitted() async {
    if (_permitted) return true;
    final granted = await _service.requestPermission();
    if (!mounted) return false;
    setState(() => _permitted = granted);
    if (!granted) {
      showAppSnackBar(
        context,
        '기기 설정에서 알림을 허용해 주세요.',
        action: SnackBarAction(
          label: '설정 열기',
          onPressed: _service.openSystemSettings,
        ),
      );
    }
    return granted;
  }

  Future<void> _scheduleTest() async {
    if (!await _ensurePermitted()) return;
    final at = await _service.scheduleTest();
    if (!mounted) return;
    showAppSnackBar(
      context,
      at == null ? '테스트 알림을 예약하지 못했어요.' : '1분 뒤 테스트 알림이 울려요.',
    );
    await _refreshScheduled();
  }

  Future<void> _save() async {
    final draft = _draft!;
    setState(() => _saving = true);
    await draft.save();
    await _service.sync();
    if (!mounted) return;
    setState(() {
      _saved = draft;
      _saving = false;
    });
    showAppSnackBar(context, '알림 설정을 저장했어요.');
    await _refreshScheduled();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _draft;
    final dirty = settings != null && settings != _saved;
    return BaseScaffold(
      title: '알림 설정',
      backgroundColor: Colors.white,
      body: settings == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(child: _buildList(settings)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: AppPrimaryButton(
                    label: '저장',
                    onPressed: dirty && !_saving ? _save : null,
                  ),
                ),
              ],
            ),
      bottomNavigationBar: const AppBottomNavBar(
        currentItem: AppNavItem.mypage,
      ),
    );
  }

  Widget _buildList(NotificationSettings settings) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!_service.isSupported)
          const _NoticeBox(message: '이 기기에서는 알림을 지원하지 않아요.')
        else if (!_permitted)
          _NoticeBox(
            message: '기기 알림이 꺼져 있어 알림을 받을 수 없어요.',
            actionLabel: '설정 열기',
            onAction: _service.openSystemSettings,
          )
        else if (!_exactAllowed)
          _NoticeBox(
            message: '알림이 늦게 울릴 수 있어요. 제시간에 받으려면 알람 권한을 켜 주세요.',
            actionLabel: '설정 열기',
            onAction: _service.openExactAlarmSettings,
          ),
        if (!_service.isSupported || !_permitted || !_exactAllowed)
          const SizedBox(height: 16),
        _NotificationTile(
          icon: Icons.calendar_today_outlined,
          title: '일정 시작 알림',
          subtitle: '일정 시작 30분 전에 할 일을 알려드려요',
          value: settings.scheduleStart,
          onChanged: (v) =>
              _toggle(settings.copyWith(scheduleStart: v), turnedOn: v),
        ),
        const SizedBox(height: 8),
        _NotificationTile(
          icon: Icons.timer_outlined,
          title: '일정 종료 알림',
          subtitle: '일정이 끝나기 10분 전, 남은 할 일을 알려드려요',
          value: settings.scheduleEnd,
          onChanged: (v) =>
              _toggle(settings.copyWith(scheduleEnd: v), turnedOn: v),
        ),
        const SizedBox(height: 8),
        _NotificationTile(
          icon: Icons.nightlight_outlined,
          title: '하루 마무리 알림',
          subtitle: '매일 밤 10시에 못 끝낸 할 일을 알려드려요',
          value: settings.dailyWrapUp,
          onChanged: (v) =>
              _toggle(settings.copyWith(dailyWrapUp: v), turnedOn: v),
        ),
        const SizedBox(height: 8),
        const _NotificationTile(
          icon: Icons.bar_chart_outlined,
          title: '주간 소비 리포트',
          subtitle: '매주 월요일에 지난 주 소비 내역을 요약해드려요',
          value: false,
          onChanged: null,
          badge: '준비 중',
        ),
        if (_showDebugTools) ...[
          const SizedBox(height: 24),
          const Text('알림 확인 (디버그 전용)', style: AppTextStyles.subtitle),
          const SizedBox(height: 8),
          AppPrimaryButton(label: '1분 뒤 테스트 알림', onPressed: _scheduleTest),
          const SizedBox(height: 16),
          _ScheduledList(items: _scheduled, onRefresh: _refreshScheduled),
        ],
      ],
    );
  }
}

class _ScheduledList extends StatelessWidget {
  final List<ScheduledNotification> items;
  final VoidCallback onRefresh;

  const _ScheduledList({required this.items, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '예약된 알림 ${items.length}개',
                style: AppTextStyles.subtitle,
              ),
            ),
            IconButton(
              tooltip: '새로고침',
              icon: const Icon(
                Icons.refresh,
                size: 20,
                color: AppColors.primary,
              ),
              onPressed: onRefresh,
            ),
          ],
        ),
        if (items.isEmpty)
          const Text('예약된 알림이 없어요.', style: AppTextStyles.caption),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 104,
                  child: Text(
                    _formatAt(item.at),
                    style: AppTextStyles.caption,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(item.title, style: AppTextStyles.body)),
              ],
            ),
          ),
      ],
    );
  }

  /// 예: `1/2 13:30:00`
  static String _formatAt(DateTime? at) {
    if (at == null) return '시각 모름';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${at.month}/${at.day} '
        '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
  }
}

class _NoticeBox extends StatelessWidget {
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _NoticeBox({required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      constraints: const BoxConstraints(minHeight: 48),
      decoration: BoxDecoration(
        color: AppColors.warningBackground,
        borderRadius: BorderRadius.circular(AppRadius.button),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 20,
            color: AppColors.warningIcon,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: AppTextStyles.small.fontSize,
                color: AppColors.warningText,
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;

  /// null 이면 비활성(준비 중) 상태로 그립니다.
  final ValueChanged<bool>? onChanged;

  /// 제목 옆 작은 배지 (예: "준비 중")
  final String? badge;

  const _NotificationTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                          child: Text(
                            badge!,
                            style: AppTextStyles.tiny.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(subtitle, style: AppTextStyles.caption),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}
