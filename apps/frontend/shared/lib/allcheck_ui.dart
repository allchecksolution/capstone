import 'dart:async';
import 'dart:convert';
import 'dart:io' show WebSocket;
import 'package:crypto/crypto.dart' show sha256;
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker;
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:audioplayers/audioplayers.dart';
import 'src/auth.dart';
import 'src/business_document.dart';
import 'src/registration_date.dart';
import 'src/backend.dart';
import 'src/reception_backend.dart';
import 'src/recording_collection.dart';
import 'src/push.dart';
export 'src/backend.dart';
export 'src/reception_backend.dart';
export 'src/recording_collection.dart';
export 'src/push.dart';
export 'src/auth.dart';
export 'src/business_document.dart';
part 'src/store.dart';
part 'src/domain.dart';
part 'src/shell.dart';
part 'src/admin.dart';
part 'src/admin_accounts.dart';
part 'src/driver.dart';
part 'src/driver_dispatch_criteria.dart';
part 'src/registration_fields.dart';
part 'src/business_ocr.dart';
part 'src/files.dart';
part 'src/integration.dart';
part 'src/receptions.dart';
part 'src/recording_settings.dart';
part 'src/connected_workflow.dart';
part 'src/work_actions.dart';
part 'src/location.dart';
part 'src/startup_logo.dart';
part 'src/theme.dart';
part 'src/components.dart';

enum AppRole { admin, driver }
const developmentAccessEnabled = kDebugMode &&
    bool.fromEnvironment('ALLCHECK_DEV_ACCESS', defaultValue: true);
// Temporary review preview also works in installed release/profile builds.
const temporaryReviewAccessEnabled =
    bool.fromEnvironment('ALLCHECK_TEMP_REVIEW_ACCESS', defaultValue: true);
typedef Json = Map<String, dynamic>;
String text(Json row, String key, [String fallback = '']) => row[key]?.toString() ?? fallback;
List<Json> records(dynamic value) => value is List ? value.cast<Json>() : <Json>[];
List<String> strings(dynamic value) => value is List ? value.map((e) => e.toString()).toList() : <String>[];
String nowIso() => DateTime.now().toUtc().toIso8601String();
bool validOpeningDate(String value){
  if(!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value))return false;
  final date=DateTime.tryParse(value);
  return date!=null&&date.year>0&&date.toIso8601String().substring(0,10)==value;
}
String uid() => '${DateTime.now().microsecondsSinceEpoch}-${math.Random.secure().nextInt(0x7fffffff)}';
Future<void> launchAllcheck(AppRole role, {
  FrontendBackend? backend,
  AppPush? push,
  DriverAuth? driverAuth,
  Future<Json?> Function(KakaoIdentity)? onKakaoAuthenticated,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  const baseUrl=String.fromEnvironment('API_BASE_URL');
  backend??=baseUrl.isEmpty?null:role==AppRole.driver?DriverOnboardingBackend(baseUrl):AdminRestBackend(baseUrl,receptionsFactory:SpringFrontendBackend.withSession);
  push??=pushEnabled?FirebaseAppPush():null;
  if (role == AppRole.driver) KakaoDriverAuth.initialize();
  if(backend!=null){runApp(AllcheckApp(role:role,store:AppStore(role),backend:backend,push:push,driverAuth:driverAuth,onKakaoAuthenticated:onKakaoAuthenticated,showStartupLogo:true));return;}
  final preferences = SharedPreferencesAsync();
  final store = AppStore(role, save: (value) => preferences.setString('allcheck.flutter.${role.name}.v1', value));
  try { final value = await preferences.getString('allcheck.flutter.${role.name}.v1'); if (value != null) store.restore(value); }
  catch (_) { store.startupWarning = '저장 정보를 불러오지 못했습니다. 설정과 저장 공간을 확인해 주세요.'; }
  runApp(AllcheckApp(role: role, store: store, backend: backend, push: push, driverAuth: driverAuth,
    onKakaoAuthenticated: onKakaoAuthenticated, showStartupLogo: true));
}
class AllcheckApp extends StatelessWidget {
  const AllcheckApp({super.key, required this.role, required this.store, this.driverAuth, this.onKakaoAuthenticated, this.backend, this.push, this.businessScanner, this.showStartupLogo = false});
  final BusinessDocumentScanner? businessScanner;
  final AppRole role;
  final AppStore store;
  final FrontendBackend? backend;
  final AppPush? push;
  final DriverAuth? driverAuth;
  final bool showStartupLogo;
  /// Backend adapter: verify the Kakao token, then return the server account.
  /// Null means a new member; a returned account must contain server approval.
  final Future<Json?> Function(KakaoIdentity)? onKakaoAuthenticated;
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: role == AppRole.admin ? '관리자앱' : '기사앱',
    locale: const Locale('ko'),
    supportedLocales: const [Locale('ko'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) =>
        showStartupLogo ? _StartupLogo(child: child!) : child!,
    theme: _allcheckTheme(role),
    home: WorkflowShell(role: role, store: store, backend: backend, push: push, driverAuth: driverAuth, onKakaoAuthenticated: onKakaoAuthenticated, businessScanner: businessScanner),
  );
}
