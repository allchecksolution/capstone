import 'dart:async';
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const pushEnabled = bool.fromEnvironment('ALLCHECK_PUSH_ENABLED', defaultValue: false);
const _backgroundDispatchPortName = 'allcheck.background-dispatch-receipts';

/// Only identifiers go into push data. Fetch actual content after authentication.
class AppAlert {
  const AppAlert({required this.id, required this.type, required this.resourceId,
    required this.role, this.read = false, this.fromBackground = false});
  final String id, type, resourceId, role;
  final bool read;
  final bool fromBackground;
  static AppAlert? parse(Map<String, dynamic> data, {bool fromBackground = false}) {
    final event=data['eventType'];
    if(event=='RECEPTION_ANALYSIS_SUCCEEDED'||event=='RECEPTION_ANALYSIS_FAILED'||event=='DRIVER_APPROVED'||event=='DRIVER_REJECTED'){
      final reception=event.toString().startsWith('RECEPTION_');
      final id=data['eventId'],resource=data[reception?'receptionId':'driverId'];
      if(id is! String || resource is! String || !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id) || !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(resource))return null;
      return AppAlert(id:'$event/$id',type:reception?(event=='RECEPTION_ANALYSIS_SUCCEEDED'?'analysis_completed':'analysis_failed'):'driver_approval',resourceId:resource,role:reception?'admin':'driver');
    }
    if(event=='DISPATCH_OFFER' || event=='FOLLOW_UP_REQUIRED'){
      final offer=event=='DISPATCH_OFFER';
      final resource=data[offer?'offerId':'requestId'];
      if(resource is! String || !(offer?RegExp(r'^offer_[1-9][0-9]*$'):RegExp(r'^req_[1-9][0-9]*$')).hasMatch(resource)) return null;
      return AppAlert(id:'$event/$resource',type:offer?'dispatch_requested':'dispatch_updated',resourceId:resource,role:offer?'driver':'admin',fromBackground:fromBackground);
    }
    final id = data['notificationId'], type = data['type'], resource = data['resourceId'], role = data['role'];
    if ([id, type, resource, role].any((v) => v is! String || v.isEmpty || v.length > 256)) return null;
    const types = {'analysis_completed', 'analysis_failed', 'dispatch_requested',
      'dispatch_updated', 'work_updated', 'chat_received', 'driver_approval', 'dispatch_cancelled'};
    if (!types.contains(type) || !['admin', 'driver'].contains(role)) return null;
    return AppAlert(id: id as String, type: type as String, resourceId: resource as String,
      role: role as String, read: data['read'] == true);
  }
  Map<String, dynamic> toJson() => {'notificationId': id, 'type': type,
    'resourceId': resourceId, 'role': role, 'read': read};
  String get title => switch(type) {
    'analysis_completed' => '분석이 완료되었습니다. 접수 내용을 확인해 주세요.',
    'analysis_failed' => '접수 정보를 직접 확인해 주세요.',
    'dispatch_requested' => '새로운 배차 요청이 도착했습니다.',
    'dispatch_cancelled' => '배차가 취소되었습니다.',
    'dispatch_updated' => '배차 상태가 변경되었습니다.',
    'work_updated' => '작업 상태가 변경되었습니다.',
    'chat_received' => '새 메시지가 도착했습니다.',
    'driver_approval' => '가입 심사 상태가 변경되었습니다.',
    _ => '새 알림이 도착했습니다.',
  };
}

@pragma('vm:entry-point')
Future<void> allcheckBackgroundMessage(RemoteMessage message) async {
  final alert = AppAlert.parse(message.data);
  if (alert != null && alert.type == 'dispatch_requested') {
    // Only the running app's authenticated isolate can acknowledge receipt.
    IsolateNameServer.lookupPortByName(_backgroundDispatchPortName)
        ?.send(alert.resourceId);
  }
}

abstract interface class AppPush {
  Stream<AppAlert> get received;
  Stream<AppAlert> get opened;
  Stream<String> get tokens;
  Future<AppAlert?> start();
  Future<String> requestPermission();
  Future<String?> token();
  Future<void> deleteToken();
  Future<void> dispose();
}

