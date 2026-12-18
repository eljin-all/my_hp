import 'package:flutter/material.dart';

import 'package:project_hp/features/calendar/presentation/health_calendar_screen.dart';
import 'package:project_hp/features/catalog/presentation/state_list_screen.dart';
import 'package:project_hp/features/medications/presentation/medications_screen.dart';
import 'package:project_hp/features/references/presentation/references_screens.dart';
import 'package:project_hp/features/reminders/presentation/reminders_screen.dart';
import 'package:project_hp/features/trends/presentation/trends_screen.dart';
import 'package:project_hp/features/weekly_summary/presentation/weekly_summary_screen.dart';

/// Переходы из профиля, вынесенные отдельно от виджета экрана.
class ProfileNavigation {
  const ProfileNavigation._();

  static void openSelected(BuildContext context, String type, String title) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            StateListScreen(type: type, title: title, onlySelected: true),
      ),
    );
  }

  static void openTrends(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const TrendsScreen()));
  }

  static void openWeeklySummary(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const WeeklySummaryScreen()));
  }

  static void openMedications(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const MedicationsScreen()));
  }

  static void openCalendar(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const HealthCalendarScreen()));
  }

  static void openReferences(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const ReferenceHubScreen()));
  }

  static void openReminders(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RemindersScreen()));
  }
}
