import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'package:project_hp/features/reminders/domain/entities/reminder.dart';
import 'package:project_hp/features/reminders/domain/services/reminder_scheduler.dart';

/// Локальные уведомления через flutter_local_notifications.
/// Все ошибки платформы подавляются, чтобы приложение не падало на
/// платформах без поддержки уведомлений.
class LocalNotificationScheduler implements ReminderScheduler {
  LocalNotificationScheduler({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  static const String channelId = 'my_hp_reminders';
  static const String channelName = 'Напоминания My HP';
  static const String channelDescription =
      'Локальные напоминания записать день и проверить самочувствие';

  bool _initialized = false;
  Future<void>? _initializing;

  Future<void> initialize() {
    if (_initialized) return Future.value();
    return _initializing ??= _doInitialize().whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _doInitialize() async {
    try {
      tz_data.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        // Оставляем временную зону по умолчанию, чтобы не блокировать запуск.
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_hp'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(settings: settings);
    } catch (_) {
      // Плагин недоступен (например, в тестовом окружении).
    } finally {
      _initialized = true;
    }
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(
          alert: true,
          badge: false,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> scheduleReminder(Reminder reminder) async {
    await initialize();
    final id = reminder.id;
    if (id == null) return;
    try {
      await _cancelRaw(id);
      if (!reminder.enabled) return;
      final now = tz.TZDateTime.now(tz.local);
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_hp',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );
      for (final dayIndex in reminder.selectedWeekdays) {
        final next = nextReminderOccurrence(
          now: now,
          weekdayIndex: dayIndex,
          minutes: reminder.minutes,
        );
        final scheduled = tz.TZDateTime(
          tz.local,
          next.year,
          next.month,
          next.day,
          next.hour,
          next.minute,
        );
        await _plugin.zonedSchedule(
          id: id * 10 + dayIndex,
          title: 'My HP',
          body: reminder.title,
          scheduledDate: scheduled,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (_) {
      // Не ломаем экран напоминаний из-за ошибки планировщика.
    }
  }

  @override
  Future<void> cancelReminder(int reminderId) async {
    await initialize();
    try {
      await _cancelRaw(reminderId);
    } catch (_) {}
  }

  static int medicationNotificationId(int medicationId, int slotIndex) {
    // Отдельный диапазон id, чтобы не пересекаться с напоминаниями.
    return 1000000 + medicationId * 10 + slotIndex;
  }

  @override
  Future<void> scheduleMedicationReminder({
    required int medicationId,
    required int slotIndex,
    required String title,
    required String body,
    required int minutes,
  }) async {
    await initialize();
    try {
      final notificationId =
          medicationNotificationId(medicationId, slotIndex);
      await _plugin.cancel(id: notificationId);
      final now = tz.TZDateTime.now(tz.local);
      final hour = (minutes ~/ 60).clamp(0, 23);
      final minute = (minutes % 60).clamp(0, 59);
      var scheduled =
          tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
      if (!scheduled.isAfter(now)) {
        final next = now.add(const Duration(days: 1));
        scheduled = tz.TZDateTime(
          tz.local,
          next.year,
          next.month,
          next.day,
          hour,
          minute,
        );
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_hp',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );
      await _plugin.zonedSchedule(
        id: notificationId,
        title: title,
        body: body,
        scheduledDate: scheduled,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Не ломаем экран лекарств из-за ошибки планировщика.
    }
  }

  @override
  Future<void> cancelMedicationReminder(int medicationId) async {
    await initialize();
    for (var slot = 0; slot < 10; slot++) {
      try {
        await _plugin.cancel(
          id: medicationNotificationId(medicationId, slot),
        );
      } catch (_) {}
    }
  }

  Future<void> _cancelRaw(int reminderId) async {
    for (var day = 0; day < 7; day++) {
      try {
        await _plugin.cancel(id: reminderId * 10 + day);
      } catch (_) {}
    }
  }
}