class FirebaseAppPush with WidgetsBindingObserver implements AppPush {
  static const _platform = MethodChannel('allcheck/platform');
  final _received = StreamController<AppAlert>.broadcast();
  final _opened = StreamController<AppAlert>.broadcast();
  final _tokens = StreamController<String>.broadcast();
  final _subscriptions = <StreamSubscription<dynamic>>[];
  ReceivePort? _backgroundDispatchPort;
  bool _ready = false;bool _disposed=false;
  @override Stream<AppAlert> get received => _received.stream;
  @override Stream<AppAlert> get opened => _opened.stream;
  @override Stream<String> get tokens => _tokens.stream;
  void _emit(RemoteMessage m, StreamController<AppAlert> sink) {
    final alert = AppAlert.parse(m.data);
    if (alert != null && !sink.isClosed) sink.add(alert);
  }
  void _listenForBackgroundDispatch() {
    final port = ReceivePort();
    if (!IsolateNameServer.registerPortWithName(
        port.sendPort, _backgroundDispatchPortName)) {
      port.close();
      return;
    }
    _backgroundDispatchPort = port;
    _subscriptions.add(port.listen((offerId) {
      final alert = AppAlert.parse({
        'eventType': 'DISPATCH_OFFER',
        'offerId': offerId,
      }, fromBackground: true);
      if (alert != null && !_received.isClosed) _received.add(alert);
    }));
  }
  Future<AppAlert?> _takeEvent() async {
    if(defaultTargetPlatform!=TargetPlatform.android)return null;
    final data=await _platform.invokeMapMethod<String,dynamic>('takePushEvent');
    return data==null?null:AppAlert.parse(data);
  }

  Future<void> _openPlatformEvent() async {
    try {
      final alert = await _takeEvent();
      if (alert != null && !_opened.isClosed) _opened.add(alert);
    } catch (_) {
      // Startup and resume can still read an unconsumed native intent.
    }
  }

  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if(state==AppLifecycleState.resumed && _ready){
      unawaited(_openPlatformEvent());
    }
  }
  @override Future<AppAlert?> start() async {
    if (!pushEnabled || kIsWeb || ![TargetPlatform.android, TargetPlatform.iOS].contains(defaultTargetPlatform)) return null;
    await Firebase.initializeApp();
    if(_disposed)return null;
    FirebaseMessaging.onBackgroundMessage(allcheckBackgroundMessage);
    await FirebaseMessaging.instance.setAutoInitEnabled(false);
    // Foreground uses the in-app banner, preventing duplicate OS alerts.
    await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(alert: false, badge: false, sound: false);
    if(_disposed)return null;
    _subscriptions.add(FirebaseMessaging.onMessage.listen((m) => _emit(m, _received)));
    if (defaultTargetPlatform == TargetPlatform.android) {
      _listenForBackgroundDispatch();
      _platform.setMethodCallHandler((call) async {
        if (call.method == 'workflowPushAvailable') await _openPlatformEvent();
      });
    }
    _subscriptions.add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _emit(m, _opened)));
    _subscriptions.add(FirebaseMessaging.instance.onTokenRefresh.listen(_tokens.add,onError:(Object _) {}));
    WidgetsBinding.instance.addObserver(this);
    _ready = true;
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    return initial == null ? await _takeEvent() : AppAlert.parse(initial.data);
  }
  @override Future<String> requestPermission() async {
    if (!_ready) return 'unavailable';
    final result = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
    return result.authorizationStatus.name;
  }
  @override Future<String?> token() async {
    if (!_ready) return null;
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    if (![AuthorizationStatus.authorized, AuthorizationStatus.provisional].contains(settings.authorizationStatus)) return null;
    if (defaultTargetPlatform == TargetPlatform.iOS && await FirebaseMessaging.instance.getAPNSToken() == null) return null;
    return FirebaseMessaging.instance.getToken();
  }
  @override Future<void> deleteToken() async { if (_ready) await FirebaseMessaging.instance.deleteToken(); }
  @override Future<void> dispose() async {
    WidgetsBinding.instance.removeObserver(this);
    _disposed=true;
    if (_ready && defaultTargetPlatform == TargetPlatform.android) {
      _platform.setMethodCallHandler(null);
    }
    if (_backgroundDispatchPort != null) {
      IsolateNameServer.removePortNameMapping(_backgroundDispatchPortName);
      _backgroundDispatchPort?.close();
      _backgroundDispatchPort = null;
    }
    for (final subscription in _subscriptions) { await subscription.cancel(); }
    await _received.close(); await _opened.close(); await _tokens.close();
  }
}
