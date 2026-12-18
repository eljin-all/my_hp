import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:project_hp/core/backup/backup_service.dart';
import 'package:project_hp/core/backup/backup_transport.dart';
import 'package:project_hp/core/data/settings_repository.dart';
import 'package:project_hp/core/database/app_database.dart';
import 'package:project_hp/core/files/file_sharer.dart';
import 'package:project_hp/core/security/secure_secret_store.dart';
import 'package:project_hp/core/time/clock.dart';
import 'package:project_hp/features/catalog/data/catalog_database.dart';
import 'package:project_hp/features/catalog/data/catalog_repository.dart';
import 'package:project_hp/features/catalog/data/selection_repository.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_gateway.dart';
import 'package:project_hp/features/catalog/domain/services/catalog_retriever.dart';
import 'package:project_hp/features/diary/data/diary_repository.dart';
import 'package:project_hp/features/emergency/data/emergency_repository.dart';
import 'package:project_hp/features/hp/data/hp_repository.dart';
import 'package:project_hp/features/profile/data/profile_repository.dart';

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => AppDatabase.instance,
);

final clockProvider = Provider<Clock>((ref) => const SystemClock());

final secureSecretStoreProvider = Provider<SecureSecretStore>((ref) {
  return SecureSecretStore();
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(appDatabaseProvider));
});

final fileSharerProvider = Provider<FileSharer>((ref) {
  return LocalFileSharer();
});

final backupTransportProvider = Provider<BackupTransport>((ref) {
  return LocalShareBackupTransport(fileSharer: ref.watch(fileSharerProvider));
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(appDatabaseProvider));
});

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(ref.watch(appDatabaseProvider));
});

final selectionRepositoryProvider = Provider<SelectionRepository>((ref) {
  return SelectionRepository(ref.watch(appDatabaseProvider));
});

final hpRepositoryProvider = Provider<HpRepository>((ref) {
  return HpRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(settingsRepositoryProvider),
  );
});

final diaryRepositoryProvider = Provider<DiaryRepository>((ref) {
  return DiaryRepository(ref.watch(appDatabaseProvider));
});

final emergencyRepositoryProvider = Provider<EmergencyRepository>((ref) {
  return EmergencyRepository(ref.watch(settingsRepositoryProvider));
});

final catalogDatabaseProvider = Provider<CatalogDatabase>((ref) {
  return CatalogDatabase.instance;
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepository(ref.watch(catalogDatabaseProvider));
});

final catalogGatewayProvider = Provider<CatalogGateway>((ref) {
  return CatalogRetriever(ref.watch(catalogRepositoryProvider));
});
