import 'package:project_hp/features/catalog/domain/entities/activity.dart';
import 'package:project_hp/features/catalog/domain/entities/disease.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma.dart';
import 'package:project_hp/features/catalog/domain/entities/trauma_details.dart';
import 'package:project_hp/features/diary/domain/entities/diary_entry.dart';
import 'package:project_hp/features/hp/domain/entities/hp_record.dart';
import 'package:project_hp/features/profile/domain/entities/user_model.dart';
import 'package:project_hp/features/trends/domain/entities/trend_report.dart';

class ReportDisease {
  final Disease disease;
  final double param;

  const ReportDisease({required this.disease, required this.param});
}

class ReportTrauma {
  final Trauma trauma;
  final TraumaDetails details;

  const ReportTrauma({required this.trauma, required this.details});
}

class ReportActivity {
  final Activity activity;
  final double param;

  const ReportActivity({required this.activity, required this.param});
}

class HealthReportData {
  final DateTime from;
  final DateTime to;
  final DateTime generatedAt;
  final UserModel? user;
  final List<ReportDisease> diseases;
  final List<ReportTrauma> traumas;
  final List<ReportActivity> activities;
  final List<DiaryEntry> diary;
  final List<HpRecord> hpHistory;
  final TrendReport trends;

  const HealthReportData({
    required this.from,
    required this.to,
    required this.generatedAt,
    required this.user,
    required this.diseases,
    required this.traumas,
    required this.activities,
    required this.diary,
    required this.hpHistory,
    required this.trends,
  });
}
