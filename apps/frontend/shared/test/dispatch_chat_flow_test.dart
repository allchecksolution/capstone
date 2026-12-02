import 'dart:async';
import 'dart:convert';

import 'package:allcheck_ui/allcheck_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> registration(String status) => {
  'driverId': 101,
  'accountStatus': status,
  'version': 2,
  'submittedAt': '2026-11-20T01:00:00Z',
  'rejection': null,
  'profile': {
    'workerName': '테스트 기사',
    'phone': '01000000000',
    'email': 'driver@example.com',
    'residence': '테스트 주소',
    'vehicleNumber': '00가0000',
    'settlementAccount': {
      'bankName': '테스트은행',
      'accountNumber': '1234567890',
      'holderName': '테스트 기사',
    },
    'taxInvoiceEmail': 'tax@example.com',
    'specialties': ['BLOCKAGE'],
    'activityRegions': ['서울 강남구'],
    'equipment': ['내시경 카메라'],
  },
  'business': {
    'businessName': '테스트 설비',
    'businessRegistrationNumber': '1234567890',
    'openedOn': '2020-01-15',
    'representativeName': '테스트 대표',
    'companyPhone': '0200000000',
    'businessType': '서비스',
    'businessItem': '설비',
    'companyAddress': '테스트 사업장',
  },
  'businessVerification': {
    'status': 'VERIFIED',
    'verifiedAt': '2026-11-20T01:00:00Z',
  },
};

http.Response kakaoTokens() => jsonResponse({
  'accessToken': 'driver-token',
  'refreshToken': 'refresh',
  'user': {'accountId': 11, 'userType': 'DRIVER'},
});

http.Response adminTokens() => jsonResponse({
  'accessToken': 'admin-token',
  'refreshToken': 'refresh',
  'user': {'accountId': 1, 'userType': 'ADMIN', 'isBootstrapAdmin': true},
});

Map<String, dynamic> work({String? phone = '010-1234-5678'}) => {
  'workId': 'wrk_1',
  'requestId': 'req_1',
  'driverId': '101',
  'previousWorkId': null,
  'workStatus': 'NOT_STARTED',
  'version': 1,
  'workType': 'BLOCKAGE',
  'symptoms': '싱크대 막힘',
  'address': '서울 강남구 테스트로 1',
  'contactPhone': phone,
  'desiredVisitFrom': '2026-11-28T10:00:00+09:00',
  'desiredVisitTo': '2026-11-28T12:00:00+09:00',
  'notes': '방문 전 연락',
  'assignedAt': '2026-11-27T01:00:00Z',
  'completedAt': null,
  'cancelledAt': null,
  'reportId': null,
  'cancellation': null,
  'events': [],
  'canTransition': true,
  'canSubmitReport': false,
};

class DeviceLogin implements DriverAuth {
  int signOuts = 0;

  @override
  Future<KakaoIdentity?> signIn() async =>
      const KakaoIdentity(userId: 'test', accessToken: 'provider-token');
  @override
  Future<void> signOut() async {
    signOuts++;
  }
}

class WorkPhotoPicker extends ImagePickerPlatform {
  List<XFile> selection = [];
  final limits = <int?>[];

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    limits.add(options.limit);
    return selection;
  }
}

class WithdrawalPush implements AppPush {
  int deletions = 0;

  @override
  Stream<AppAlert> get received => const Stream.empty();
  @override
  Stream<AppAlert> get opened => const Stream.empty();
  @override
  Stream<String> get tokens => const Stream.empty();
  @override
  Future<AppAlert?> start() async => null;
  @override
  Future<String> requestPermission() async => 'authorized';
  @override
  Future<String?> token() async => 'device-token';
  @override
  Future<void> deleteToken() async {
    deletions++;
  }

  @override
  Future<void> dispose() async {}
}

class DispatchReceiptPush extends WithdrawalPush {
  final arrivals = StreamController<AppAlert>.broadcast();

  @override
  Stream<AppAlert> get received => arrivals.stream;

  @override
  Future<void> dispose() => arrivals.close();
}

Future<void> tapText(WidgetTester tester, String text) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(
    tester.element(find.text(text).first),
    alignment: 0.5,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).first);
  await tester.pumpAndSettle();
}

Future<void> signInDriver(
  WidgetTester tester,
  FrontendBackend backend, {
  AppStore? store,
  DriverAuth? auth,
  AppPush? push,
}) async {
  await tester.pumpWidget(
    AllcheckApp(
      role: AppRole.driver,
      store: store ?? AppStore(AppRole.driver),
      backend: backend,
      driverAuth: auth ?? DeviceLogin(),
      push: push,
    ),
  );
  await tapText(tester, '카카오 로그인');
  await tapText(tester, '계속');
}

