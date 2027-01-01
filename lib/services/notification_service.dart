import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/schedule_model.dart';
import '../models/todo_model.dart';
import '../routes/routes.dart';
import 'bank_notification_service.dart';
import 'notification_planner.dart';
import 'notification_settings.dart';
import 'schedule_api.dart';
import 'todo_api.dart';

/// 기기에 예약되어 아직 울리지 않은 알림.
class ScheduledNotification {
  final int id;
  final String title;

  /// 울릴 예정 시각. 이전 버전이 걸어 둔 알림은 알 수 없어 null 입니다.
  final DateTime? at;

  const ScheduledNotification({
    required this.id,
    required this.title,
    required this.at,
  });
}

/// 기기 로컬 예약 알림. 서버 푸시 없이, 일정·할 일이 바뀔 때마다
/// 앞으로 [_syncDays]일치 알림을 전부 지우고 다시 겁니다.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _syncDays = 7;
  // 실제 알림은 0부터 순번을 쓰므로 겹치지 않게 큰 값으로 고정합니다.
  static const _testId = 1000000;
  static const _testDelay = Duration(minutes: 1);
  // Android 가 정확하지 않은 알람을 늦출 수 있는 최대 시간. 이보다 지났으면 알람이 지워진 것으로 봅니다.
  static const _maxDelay = Duration(hours: 1);
  static const _overdueDelay = Duration(seconds: 3);
  static const _permissionAskedKey = 'notif_permission_asked';
  static const _channelId = 'todo_reminders';
  static const _channelName = '할 일 알림';
  static const _channelDescription = '일정 시작·종료 전과 하루 마무리 때 남은 할 일을 알려드려요';

  final _plugin = FlutterLocalNotificationsPlugin();

  /// 알림을 눌렀을 때 화면을 옮기기 위해 MaterialApp 에 연결합니다.
  final navigatorKey = GlobalKey<NavigatorState>();

  /// 확인할 거래 화면이 열려 있는지. 팝업 알림을 눌러도 같은 화면을 또 쌓지 않게 합니다.
  bool isInboxOpen = false;
  bool _ready = false;
  bool _loggedIn = false;
  // 로그인 전(앱이 꺼진 상태 포함)에 누른 알림의 날짜. 로그인 직후 이 날짜로 엽니다.
  DateTime? _pendingDate;
  Timer? _debounce;
  Future<void>? _running;
  bool _rerun = false;
  // 마지막 재계산이 정확한 알람으로 걸었는지. 아직 재계산하지 않았으면 null 입니다.
  bool? _syncedExact;
  // 로그아웃 시 올라갑니다. 진행 중이던 동기화가 로그아웃 뒤에 알림을 다시 걸지 못하게 막습니다.
  int _generation = 0;

  /// Android 에서만 동작합니다. 그 밖의 플랫폼과 테스트에서는 모든 호출이 아무 일도 하지 않습니다.
  bool get isSupported => _ready;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
        ),
        onDidReceiveNotificationResponse: (response) =>
            _onTap(response.payload),
      );
      _ready = true;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _pendingDate = _parseDate(launch!.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('알림 초기화 실패: $e');
    }
  }

  Future<bool> isPermitted() async {
    if (!_ready) return false;
    return await _android?.areNotificationsEnabled() ?? false;
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    return await _android?.requestNotificationsPermission() ?? false;
  }

  /// 예정한 시각에 정확히 울리게 예약할 수 있는지. 아니면 Android 가 늦게 울릴 수 있습니다.
  Future<bool> canScheduleExact() async {
    if (!_ready) return false;
    return await _android?.canScheduleExactNotifications() ?? false;
  }

  /// 정확한 알람을 허용하는 시스템 설정 화면을 엽니다.
  Future<void> openExactAlarmSettings() async {
    if (!_ready) return;
    try {
      await _android?.requestExactAlarmsPermission();
    } on PlatformException catch (e) {
      debugPrint('정확한 알람 설정 열기 실패: $e');
    }
  }

  Future<void> openSystemSettings() async {
    if (!_ready) return;
    await _android?.openAppNotificationSettings();
  }

  /// 기기에 예약된 알림을 예정 시각 순으로 돌려줍니다. 시각을 모르는 알림은 맨 뒤에 둡니다.
  Future<List<ScheduledNotification>> fetchScheduled() async {
    if (!_ready) return const [];
    final requests = await _plugin.pendingNotificationRequests();
    return [
      for (final r in requests)
        ScheduledNotification(
          id: r.id,
          title: r.title ?? '',
          at: _parseScheduledAt(r.payload),
        ),
    ]..sort((a, b) {
      if (a.at == null || b.at == null) {
        return (a.at == null ? 1 : 0) - (b.at == null ? 1 : 0);
      }
      return a.at!.compareTo(b.at!);
    });
  }

  /// 1분 뒤 울리는 테스트 알림을 겁니다. 다시 부르면 앞서 건 테스트 알림을 대신합니다.
  /// 실제 알림과 같은 채널·예약 방식을 써서 기기에서 알림이 울리는지 확인합니다.
  /// 디버그 빌드가 아니거나 알림을 쓸 수 없으면 null 을 돌려줍니다.
  Future<DateTime?> scheduleTest() async {
    if (!kDebugMode || !_ready) return null;
    // 돌고 있는 재계산은 이미 전체 삭제를 정했을 수 있어 끝난 뒤에 겁니다.
    await _running;
    final at = DateTime.now().add(_testDelay);
    await _schedule(
      id: _testId,
      title: '테스트 알림',
      body: '${_formatTime(at)}에 울리도록 예약한 알림이에요',
      date: _formatDate(at),
      at: at,
      exact: await canScheduleExact(),
    );
    return at;
  }

  /// 로그인 후 처음 열 날짜. 로그인 전에 누른 알림이 있으면 그 날짜, 없으면 null 입니다.
  DateTime? takePendingDate() {
    final date = _pendingDate;
    _pendingDate = null;
    return date;
  }

  void _onTap(String? payload) {
    final date = _parseDate(payload);
    if (date == null) return;
    final navigator = navigatorKey.currentState;
    if (!_loggedIn || navigator == null) {
      _pendingDate = date;
      return;
    }
    // 하단 탭 전환과 같은 방식으로 스택을 비우고 이동합니다.
    navigator.pushNamedAndRemoveUntil(
      Routes.dayDetail,
      (route) => false,
      arguments: date,
    );
  }

  // 예약 목록에는 울릴 시각이 없어 payload 에 "열 날짜|예정 시각" 으로 함께 담습니다.
  // 이전 버전이 걸어 둔 알림은 날짜만 있습니다.
  static String _payload(String date, DateTime at) =>
      '$date|${at.toIso8601String()}';

  static DateTime? _parseDate(String? payload) =>
      payload == null ? null : DateTime.tryParse(payload.split('|').first);

  static DateTime? _parseScheduledAt(String? payload) {
    final parts = payload?.split('|') ?? const [];
    return parts.length < 2 ? null : DateTime.tryParse(parts[1]);
  }

  /// 모인 내역을 알리는 팝업 알림을 눌러 들어왔으면 확인할 거래 화면을 엽니다.
  Future<void> _openInboxIfRequested() async {
    try {
      if (!await BankNotificationService.takeOpenRequest()) return;
    } on PlatformException catch (e) {
      debugPrint('누른 알림 확인 실패: ${e.code}');
      return;
    }
    final navigator = navigatorKey.currentState;
    if (!_loggedIn || navigator == null) return;
    if (isInboxOpen) {
      Route<dynamic>? top;
      navigator.popUntil((route) {
        top = route;
        return true;
      });
      // 목록은 앱으로 돌아올 때 새로고침됩니다. 등록하려고 입력하던 팝업은 닫지 않습니다.
      if (top is PageRoute) {
        navigator.popUntil(ModalRoute.withName(Routes.transactionInbox));
      }
      return;
    }
    // 뒤로 가면 가계부가 나오게 쌓습니다.
    unawaited(navigator.pushNamedAndRemoveUntil(Routes.cashDetail, (_) => false));
    unawaited(navigator.pushNamed(Routes.transactionInbox));
  }

  /// 로그인 직후 호출합니다. 처음 한 번만 권한을 묻고, 알림을 다시 계산합니다.
  Future<void> onLogin() async {
    _loggedIn = true;
    unawaited(_openInboxIfRequested());
    if (!_ready) return;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_permissionAskedKey) ?? false)) {
      await prefs.setBool(_permissionAskedKey, true);
      await requestPermission();
    }
    await sync();
  }

  /// 앱으로 돌아왔을 때 호출합니다. 정확한 알람 권한이 바뀌었으면 기존 예약을 새 방식으로 다시 겁니다.
  Future<void> onResume() async {
    if (!_loggedIn) return;
    unawaited(_openInboxIfRequested());
    if (!_ready) return;
    final exact = await canScheduleExact();
    await _running;
    if (_syncedExact != null && _syncedExact != exact) await sync();
  }

  /// 로그아웃·회원 탈퇴 시 예약된 알림을 모두 지웁니다.
  Future<void> clear() async {
    _loggedIn = false;
    _syncedExact = null;
    _generation++;
    _debounce?.cancel();
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  /// 일정·할 일을 바꾼 뒤 호출합니다. 연달아 바뀌는 경우(일정 + 할 일 여러 개 생성)를 한 번으로 묶습니다.
  void requestSync() {
    if (!_ready) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), sync);
  }

  /// 동시에 두 번 돌면 cancelAll 과 예약이 뒤섞이므로 한 번에 하나만 돌리고, 도중에 요청이 오면 끝난 뒤 한 번 더 돕니다.
  Future<void> sync() {
    if (!_ready) return Future.value();
    if (_running != null) {
      _rerun = true;
      return _running!;
    }
    return _running = _syncLoop().whenComplete(() => _running = null);
  }

  Future<void> _syncLoop() async {
    do {
      _rerun = false;
      await _syncOnce();
    } while (_rerun);
  }

  Future<void> _syncOnce() async {
    final generation = _generation;
    try {
      final settings = await NotificationSettings.load();
      var planned = const <PlannedNotification>[];
      if (settings.anyEnabled) {
        final (schedules, todos) = await _fetchUpcoming();
        final now = DateTime.now();
        planned = planNotifications(
          schedules: schedules,
          todos: todos,
          settings: settings,
          now: now,
          unfired: {
            for (final n in await fetchScheduled())
              if (n.at case final at?
                  when !at.isAfter(now) && now.difference(at) <= _maxDelay)
                (at, n.title),
          },
        );
      }
      if (generation != _generation) return;

      final exact = await canScheduleExact();
      await _cancelForSync();
      for (var i = 0; i < planned.length; i++) {
        // 거는 도중 로그아웃하면 clear() 가 지운 뒤에 다시 걸지 않도록 멈춥니다.
        if (generation != _generation) return;
        final n = planned[i];
        await _schedule(
          id: i,
          title: n.title,
          body: n.body,
          date: n.date,
          at: n.at,
          exact: exact,
        );
      }
      _syncedExact = exact;
    } catch (e) {
      debugPrint('알림 재계산 실패: $e');
    }
  }

  /// 재계산 전에 이전 할 일 알림을 지웁니다. 테스트 알림과 모인 내역을 알리는 팝업 알림은 남깁니다.
  Future<void> _cancelForSync() async {
    final ids = {
      for (final r in await _plugin.pendingNotificationRequests()) r.id,
      // 팝업 알림은 안드로이드 쪽에서 tag 를 붙여 띄웁니다.
      for (final n in await _plugin.getActiveNotifications())
        if (n.tag == null) ?n.id,
    };
    for (final id in ids) {
      if (id != _testId) await _plugin.cancel(id: id);
    }
  }

  Future<void> _schedule({
    required int id,
    required String title,
    required String body,
    required String date,
    required DateTime at,
    required bool exact,
  }) async {
    // 예정 시각이 지났지만 아직 울리지 않은 알림은 지난 시각으로 걸 수 없어 곧바로 울리게 합니다.
    final soon = DateTime.now().add(_overdueDelay);
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      payload: _payload(date, at),
      // 절대 시각만 넘기면 되므로 기기 시간대 데이터 없이 UTC 로 변환해 넘깁니다.
      scheduledDate: tz.TZDateTime.from(at.isAfter(soon) ? at : soon, tz.UTC),
      notificationDetails: _details(body),
      androidScheduleMode: mode,
    );

    if (exact) {
      try {
        return await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } on PlatformException catch (e) {
        // 권한을 확인한 뒤 예약하기 전에 꺼진 경우입니다. 알림이 빠지지 않게 아래로 넘어갑니다.
        if (e.code != 'exact_alarms_not_permitted') rethrow;
      }
    }
    // 정확한 알람(SCHEDULE_EXACT_ALARM)을 허용하지 않은 기기에서는 Android 가 늦게 울릴 수 있습니다.
    // 미리 걸수록 허용 폭이 커져 최대 1시간입니다.
    await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
  }

  Future<(List<ScheduleModel>, List<TodoModel>)> _fetchUpcoming() async {
    final now = DateTime.now();
    final dates = List.generate(
      _syncDays,
      (i) => _formatDate(DateTime(now.year, now.month, now.day + i)),
    );
    final perDay = await Future.wait(
      dates.map((date) async {
        final results = await Future.wait([
          ScheduleApi.fetchByDate(date),
          TodoApi.fetchByDate(date),
        ]);
        return (
          results[0] as List<ScheduleModel>,
          results[1] as List<TodoModel>,
        );
      }),
    );
    return (
      [for (final day in perDay) ...day.$1],
      [for (final day in perDay) ...day.$2],
    );
  }

  static String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _formatTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}:'
      '${d.second.toString().padLeft(2, '0')}';

  static NotificationDetails _details(String body) => NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: BigTextStyleInformation(body),
    ),
  );
}