Future<void> signInAdmin(WidgetTester tester, FrontendBackend backend) async {
  await tester.pumpWidget(
    AllcheckApp(
      role: AppRole.admin,
      store: AppStore(AppRole.admin),
      backend: backend,
    ),
  );
  await tester.enterText(find.byType(TextFormField).at(0), 'admin');
  await tester.enterText(find.byType(TextFormField).at(1), 'test');
  await tester.ensureVisible(find.widgetWithText(FilledButton, '로그인'));
  await tester.tap(find.widgetWithText(FilledButton, '로그인'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('saves the signed-in driver residence through the server', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final requests = <http.Request>[];
    final store = AppStore(AppRole.driver);
    var address = '테스트 주소';
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            final data = registration('ACTIVATED');
            (data['profile'] as Map)['residence'] = address;
            return jsonResponse(data);
          case '/api/v1/drivers/me/availability':
            return jsonResponse({'availability': 'UNAVAILABLE'});
          case '/api/v1/drivers/me/profile/residence':
            requests.add(request);
            address = (jsonDecode(request.body) as Map)['residence'] as String;
            return jsonResponse({'residence': address, 'version': 3});
          default:
            throw StateError(
              'Unexpected request ${request.method} ${request.url.path}',
            );
        }
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend, store: store);
    await tapText(tester, '더보기');
    await tapText(tester, '내 정보 수정');
    final addressField = find.widgetWithText(TextFormField, '거주지 주소 *');
    expect(tester.widget<TextFormField>(addressField).initialValue, '테스트 주소');

    await tester.enterText(addressField, ' ');
    await tapText(tester, '저장');
    expect(find.text('거주지 주소를 입력해 주세요.'), findsOneWidget);
    expect(requests, isEmpty);

    await tester.enterText(addressField, '  서울시 강남구 101동 202호  ');
    await tapText(tester, '저장');
    expect(requests.single.method, 'PUT');
    expect(requests.single.headers['Authorization'], 'Bearer driver-token');
    expect(jsonDecode(requests.single.body), {'residence': '서울시 강남구 101동 202호'});
    expect(store.profile['address'], '서울시 강남구 101동 202호');
    expect(store.account?['version'], 3);
    await tapText(tester, '내 정보 수정');
    expect(
      tester.widget<TextFormField>(addressField).initialValue,
      '서울시 강남구 101동 202호',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('saves dispatch criteria and keeps existing custom regions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final requests = <http.Request>[];
    final store = AppStore(AppRole.driver);
    final profileView = registration('ACTIVATED');
    final profile = profileView['profile'] as Map;
    profile['activityRegions'] = ['서울 강남구', '서울 중구'];
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            return jsonResponse(profileView);
          case '/api/v1/drivers/me/availability':
            return jsonResponse({'availability': 'UNAVAILABLE'});
          case '/api/v1/drivers/me/profile/dispatch-criteria':
            requests.add(request);
            final body = jsonDecode(request.body) as Map;
            if (requests.length == 1) {
              profileView['version'] = 3;
              return jsonResponse({'code': 'VERSION_CONFLICT'}, 409);
            }
            profileView['version'] = 4;
            profile['specialties'] = body['specialties'];
            profile['activityRegions'] = body['activityRegions'];
            return jsonResponse(profileView);
          default:
            throw StateError(
              'Unexpected request ${request.method} ${request.url.path}',
            );
        }
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend, store: store);
    await tapText(tester, '더보기');
    await tapText(tester, '전문 분야 및 활동 지역');

    bool selected(String label) => tester
        .widget<FilterChip>(find.widgetWithText(FilterChip, label))
        .selected;
    Future<void> toggle(String label) async {
      final chip = find.widgetWithText(FilterChip, label);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    expect(selected('서울 중구'), isTrue);
    await toggle('막힘');
    await tapText(tester, '저장');
    expect(find.text('전문 분야는 1~3개를 선택해 주세요.'), findsOneWidget);
    expect(requests, isEmpty);

    await toggle('보일러');
    await tapText(tester, '저장');
    expect(requests.single.method, 'PUT');
    expect(requests.single.headers['Authorization'], 'Bearer driver-token');
    expect(jsonDecode(requests.single.body), {
      'expectedVersion': 2,
      'specialties': ['BOILER'],
      'activityRegions': ['서울 강남구', '서울 중구'],
    });
    expect(selected('보일러'), isTrue);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '저장'))
          .onPressed,
      isNull,
    );

    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await tapText(tester, '최신 정보 불러오기');
    expect(selected('막힘'), isTrue);
    await toggle('보일러');
    await toggle('서울 서초구');
    await tapText(tester, '저장');
    expect(jsonDecode(requests.last.body), {
      'expectedVersion': 3,
      'specialties': ['BLOCKAGE', 'BOILER'],
      'activityRegions': ['서울 강남구', '서울 중구', '서울 서초구'],
    });
    expect(store.profile['specialties'], ['막힘', '보일러']);
    expect(store.profile['regions'], ['서울 강남구', '서울 중구', '서울 서초구']);
    expect(store.account?['version'], 4);
    await tapText(tester, '전문 분야 및 활동 지역');
    expect(selected('보일러'), isTrue);
    expect(selected('서울 서초구'), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'withdraws the driver only after confirmation and clears the session',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = AppStore(AppRole.driver);
      final auth = DeviceLogin();
      final push = WithdrawalPush();
      final requests = <http.Request>[];
      var withdrawn = false;
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          requests.add(request);
          final path = request.url.path;
          if (path.startsWith('/api/v1/push-devices/')) return jsonResponse({});
          if (path == '/api/v1/drivers/me/withdrawal') {
            withdrawn = true;
            return jsonResponse({
              'driverId': 101,
              'accountStatus': 'WITHDRAWN',
              'withdrawnAt': '2026-11-28T01:00:00Z',
            });
          }
          return switch (path) {
            '/api/v1/auth/sessions/kakao' =>
              withdrawn
                  ? jsonResponse({'code': 'ACCOUNT_DISABLED'}, 403)
                  : kakaoTokens(),
            '/api/v1/drivers/me/registration' => jsonResponse(
              registration('ACTIVATED'),
            ),
            '/api/v1/drivers/me/availability' => jsonResponse({
              'availability': 'UNAVAILABLE',
            }),
            _ => throw StateError('Unexpected request ${request.method} $path'),
          };
        }),
      );
      addTearDown(backend.close);
      await signInDriver(tester, backend, store: store, auth: auth, push: push);
      await tapText(tester, '더보기');
      await tapText(tester, '회원 탈퇴');
      await tapText(tester, '회원 탈퇴');
      await tapText(tester, '취소');
      expect(
        requests.where((r) => r.url.path.endsWith('/withdrawal')),
        isEmpty,
      );
      expect(auth.signOuts, 0);

      await tapText(tester, '회원 탈퇴');
      await tapText(tester, '확인');

      final request = requests.singleWhere(
        (r) => r.url.path.endsWith('/withdrawal'),
      );
      expect(request.url.path, '/api/v1/drivers/me/withdrawal');
      expect(request.method, 'POST');
      expect(request.headers['Authorization'], 'Bearer driver-token');
      expect(request.headers['Idempotency-Key'], isNotEmpty);
      expect(jsonDecode(request.body), {
        'expectedVersion': 2,
        'confirmed': true,
      });
      expect(store.account, isNull);
      expect(auth.signOuts, 1);
      expect(push.deletions, 1);
      expect(
        requests
            .where((r) => r.url.path.startsWith('/api/v1/push-devices/'))
            .map((r) => r.method),
        ['PUT'],
      );
      expect(requests.where((r) => r.url.path.endsWith('/logout')), isEmpty);
      expect(find.text('회원 탈퇴가 완료되었습니다.'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsNothing);
      expect(find.text('카카오 로그인'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tapText(tester, '카카오 로그인');
      await tapText(tester, '계속');
      expect(find.textContaining('비활성화된 계정'), findsOneWidget);
      expect(store.account, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'an unfinished server work blocks withdrawal and links to its list',
    (tester) async {
      final store = AppStore(AppRole.driver);
      final auth = DeviceLogin();
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient(
          (request) async => switch (request.url.path) {
            '/api/v1/auth/sessions/kakao' => kakaoTokens(),
            '/api/v1/drivers/me/registration' => jsonResponse(
              registration('ACTIVATED'),
            ),
            '/api/v1/drivers/me/availability' => jsonResponse({
              'availability': 'UNAVAILABLE',
            }),
            '/api/v1/drivers/me/withdrawal' => jsonResponse({
              'code': 'WITHDRAWAL_BLOCKED_ACTIVE_WORK',
            }, 409),
            '/api/v1/drivers/me/works' => jsonResponse({
              'items': [work()],
            }),
            _ => throw StateError('Unexpected request ${request.url.path}'),
          },
        ),
      );
      addTearDown(backend.close);
      await signInDriver(tester, backend, store: store, auth: auth);
      expect(store.jobs, isEmpty);
      await tapText(tester, '더보기');
      await tapText(tester, '회원 탈퇴');
      await tapText(tester, '회원 탈퇴');
      await tapText(tester, '확인');

      expect(find.text('진행 중인 작업이 있어 탈퇴할 수 없습니다.'), findsOneWidget);
      expect(store.account?['status'], '활성');
      expect(auth.signOuts, 0);
      await tapText(tester, '내 작업 확인');
      expect(find.text('서울 강남구 테스트로 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'withdrawal refreshes stale versions and keeps the key on an uncertain retry',
    (tester) async {
      final store = AppStore(AppRole.driver);
      final auth = DeviceLogin();
      final attempts = <http.Request>[];
      var version = 2;
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/auth/sessions/kakao':
              return kakaoTokens();
            case '/api/v1/drivers/me/registration':
              return jsonResponse({
                ...registration('ACTIVATED'),
                'version': version,
              });
            case '/api/v1/drivers/me/availability':
              return jsonResponse({'availability': 'UNAVAILABLE'});
            case '/api/v1/drivers/me/withdrawal':
              attempts.add(request);
              if (attempts.length == 1) {
                version++;
                return jsonResponse({'code': 'VERSION_CONFLICT'}, 409);
              }
              if (attempts.length == 2) {
                throw http.ClientException('connection lost');
              }
              if (attempts.length == 3) {
                return jsonResponse({'code': 'OPERATION_IN_PROGRESS'}, 409);
              }
              return jsonResponse({}, 401);
            case '/api/v1/auth/tokens/refresh':
              return jsonResponse({'code': 'REFRESH_TOKEN_INVALID'}, 401);
            default:
              throw StateError('Unexpected request ${request.url.path}');
          }
        }),
      );
      addTearDown(backend.close);
      await signInDriver(tester, backend, store: store, auth: auth);
      await tapText(tester, '더보기');
      await tapText(tester, '회원 탈퇴');

      for (var attempt = 0; attempt < 4; attempt++) {
        await tapText(tester, '회원 탈퇴');
        await tapText(tester, '확인');
        expect(attempts.length, attempt + 1);
        if (attempt < 3) {
          expect(store.account?['version'], 3);
          expect(auth.signOuts, 0);
        }
        if (attempt == 0) {
          expect(find.text('최신 가입 정보를 확인한 뒤 탈퇴를 다시 확인해 주세요.'), findsOneWidget);
        }
      }

      expect(attempts.map((r) => jsonDecode(r.body)['expectedVersion']), [
        2,
        3,
        3,
        3,
      ]);
      final keys = attempts.map((r) => r.headers['Idempotency-Key']).toList();
      expect(keys.first, isNot(keys[1]));
      expect(keys.skip(1).toSet(), {keys[1]});
      expect(find.text('카카오 로그인'), findsOneWidget);
      expect(find.text('회원 탈퇴가 완료되었습니다.'), findsNothing);
      expect(find.text('인증이 만료되었습니다. 다시 로그인해 주세요.'), findsOneWidget);
      expect(store.account, isNull);
      expect(auth.signOuts, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final fromDetail in [true, false])
    testWidgets(
      'offer acceptance opens assigned work from ${fromDetail ? 'detail' : 'list'}',
      (tester) async {
        final events = <String>[];
        final api = DriverOnboardingBackend(
          'https://api.example.com',
          client: MockClient((request) async {
            final path = request.url.path;
            switch (path) {
              case '/api/v1/auth/sessions/kakao':
                return kakaoTokens();
              case '/api/v1/drivers/me/registration':
                return jsonResponse(registration('ACTIVATED'));
              case '/api/v1/drivers/me/availability':
                return jsonResponse({'availability': 'UNAVAILABLE'});
              case '/api/v1/drivers/me/dispatch-offers':
                return jsonResponse({
                  'items': [
                    {
                      'offerId': 'offer_1',
                      'canRespond': true,
                      'addressArea': '서울 강남구',
                    },
                  ],
                });
              case '/api/v1/dispatch-offers/offer_1':
                return jsonResponse({
                  'offerId': 'offer_1',
                  'canRespond': true,
                  'addressArea': '서울 강남구',
                });
              case '/api/v1/dispatch-offers/offer_1/received':
              case '/api/v1/dispatch-offers/offer_1/viewed':
                expect(request.method, 'POST');
                events.add(path.split('/').last);
                return http.Response('', 204);
              case '/api/v1/dispatch-offers/offer_1/response':
                return jsonResponse({'resourceId': 'work_1'});
              case '/api/v1/works/work_1':
                return jsonResponse(work());
              default:
                throw StateError(path);
            }
          }),
        );
        addTearDown(api.close);
        await signInDriver(tester, api);
        await tapText(tester, '배차 요청 내역');
        if (fromDetail) await tapText(tester, '제안 상세');
        expect(events, fromDetail ? ['received', 'viewed'] : isEmpty);
        await tapText(tester, '수락');
        expect(find.text('010-1234-5678'), findsOneWidget);
        expect(find.text('이동 중 단계로 이동'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

  testWidgets(
    'background dispatch acknowledges receipt without opening the offer',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final push = DispatchReceiptPush();
      final offerCalls = <String>[];
      final api = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          final path = request.url.path;
          if (path.startsWith('/api/v1/dispatch-offers/')) {
            offerCalls.add(path);
            return http.Response('', 204);
          }
          return switch (path) {
            '/api/v1/auth/sessions/kakao' => kakaoTokens(),
            '/api/v1/drivers/me/registration' => jsonResponse(
              registration('ACTIVATED'),
            ),
            '/api/v1/drivers/me/availability' => jsonResponse({
              'availability': 'UNAVAILABLE',
            }),
            _ => jsonResponse({}),
          };
        }),
      );
      addTearDown(api.close);
      await signInDriver(tester, api, push: push);
      final alert = AppAlert.parse({
        'eventType': 'DISPATCH_OFFER',
        'offerId': 'offer_1',
      }, fromBackground: true)!;
      push.arrivals.add(alert);
      push.arrivals.add(alert);
      await tester.pumpAndSettle();
      expect(offerCalls, ['/api/v1/dispatch-offers/offer_1/received']);
      expect(find.text(alert.title), findsNothing);
      expect(find.text('배차 요청 내역'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('admin request shows current work and previous dispatch rounds', (
    tester,
  ) async {
    const address = '서울 강남구 테스트로 1';
    final backend = AdminRestBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/admin':
            return adminTokens();
          case '/api/v1/service-requests':
            return jsonResponse({
              'items': [
                {'requestId': 'req_1', 'address': address},
              ],
            });
          case '/api/v1/service-requests/req_1/dispatch-history':
            return jsonResponse({
              'request': {
                ...work(),
                'requestStatus': 'ACCEPTED',
                'currentWorkId': 'wrk_1',
              },
              'rounds': [
                {'status': 'DELIVERY_FAILED', 'radiusKm': 10},
                {
                  'status': 'ASSIGNED',
                  'radiusKm': 10,
                  'work': {...work(), 'workStatus': 'IN_PROGRESS'},
                },
              ],
              'followUpDecisions': [],
            });
          default:
            throw StateError(request.url.path);
        }
      }),
    );
    addTearDown(backend.close);
    await signInAdmin(tester, backend);
    await tapText(tester, '작업목록');
    await tapText(tester, address);
    expect(find.text('담당 기사 번호'), findsOneWidget);
    expect(find.text('101'), findsOneWidget);
    expect(find.text('작업 중'), findsOneWidget);
    await tapText(tester, '배차 이력');
    expect(find.text('1차 배차'), findsOneWidget);
    expect(find.text('배차 요청을 전달하지 못했어요'), findsOneWidget);
    expect(find.text('2차 배차'), findsOneWidget);
    expect(find.text('배정 완료'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'work photos use only the signed headers and verified IDs in the report',
    () async {
      final calls = <String>[];
      var storageAvailable = false;
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((r) async {
          calls.add('${r.method} ${r.url.path}');
          switch (r.url.path) {
            case '/api/v1/auth/sessions/kakao':
              return kakaoTokens();
            case '/api/v1/drivers/me/registration':
              return jsonResponse(registration('ACTIVATED'));
            case '/api/v1/drivers/me/availability':
              return jsonResponse({'availability': 'UNAVAILABLE'});
            case '/api/v1/works/work_1/photos/upload-requests':
              expect(r.headers['Authorization'], 'Bearer driver-token');
              final body = jsonDecode(r.body);
              expect(body.keys.toSet(), {
                'phase',
                'originalFilename',
                'sizeBytes',
                'contentType',
                'checksum',
              });
              expect(base64Decode(body['checksum']['value']).length, 32);
              if (!storageAvailable) {
                return jsonResponse({'code': 'PHOTO_STORAGE_UNAVAILABLE'}, 503);
              }
              return jsonResponse({
                'workId': 'work_1',
                'phase': 'BEFORE',
                'photoFileId': 'photo_1',
                'uploadUrl': 'https://storage.example/image',
                'method': 'PUT',
                'requiredHeaders': {
                  'Content-Type': ['image/jpeg'],
                },
              });
            case '/image':
              expect(r.headers.containsKey('Authorization'), false);
              expect(r.bodyBytes, [255, 216, 255]);
              return http.Response('', 200);
            case '/api/v1/works/work_1/photos/photo_1/completion':
              expect(r.body, isEmpty);
              return jsonResponse({'resourceId': 'photo_1'});
            case '/api/v1/works/work_1/reports':
              expect(jsonDecode(r.body)['beforePhotoIds'], [
                'photo_1',
                'photo_2',
                'photo_3',
              ]);
              expect(jsonDecode(r.body)['totalCost'], 1000);
              expect(r.headers['Idempotency-Key'], 'submit');
              return jsonResponse({'resourceId': 'report_1'});
            default:
              throw StateError(r.url.path);
          }
        }),
      );
      addTearDown(backend.close);
      await backend.call('auth/kakao', {'accessToken': 'kakao'});
      final photoRequest = <String, dynamic>{
        'workId': 'work_1',
        'requestId': 'reserve',
        'bytes': [255, 216, 255],
        'contentType': 'image/jpeg',
        'phase': 'BEFORE',
        'filename': 'before.jpg',
      };
      await expectLater(
        backend.call('work/photo', photoRequest),
        throwsA(
          isA<ServiceFailure>().having(
            (error) => error.message,
            'message',
            '작업 사진 저장소에 연결할 수 없습니다. 잠시 후 보고서 제출을 다시 시도해 주세요.',
          ),
        ),
      );
      storageAvailable = true;
      final photo = await backend.call('work/photo', photoRequest);
      await backend.call('work/submit', {
        'workId': 'work_1',
        'requestId': 'submit',
        'body': {
          'expectedVersion': 4,
          'diagnosis': '진단',
          'workDescription': '작업',
          'totalCost': 1000,
          'beforePhotoIds': [photo['photoFileId'], 'photo_2', 'photo_3'],
          'afterPhotoIds': ['photo_4', 'photo_5', 'photo_6'],
        },
      });
      expect(calls.sublist(calls.length - 4), [
        'POST /api/v1/works/work_1/photos/upload-requests',
        'PUT /image',
        'POST /api/v1/works/work_1/photos/photo_1/completion',
        'POST /api/v1/works/work_1/reports',
      ]);
    },
  );
  test(
    'push registration and logout share an installation, not a token in the URL',
    () async {
      final methods = <String>[];
      final api = AdminRestBackend(
        'https://api.example.com',
        client: MockClient((r) async {
          methods.add(r.method);
          expect(r.url.path, '/api/v1/push-devices/test-install');
          if (r.method == 'PUT')
            expect(jsonDecode(r.body), {
              'platform': 'ANDROID',
              'pushToken': 'token',
            });
          else
            expect(r.body, isEmpty);
          return http.Response('', 204);
        }),
      );
      addTearDown(api.close);
      await api.call('devices/register', {
        'installationId': 'test-install',
        'platform': 'android',
        'token': 'token',
      });
      await api.call('devices/unregister', {'installationId': 'test-install'});
      expect(methods, ['PUT', 'DELETE']);
      expect(
        AppAlert.parse({
          'eventType': 'DISPATCH_OFFER',
          'offerId': 'offer_9',
          'requestId': 'req_3',
        })?.role,
        'driver',
      );
      expect(
        AppAlert.parse({
          'eventType': 'DRIVER_APPROVED',
          'eventId': '7',
          'driverId': '9',
        })?.type,
        'driver_approval',
      );
    },
  );
  group('approved driver becomes dispatchable', () {
    test('availability and location use the dispatch contracts', () async {
      var ready = false;
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/auth/sessions/kakao':
              return kakaoTokens();
            case '/api/v1/drivers/me/registration':
              return jsonResponse(registration('ACTIVATED'));
            case '/api/v1/drivers/me/availability':
              if (request.method == 'PATCH') {
                expect(jsonDecode(request.body), {'availability': 'READY'});
                ready = true;
              } else {
                expect(request.method, 'GET');
              }
              return jsonResponse({
                'availability': ready ? 'READY' : 'UNAVAILABLE',
                'accountStatus': 'ACTIVATED',
                'updatedAt': '2026-11-27T01:00:00Z',
              });
            case '/api/v1/drivers/me/location':
              expect(request.method, 'PUT');
              expect(jsonDecode(request.body), {
                'latitude': 37.5,
                'longitude': 127.0,
                'accuracyMeters': 12.0,
                'measuredAt': '2026-11-27T01:00:00.000Z',
              });
              return jsonResponse({
                'locationUsability': 'VALID',
                'lastUpdatedAt': '2026-11-27T01:00:00Z',
                'issue': null,
              });
          }
          throw StateError('Unexpected ${request.method} ${request.url}');
        }),
      );
      addTearDown(backend.close);
      final login = await backend.call('auth/kakao', {'accessToken': 'kakao'});
      expect(login['state']['availability'], '휴식');
      final changed = await backend.call('drivers/availability', {
        'availability': '대기',
        'requestId': 'not-sent',
      });
      expect(changed['state']['availability'], '대기');
      await backend.call('drivers/location', {
        'latitude': 37.5,
        'longitude': 127.0,
        'accuracy': 12.0,
        'recordedAt': '2026-11-27T10:00:00+09:00',
      });
      // A periodic state refresh keeps the server-owned availability/location.
      final refreshed = await backend.call('workflow/state');
      expect(refreshed['state']['availability'], '대기');
      expect(refreshed['state']['location'], startsWith('갱신됨'));
    });

    test('a pending driver does not query dispatch availability', () async {
      final paths = <String>[];
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path.endsWith('/sessions/kakao'))
            return kakaoTokens();
          return jsonResponse(registration('PENDING_APPROVAL'));
        }),
      );
      addTearDown(backend.close);
      await backend.call('auth/kakao', {'accessToken': 'kakao'});
      expect(paths, isNot(contains('/api/v1/drivers/me/availability')));
    });

    testWidgets('approved home shows availability and location controls', (
      tester,
    ) async {
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/sessions/kakao'))
            return kakaoTokens();
          if (request.url.path.endsWith('/me/availability')) {
            return jsonResponse({
              'availability': 'UNAVAILABLE',
              'accountStatus': 'ACTIVATED',
              'updatedAt': '2026-11-27T01:00:00Z',
            });
          }
          return jsonResponse(registration('ACTIVATED'));
        }),
      );
      addTearDown(backend.close);
      await signInDriver(tester, backend);
      expect(find.text('테스트 기사님, 안녕하세요'), findsOneWidget);
      expect(find.text('작업 가능 상태'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '대기'), findsOneWidget);
      expect(find.text('현재 위치'), findsOneWidget);
      expect(find.text('대기 중 위치 갱신 켜기'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets('accepted work opens a detail with contact and visit window', (
    tester,
  ) async {
    final paths = <String>[];
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        paths.add(request.url.path);
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/availability':
            return jsonResponse({
              'availability': 'UNAVAILABLE',
              'accountStatus': 'ACTIVATED',
              'updatedAt': '2026-11-27T01:00:00Z',
            });
          case '/api/v1/drivers/me/works':
            return jsonResponse({
              'items': [work()],
              'page': 1,
              'size': 20,
              'hasNext': false,
            });
          case '/api/v1/works/wrk_1':
            return jsonResponse(work());
          case '/api/v1/works/wrk_1/transitions':
            expect(jsonDecode(request.body), {
              'expectedVersion': 1,
              'targetStatus': 'EN_ROUTE',
            });
            expect(request.headers['Idempotency-Key'], isNotEmpty);
            return jsonResponse({'status': 'EN_ROUTE'});
        }
        return jsonResponse(registration('ACTIVATED'));
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend);
    await tapText(tester, '내 작업');
    expect(find.text('서울 강남구 테스트로 1'), findsOneWidget);
    await tapText(tester, '서울 강남구 테스트로 1');
    expect(paths, contains('/api/v1/works/wrk_1'));
    expect(find.text('010-1234-5678'), findsOneWidget);
    expect(find.text('2026-11-28 10:00 ~ 12:00'), findsOneWidget);
    expect(find.text('방문 전 연락'), findsOneWidget);
    expect(find.byTooltip('연락처 복사'), findsOneWidget);
    await tapText(tester, '이동 중 단계로 이동');
    expect(paths, contains('/api/v1/works/wrk_1/transitions'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('arrival requires two photos and carries them into the report', (
    tester,
  ) async {
    final originalPicker = ImagePickerPlatform.instance;
    final picker = WorkPhotoPicker();
    ImagePickerPlatform.instance = picker;
    addTearDown(() => ImagePickerPlatform.instance = originalPicker);
    XFile photo(String name) =>
        XFile.fromData(Uint8List.fromList([255, 216, 255]), path: name);
    final detail = {...work(), 'workStatus': 'ARRIVED', 'version': 3};
    var transitions = 0;
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            return jsonResponse(registration('ACTIVATED'));
          case '/api/v1/drivers/me/availability':
            return jsonResponse({'availability': 'UNAVAILABLE'});
          case '/api/v1/drivers/me/works':
            return jsonResponse({'items': [detail]});
          case '/api/v1/works/wrk_1':
            return jsonResponse(detail);
          case '/api/v1/works/wrk_1/transitions':
            transitions++;
            expect(jsonDecode(request.body), {
              'expectedVersion': 3,
              'targetStatus': 'IN_PROGRESS',
            });
            detail.addAll({
              'workStatus': 'IN_PROGRESS',
              'version': 4,
              'canSubmitReport': true,
            });
            return jsonResponse({'status': 'IN_PROGRESS', 'version': 4});
          default:
            throw StateError(request.url.path);
        }
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend);
    await tapText(tester, '내 작업');
    const address = '서울 강남구 테스트로 1';
    await tapText(tester, address);
    const buttonText = '작업 중 단계로 이동';
    final button = find.widgetWithText(FilledButton, buttonText);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    picker.selection = [photo('arrival-1.jpg')];
    await tapText(tester, '작업 전 사진 여러 장 선택 (0/5)');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);

    picker.selection = [photo('arrival-2.jpg')];
    await tapText(tester, '작업 전 사진 여러 장 선택 (1/5)');
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    final remove = find.descendant(
      of: find.widgetWithText(ListTile, 'arrival-2.jpg'),
      matching: find.byTooltip('사진 제외'),
    );
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(transitions, 0);

    await tapText(tester, '작업 전 사진 여러 장 선택 (1/5)');
    await tester.tap(find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.chevron_left),
    ));
    await tester.pumpAndSettle();
    await tapText(tester, address);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await tapText(tester, buttonText);

    expect(transitions, 1);
    expect(find.text('작업 전 사진 여러 장 선택 (2/5)'), findsOneWidget);
    expect(find.text('arrival-1.jpg'), findsOneWidget);
    expect(find.text('arrival-2.jpg'), findsOneWidget);
    expect(find.text('작업 후 사진 여러 장 선택 (0/5)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'revisit must be opened and sends the entered reason and work version',
    (tester) async {
      final detail = {
        ...work(),
        'workStatus': 'IN_PROGRESS',
        'version': 4,
        'canSubmitReport': true,
      };
      var updates = 0;
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/auth/sessions/kakao':
              return kakaoTokens();
            case '/api/v1/drivers/me/registration':
              return jsonResponse(registration('ACTIVATED'));
            case '/api/v1/drivers/me/availability':
              return jsonResponse({'availability': 'UNAVAILABLE'});
            case '/api/v1/drivers/me/works':
              return jsonResponse({
                'items': [detail],
              });
            case '/api/v1/works/wrk_1':
              return jsonResponse(detail);
            case '/api/v1/works/wrk_1/transitions':
              expect(jsonDecode(request.body), {
                'expectedVersion': 4,
                'targetStatus': 'REVISIT_REQUIRED',
                'reason': '부품이 필요함',
              });
              detail.addAll({
                'workStatus': 'REVISIT_REQUIRED',
                'version': 5,
                'canSubmitReport': false,
                'events': [
                  {
                    'status': 'REVISIT_REQUIRED',
                    'reason': '부품이 필요함',
                    'plannedRevisitAt': '2026-12-01T01:00:00Z',
                  },
                ],
              });
              return jsonResponse({'status': 'REVISIT_REQUIRED', 'version': 5});
            case '/api/v1/works/wrk_1/revisit-plan':
              updates++;
              expect(jsonDecode(request.body), {
                'expectedVersion': 5,
                'plannedRevisitAt': null,
              });
              expect(request.headers['Idempotency-Key'], isNotEmpty);
              return jsonResponse({'status': 'REVISIT_REQUIRED', 'version': 6});
            default:
              throw StateError(request.url.path);
          }
        }),
      );
      addTearDown(backend.close);
      await signInDriver(tester, backend);
      await tapText(tester, '내 작업');
      await tapText(tester, '서울 강남구 테스트로 1');
      final revisit = find.text('재방문 필요 (선택)');
      final report = find.text('보고서 제출 · 작업 완료 단계로 이동');
      expect(
        tester.getTopLeft(revisit).dy,
        greaterThan(tester.getTopLeft(report).dy),
      );
      expect(find.text('재방문 사유'), findsNothing);
      final transition = find.widgetWithText(OutlinedButton, '재방문 필요 단계로 이동');
      expect(transition, findsNothing);
      await tapText(tester, '재방문 필요 (선택)');
      expect(tester.widget<OutlinedButton>(transition).onPressed, isNull);
      final reason = find.widgetWithText(TextField, '재방문 사유');
      await tester.ensureVisible(reason);
      await tester.enterText(reason, '부품이 필요함');
      await tapText(tester, '재방문 필요 단계로 이동');
      expect(find.text('부품이 필요함'), findsOneWidget);
      expect(find.text('이동 중 단계로 이동'), findsOneWidget);
      await tapText(tester, '재방문 일정 미정으로 변경');
      expect(updates, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'report submission uploads only retained photos and retries unfinished uploads',
    (tester) async {
      final originalPicker = ImagePickerPlatform.instance;
      final picker = WorkPhotoPicker();
      ImagePickerPlatform.instance = picker;
      addTearDown(() => ImagePickerPlatform.instance = originalPicker);
      XFile photo(String filename) =>
          XFile.fromData(Uint8List.fromList([255, 216, 255]), path: filename);
      final detail = {
        ...work(),
        'workStatus': 'IN_PROGRESS',
        'version': 4,
        'canSubmitReport': true,
      };
      final reservations = <String, List<String>>{};
      final uploaded = <String>[];
      final reports = <Map<String, dynamic>>[];
      final backend = DriverOnboardingBackend(
        'https://api.example.com',
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/api/v1/auth/sessions/kakao':
              return kakaoTokens();
            case '/api/v1/drivers/me/availability':
              return jsonResponse({
                'availability': 'UNAVAILABLE',
                'accountStatus': 'ACTIVATED',
              });
            case '/api/v1/drivers/me/works':
              return jsonResponse({
                'items': [detail],
              });
            case '/api/v1/works/wrk_1':
              return jsonResponse(
                reports.isEmpty
                    ? detail
                    : {
                        ...detail,
                        'workStatus': 'WORK_DONE',
                        'canTransition': false,
                        'canSubmitReport': false,
                      },
              );
            case '/api/v1/works/wrk_1/photos/upload-requests':
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              final name = body['originalFilename'] as String;
              final id = name.replaceFirst('.jpg', '');
              final keys = reservations.putIfAbsent(id, () => []);
              keys.add(request.headers['Idempotency-Key']!);
              if (id == 'after-3' && keys.length == 1) {
                return jsonResponse({'code': 'PHOTO_STORAGE_UNAVAILABLE'}, 503);
              }
              return jsonResponse({
                'workId': 'wrk_1',
                'phase': body['phase'],
                'photoFileId': id,
                'uploadUrl': 'https://storage.example/$id',
                'method': 'PUT',
                'requiredHeaders': {
                  'Content-Type': ['image/jpeg'],
                },
              });
            case '/api/v1/works/wrk_1/reports':
              reports.add(jsonDecode(request.body) as Map<String, dynamic>);
              return jsonResponse({'resourceId': 'report_1'});
          }
          if (request.url.host == 'storage.example') {
            expect(request.method, 'PUT');
            return http.Response('', 200);
          }
          if (request.url.path.endsWith('/completion')) {
            final id = request.url.pathSegments[5];
            uploaded.add(id);
            return jsonResponse({'resourceId': id});
          }
          return jsonResponse(registration('ACTIVATED'));
        }),
      );
      addTearDown(backend.close);

      await signInDriver(tester, backend);
      await tapText(tester, '내 작업');
      await tapText(tester, '서울 강남구 테스트로 1');
      picker.selection = [
        photo('wrong.jpg'),
        photo('before-1.jpg'),
        photo('before-2.jpg'),
      ];
      await tapText(tester, '작업 전 사진 여러 장 선택 (0/5)');
      expect(find.text('작업 전 사진 여러 장 선택 (3/5)'), findsOneWidget);
      final remove = find.descendant(
        of: find.widgetWithText(ListTile, 'wrong.jpg'),
        matching: find.byTooltip('사진 제외'),
      );
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.text('wrong.jpg'), findsNothing);
      expect(find.text('작업 전 사진 여러 장 선택 (2/5)'), findsOneWidget);
      picker.selection = [photo('after-1.jpg'), photo('after-2.jpg')];
      await tapText(tester, '작업 후 사진 여러 장 선택 (0/5)');
      expect(find.text('작업 후 사진 여러 장 선택 (2/5)'), findsOneWidget);
      expect(picker.limits, [5, 5]);
      expect(reservations, isEmpty);
      expect(reports, isEmpty);

      const submit = '보고서 제출 · 작업 완료 단계로 이동';
      await tapText(tester, submit);
      expect(
        find.text('작업 내용, 진단 결과, 원 단위 비용을 입력해 주세요.'),
        findsOneWidget,
      );
      expect(reservations, isEmpty);
      for (final entry in {
        '작업 내용': '테스트 작업',
        '진단 결과': '테스트 진단',
        '작업 비용(원)': '1000',
      }.entries) {
        final field = find.widgetWithText(TextField, entry.key);
        await tester.ensureVisible(field);
        await tester.enterText(field, entry.value);
      }
      await tapText(tester, submit);
      expect(
        find.text('작업 전 사진 2~5장과 작업 후 사진 3~5장을 첨부해 주세요.'),
        findsOneWidget,
      );
      expect(reservations, isEmpty);
      expect(reports, isEmpty);

      picker.selection = [photo('after-3.jpg')];
      await tapText(tester, '작업 후 사진 여러 장 선택 (2/5)');
      await tapText(tester, submit);
      expect(uploaded, [
        'before-1',
        'before-2',
        'after-1',
        'after-2',
      ]);
      expect(reports, isEmpty);
      expect(find.text('작업 후 사진 여러 장 선택 (3/5)'), findsOneWidget);
      await tapText(tester, submit);
      expect(uploaded, [
        'before-1',
        'before-2',
        'after-1',
        'after-2',
        'after-3',
      ]);
      expect(reservations.keys, orderedEquals(uploaded));
      expect(reservations['after-3'], hasLength(2));
      expect(reservations['after-3']!.toSet(), hasLength(1));
      expect(reports, [
        {
          'expectedVersion': 4,
          'workDescription': '테스트 작업',
          'diagnosis': '테스트 진단',
          'totalCost': 1000,
          'beforePhotoIds': ['before-1', 'before-2'],
          'afterPhotoIds': ['after-1', 'after-2', 'after-3'],
        },
      ]);
      expect(find.text('작업 완료'), findsOneWidget);
      expect(find.text(submit), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('driver settlement total follows the selected month', (
    tester,
  ) async {
    final months = <String>[];
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            return jsonResponse(registration('ACTIVATED'));
          case '/api/v1/drivers/me/availability':
            return jsonResponse({'availability': 'UNAVAILABLE'});
          case '/api/v1/drivers/me/work-statistics':
            months.add(request.url.queryParameters['month']!);
            return jsonResponse({
              'settlementTotalKrw': months.length == 1 ? '1250000' : '0',
            });
          default:
            throw StateError(request.url.path);
        }
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend);
    await tapText(tester, '나의 작업 통계');
    expect(find.text('월별 정산금 합계'), findsOneWidget);
    expect(find.text('1,250,000원'), findsOneWidget);
    final current = DateTime.parse('${months.single}-01');
    final previous = DateTime(current.year, current.month - 1);
    await tester.tap(find.byTooltip('이전 달'));
    await tester.pumpAndSettle();
    expect(months.last, previous.toIso8601String().substring(0, 7));
    expect(find.text('0원'), findsOneWidget);
    expect(find.text('1,250,000원'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('admin navigation shows page titles and reloads the work list', (
    tester,
  ) async {
    var requestLoads = 0;
    final backend = AdminRestBackend(
      'https://api.example.com',
      receptionsFactory: SpringFrontendBackend.withSession,
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/admin':
            return adminTokens();
          case '/api/v1/work-statistics':
            return jsonResponse({
              'metrics': {
                'totalRequests': 1,
                'openRequests': 1,
                'completedRequests': 0,
                'cancelledRequests': 0,
                'totalCostKrw': 0,
              },
            });
          case '/api/v1/service-requests':
            requestLoads++;
            return jsonResponse({
              'items': [
                {
                  'requestId': 'req_1',
                  'address': '서울 강남구 테스트로 1',
                  'symptoms': '싱크대 막힘',
                  'requestStatus': 'COMPLETED',
                },
              ],
              'page': 1,
              'size': 20,
              'hasNext': false,
            });
          case '/api/v1/drivers':
            return jsonResponse({
              'items': [],
              'page': {'totalPages': 0},
            });
        }
        if (request.url.path.endsWith('/accounts/me')) {
          return jsonResponse({'accountId': 1, 'userType': 'ADMIN'});
        }
        throw StateError('Unexpected ${request.method} ${request.url}');
      }),
    );
    addTearDown(backend.close);
    await signInAdmin(tester, backend);
    final appBar = find.byType(AppBar);
    expect(
      find.descendant(of: appBar, matching: find.text('홈')),
      findsOneWidget,
    );
    await tapText(tester, '최근 30일 작업 통계');
    expect(
      find.descendant(of: appBar, matching: find.text('작업 통계')),
      findsOneWidget,
    );
    expect(find.text('최근 30일 작업 통계 · 한국시간'), findsOneWidget);
    await tester.tap(find.text('작업목록').last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: appBar, matching: find.text('작업목록')),
      findsOneWidget,
    );
    expect(find.text('서울 강남구 테스트로 1'), findsOneWidget);
    expect(find.text('완료'), findsOneWidget);
    expect(find.text('조회 결과가 없습니다.'), findsNothing);
    expect(requestLoads, 1);
    await tester.tap(find.byTooltip('새로고침'));
    await tester.pumpAndSettle();
    expect(requestLoads, 2);
    final homeTab = find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('홈'),
    );
    await tester.tap(homeTab);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: appBar, matching: find.text('홈')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('report history shows who changed the cost and when', (
    tester,
  ) async {
    const original = {
      'workDescription': '테스트 작업',
      'diagnosis': '테스트 진단',
      'totalCost': 1000,
    };
    final latest = {...original, 'totalCost': 1200};
    final backend = AdminRestBackend(
      'https://api.example.com',
      receptionsFactory: SpringFrontendBackend.withSession,
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/admin':
            return adminTokens();
          case '/api/v1/auth/accounts/me':
            return jsonResponse({'accountId': 1, 'userType': 'ADMIN'});
          case '/api/v1/reports':
            return jsonResponse({
              'items': [
                {'reportId': 'report_1', 'workId': 'work_2'},
              ],
            });
          case '/api/v1/reports/report_1':
            return jsonResponse({
              'reportId': 'report_1',
              'workId': 'work_2',
              'original': original,
              'latest': latest,
              'revisions': [
                {
                  'version': 2,
                  'adminId': '41',
                  'revisedAt': '2026-11-29T07:28:00Z',
                  'reason': '비용 확인',
                  'before': original,
                  'after': latest,
                },
              ],
            });
        }
        throw StateError('Unexpected \${request.method} \${request.url}');
      }),
    );
    addTearDown(backend.close);
    await signInAdmin(tester, backend);
    await tapText(tester, '더보기');
    await tapText(tester, '작업 보고서');
    await tapText(tester, 'work_2');
    expect(find.text('1200'), findsOneWidget);
    await tapText(tester, '원본 및 수정 이력');
    expect(find.text('최초 제출 원본'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    expect(find.text('수정자 ID'), findsOneWidget);
    expect(find.text('41'), findsOneWidget);
    expect(find.text('수정 시각(한국시간)'), findsOneWidget);
    expect(find.text('2026-11-29 16:28'), findsOneWidget);
    expect(find.text('비용 확인'), findsOneWidget);
    expect(find.text('수정 전 1000\n수정 후 1200'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('chat keeps position when loading older pages', (tester) async {
    final reads = <Object?>[];
    final afterCursors = <String>[];
    final beforeCursors = <String>[];
    final olderPage = Completer<http.Response>();
    var newMessages = false;

    ApiData message(int id, String body) => {
      'messageId': 'msg_$id',
      'driverId': 101,
      'sender': 'DRIVER',
      'body': body,
      'sentAt': '2026-11-27T01:01:00Z',
      'readAt': null,
    };
    http.Response messages(List<ApiData> items, {String? next}) =>
        jsonResponse({'items': items, 'nextCursor': next, 'readOnly': false});
    final summary = {...registration('ACTIVATED'), 'workerName': '테스트 기사'}
      ..remove('profile')
      ..remove('business');
    final backend = AdminRestBackend(
      'https://api.example.com',
      receptionsFactory: SpringFrontendBackend.withSession,
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/admin':
            return adminTokens();
          case '/api/v1/drivers':
            return jsonResponse({
              'items': [summary],
              'page': {
                'page': 1,
                'size': 20,
                'totalElements': 1,
                'totalPages': 1,
              },
            });
          case '/api/v1/drivers/101':
            return jsonResponse(registration('ACTIVATED'));
          case '/api/v1/chat-rooms/101/messages':
            final query = request.url.queryParameters;
            if (query['before'] case final String cursor) {
              beforeCursors.add(cursor);
              return switch (cursor) {
                'msg_6' => olderPage.future,
                'msg_3'
                    when beforeCursors.where((id) => id == cursor).length ==
                        1 =>
                  http.Response('', 503),
                'msg_3' => messages([
                  message(2, '이전 메시지 2'),
                  message(1, '첫 메시지'),
                ]),
                _ => throw StateError('Unexpected cursor $cursor'),
              };
            }
            if (query['after'] case final String cursor) {
              afterCursors.add(cursor);
              if (!newMessages) return messages([]);
              return switch (cursor) {
                'msg_20' => messages([message(21, '첫 누락 메시지')], next: 'msg_21'),
                'msg_21' => messages([
                  message(21, '첫 누락 메시지'),
                  {
                    ...message(22, '최신 메시지'),
                    'sender': 'ADMIN',
                    'sentAt': '2026-11-27T15:05:30Z',
                  },
                ]),
                'msg_22' => messages([]),
                _ => throw StateError('Unexpected cursor $cursor'),
              };
            }
            return messages([
              message(20, '도착 예정입니다'),
              for (var id = 19; id >= 6; id--) message(id, '메시지 $id'),
            ], next: 'msg_6');
          case '/api/v1/chat-rooms/101/read':
            expectSync(request.method, 'PUT');
            final read = jsonDecode(request.body) as ApiData;
            reads.add(read);
            return jsonResponse({
              'lastReadMessageId': read['lastReadMessageId'],
              'readAt': '2026-11-27T01:02:00Z',
            });
        }
        if (request.url.path.endsWith('/accounts/me')) {
          return jsonResponse({'accountId': 1, 'userType': 'ADMIN'});
        }
        throw StateError('Unexpected ${request.method} ${request.url}');
      }),
    );
    addTearDown(backend.close);
    await signInAdmin(tester, backend);
    await tapText(tester, '기사 가입 심사');
    await tapText(tester, '테스트 기사');
    await tapText(tester, '기사와 대화하기');
    expect(find.text('도착 예정입니다'), findsOneWidget);
    expect(find.text('기사 문의'), findsOneWidget);
    expect(find.text('새로고침'), findsNothing);
    expect(find.text('이전 대화'), findsNothing);
    expect(reads, [
      {'lastReadMessageId': 'msg_20'},
    ]);
    expect(beforeCursors, isEmpty);

    final list = find.byType(ListView);
    final position = tester.widget<ListView>(list).controller!.position;
    position.jumpTo(position.maxScrollExtent - 20);
    await tester.pump();
    expect(beforeCursors, ['msg_6']);
    final anchor = find.text('메시지 7');
    final visiblePosition = tester.getCenter(anchor);
    olderPage.complete(
      messages([
        message(6, '메시지 6'),
        for (var id = 5; id >= 3; id--) message(id, '이전 메시지 $id'),
      ], next: 'msg_3'),
    );
    await tester.pumpAndSettle();
    expect(tester.getCenter(anchor), visiblePosition);

    await tester.drag(list, const Offset(0, 350));
    await tester.pumpAndSettle();
    expect(beforeCursors, ['msg_6', 'msg_3']);
    expect(find.text('이전 메시지 3'), findsOneWidget);
    expect(find.text('메시지 6'), findsOneWidget);
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tapText(tester, '이전 메시지 다시 불러오기');
    expect(beforeCursors, ['msg_6', 'msg_3', 'msg_3']);
    await tester.drag(list, const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(find.text('첫 메시지'), findsOneWidget);
    expect(find.text('메시지 6'), findsOneWidget);
    expect(
      tester.getCenter(find.text('첫 메시지')).dy,
      lessThan(tester.getCenter(find.text('메시지 6')).dy),
    );
    expect(beforeCursors, ['msg_6', 'msg_3', 'msg_3']);

    final old = find.text('첫 메시지');
    final oldPosition = tester.getCenter(old);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    newMessages = true;
    afterCursors.clear();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(afterCursors, ['msg_20', 'msg_21']);
    expect(tester.getCenter(old), oldPosition);
    expect(find.text('최신 메시지'), findsNothing);
    expect(reads, [
      {'lastReadMessageId': 'msg_20'},
    ]);

    position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('최신 메시지'), findsOneWidget);
    expect(find.text('첫 누락 메시지'), findsOneWidget);
    expect(find.text('도착 예정입니다'), findsOneWidget);
    final first = tester.getCenter(find.text('도착 예정입니다'));
    final recovered = tester.getCenter(find.text('첫 누락 메시지'));
    final latest = tester.getCenter(find.text('최신 메시지'));
    expect(first.dy, lessThan(recovered.dy));
    expect(recovered.dy, lessThan(latest.dy));
    expect(first.dx, lessThan(latest.dx));
    expect(find.text('00:05'), findsOneWidget);
    expect(find.textContaining('2026-11-27T'), findsNothing);
    expect(reads.last, {'lastReadMessageId': 'msg_22'});
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('driver chat aligns own messages right and displays Seoul time', (
    tester,
  ) async {
    final messages = [
      {
        'messageId': 'msg_2',
        'sender': 'DRIVER',
        'body': '기사 메시지',
        'sentAt': '2026-11-28T00:09:30+09:00',
      },
      {
        'messageId': 'msg_1',
        'sender': 'ADMIN',
        'body': '관리자 메시지',
        'sentAt': '2026-11-27T14:55:30Z',
      },
    ];
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            return jsonResponse(registration('ACTIVATED'));
          case '/api/v1/drivers/me/availability':
            return jsonResponse({'availability': 'UNAVAILABLE'});
          case '/api/v1/drivers/me/chat/messages':
            return jsonResponse({
              'items': request.url.queryParameters.containsKey('after')
                  ? []
                  : messages,
              'readOnly': false,
            });
          case '/api/v1/drivers/me/chat/read':
            expect(jsonDecode(request.body), {'lastReadMessageId': 'msg_2'});
            return jsonResponse({'lastReadMessageId': 'msg_2'});
        }
        throw StateError('Unexpected ${request.method} ${request.url}');
      }),
    );
    addTearDown(backend.close);
    await signInDriver(tester, backend);
    await tapText(tester, '문의');

    final incoming = tester.getCenter(find.text('관리자 메시지'));
    final outgoing = tester.getCenter(find.text('기사 메시지'));
    expect(incoming.dy, lessThan(outgoing.dy));
    expect(incoming.dx, lessThan(outgoing.dx));
    expect(find.text('23:55'), findsOneWidget);
    expect(find.text('00:09'), findsOneWidget);
    expect(find.textContaining('2026-'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('stationary Android driver reports new positions while ready', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final now = DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().millisecondsSinceEpoch,
      isUtc: true,
    );
    final initial = now.subtract(const Duration(seconds: 20));
    final update = now.subtract(const Duration(seconds: 10));
    Map<String, Object> position(DateTime measuredAt) => {
      'latitude': 37.5,
      'longitude': 127.0,
      'accuracy': 10.0,
      'timestamp': measuredAt.millisecondsSinceEpoch,
    };
    for (final channel in const [
      MethodChannel('flutter.baseflow.com/geolocator'),
      MethodChannel('flutter.baseflow.com/geolocator_android'),
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        return switch (call.method) {
          'isLocationServiceEnabled' => true,
          'checkPermission' => 2,
          'getCurrentPosition' => position(initial),
          _ => throw StateError('Unexpected location method ${call.method}'),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    MockStreamHandlerEventSink? events;
    var cancelled = false;
    for (final channel in const [
      EventChannel('flutter.baseflow.com/geolocator_updates'),
      EventChannel('flutter.baseflow.com/geolocator_updates_android'),
    ]) {
      messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            final settings = arguments as Map;
            expect(settings['distanceFilter'], 0);
            expect(settings['timeInterval'], 30000);
            events = sink;
          },
          onCancel: (_) => cancelled = true,
        ),
      );
      addTearDown(() => messenger.setMockStreamHandler(channel, null));
    }
    var availability = 'UNAVAILABLE';
    final reported = <String>[];
    var rejectTimestamp = false;
    final backend = DriverOnboardingBackend(
      'https://api.example.com',
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/v1/auth/sessions/kakao':
            return kakaoTokens();
          case '/api/v1/drivers/me/registration':
            return jsonResponse(registration('ACTIVATED'));
          case '/api/v1/drivers/me/availability':
            if (request.method == 'PATCH') {
              availability = jsonDecode(request.body)['availability'] as String;
            }
            return jsonResponse({'availability': availability});
          case '/api/v1/drivers/me/location':
            final measuredAt = jsonDecode(request.body)['measuredAt'] as String;
            reported.add(measuredAt);
            if (rejectTimestamp) {
              return jsonResponse({'code': 'LOCATION_TIMESTAMP_IN_FUTURE'}, 400);
            }
            return jsonResponse({
              'locationUsability': 'VALID',
              'lastUpdatedAt': measuredAt,
            });
        }
        throw StateError('Unexpected ${request.method} ${request.url}');
      }),
    );
    addTearDown(backend.close);

    await signInDriver(tester, backend);
    await tapText(tester, '대기');
    expect(reported, [initial.toIso8601String()]);

    events!.success(position(update));
    await tester.pumpAndSettle();
    events!.success(position(update));
    await tester.pumpAndSettle();
    expect(reported, [initial.toIso8601String(), update.toIso8601String()]);
    expect(
      find.text('갱신됨 · ${update.toLocal().toString().substring(11, 19)}'),
      findsOneWidget,
    );

    final retry = now.subtract(const Duration(seconds: 5));
    rejectTimestamp = true;
    events!.success(position(retry));
    await tester.pumpAndSettle();
    final clockError = find.textContaining('기기의 날짜 및 시간 설정을 확인해 주세요.');
    expect(clockError, findsOneWidget);

    rejectTimestamp = false;
    events!.success(position(retry));
    await tester.pumpAndSettle();
    expect(clockError, findsNothing);

    await tapText(tester, '휴식');
    expect(cancelled, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final usability in ['VALID', 'STALE', 'TIMEOUT']) {
    testWidgets(
      'driver location allows fused location on Android and handles $usability',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        for (final channel in const [
          MethodChannel('flutter.baseflow.com/geolocator'),
          MethodChannel('flutter.baseflow.com/geolocator_android'),
        ]) {
          messenger.setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'isLocationServiceEnabled':
                return true;
              case 'checkPermission':
                return 2;
              case 'getCurrentPosition':
                expect(call.arguments['forceLocationManager'], isFalse);
                if (usability == 'TIMEOUT') return Completer<Object?>().future;
                return {'latitude': 37.5, 'longitude': 127.0, 'accuracy': 10.0};
            }
            throw StateError('Unexpected location method ${call.method}');
          });
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        }
        final backend = DriverOnboardingBackend(
          'https://api.example.com',
          client: MockClient((request) async {
            switch (request.url.path) {
              case '/api/v1/auth/sessions/kakao':
                return kakaoTokens();
              case '/api/v1/drivers/me/registration':
                return jsonResponse(registration('ACTIVATED'));
              case '/api/v1/drivers/me/availability':
                return jsonResponse({'availability': 'UNAVAILABLE'});
              case '/api/v1/drivers/me/location':
                expect(request.method, 'PUT');
                expect(usability, isNot('TIMEOUT'));
                return jsonResponse({'locationUsability': usability});
            }
            throw StateError('Unexpected ${request.method} ${request.url}');
          }),
        );
        addTearDown(backend.close);
        await signInDriver(tester, backend);
        if (usability == 'TIMEOUT') {
          final locationButton = find.text('위치 권한 요청 · 현재 위치 확인');
          await tester.ensureVisible(locationButton);
          await tester.tap(locationButton);
          await tester.pump();
          await tester.pump(const Duration(seconds: 16));
          await tester.pumpAndSettle();

          final warning = find.textContaining('새 위치 신호를 받지 못했습니다.');
          expect(warning, findsOneWidget);
          await tapText(tester, '더보기');
          expect(warning, findsNothing);
          await tester.pumpWidget(const SizedBox.shrink());
          return;
        }
        await tapText(tester, '위치 권한 요청 · 현재 위치 확인');
        if (usability == 'VALID') {
          expect(find.textContaining('갱신됨 · '), findsOneWidget);
          expect(find.text('현재 위치를 확인했습니다.'), findsOneWidget);
        } else {
          expect(find.textContaining('갱신됨 · '), findsNothing);
          expect(
            find.textContaining('서버에서 유효한 위치를 확인하지 못했습니다.'),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
