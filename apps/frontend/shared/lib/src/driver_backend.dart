part of 'backend.dart';

/// Maps the driver's onboarding screens to the backend's /api/v1 contracts.
/// External service keys stay on the backend; service tokens stay in memory.
class DriverOnboardingBackend implements FrontendBackend, ChatConnection {
  DriverOnboardingBackend(String baseUrl, {http.Client? client})
    : _session = HttpFrontendBackend(baseUrl, client: client, restAuth: true);
  final HttpFrontendBackend _session;
  ApiData? _registration;
  ApiData? _user;
  int _generation = 0;
  // Dispatch needs READY plus a recent location; both are server-owned.
  String _availability = '휴식';
  String _location = '미확인';

  @override
  Future<WebSocket?> openChat(String threadId) => _session.openRoom(_registration?['driverId']?.toString() ?? '');

  @override
  void clearSession() {
    _generation++;
    _registration = null;
    _user = null;
    _availability = '휴식';
    _location = '미확인';
    _session.clearSession();
  }

  void close() {
    clearSession();
    _session.close();
  }

  @override
  Future<ApiData> call(String operation, [ApiData data = const {}]) async {
    final generation = _generation;
    switch (operation) {
      case 'devices/register':
      case 'devices/unregister':
        return _session.device(operation, data);
      case 'work/photo-access':
        return _session.requestJson(operation,null,path:'works/${_resource(data['workId'])}/photos/${_resource(data['photoId'])}/access',method:'GET');
      case 'work/report-detail':
        return _session.requestJson(operation, null, path: 'reports/${_resource(data['threadId'])}', method: 'GET');
      case 'driver/history':
        return _session.requestJson(operation, null, path: 'drivers/me/works?scope=HISTORY&page=${data['page'] ?? 1}', method: 'GET');
      case 'driver/statistics':
        return _session.requestJson(operation, null, path: 'drivers/me/work-statistics?month=${Uri.encodeQueryComponent(data['threadId'] as String)}', method: 'GET');
      case 'work/transition':
      case 'work/cancel':
      case 'work/submit':
      case 'work/revisit-plan':
        final suffix = {'work/transition':'transitions','work/cancel':'cancellations','work/submit':'reports','work/revisit-plan':'revisit-plan'}[operation];
        return _session.requestJson(operation, data['body'] as ApiData,
          path: 'works/${_resource(data['workId'])}/$suffix', method: 'POST',
          headers: {'Idempotency-Key': data['requestId'] as String});
      case 'work/photo':
        return _session.uploadPhoto(data);
      case 'chat/messages':
      case 'chat/send':
      case 'chat/read':
        return _session._chat(operation, 'drivers/me/chat', data);
      case 'driver/work':
        final work = data['threadId'].toString();
        if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(work)) {
          throw const ServiceFailure(400, '작업 번호를 확인해 주세요.');
        }
        return _session._request(operation, const {},
          path: 'works/$work', method: 'GET');
      case 'driver/offers':
      case 'driver/works':
        final path = operation == 'driver/offers' ? 'dispatch-offers' : 'works';
        return _session._request(operation, const {},
          path: 'drivers/me/$path?page=${data['page'] as int? ?? 1}', method: 'GET');
      case 'driver/offer':
        return _session.requestJson(operation, null,
          path: 'dispatch-offers/${_resource(data['threadId'])}', method: 'GET');
      case 'offer/received':
      case 'offer/viewed':
        return _session.requestJson(operation,null,path:'dispatch-offers/${_resource(data['offerId'])}/${operation.split('/').last}',method:'POST');
      case 'driver/respond':
        final offer = data['offerId'].toString();
        if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(offer)) {
          throw const ServiceFailure(400, '배차 제안 번호를 확인해 주세요.');
        }
        return _session._request(operation, {'response': data['response']},
          path: 'dispatch-offers/$offer/response',
          headers: {'Idempotency-Key': data['requestId'] as String});
      case 'drivers/availability':
        final availability = switch (data['availability']) {
          '대기' => 'READY',
          '휴식' => 'UNAVAILABLE',
          _ => throw const ServiceFailure(400, '작업 가능 상태를 확인해 주세요.'),
        };
        final result = await _session._request(
          operation,
          {'availability': availability},
          path: 'drivers/me/availability',
          method: 'PATCH',
        );
        _checkGeneration(generation);
        _availability = result['availability'] == 'READY' ? '대기' : '휴식';
        return {'state': _state()};
      case 'drivers/location':
        final measuredAt = DateTime.parse(data['recordedAt'] as String).toUtc();
        final result = await _session._request(
          operation,
          {
            'latitude': data['latitude'],
            'longitude': data['longitude'],
            'accuracyMeters': data['accuracy'],
            'measuredAt': measuredAt.toIso8601String(),
          },
          path: 'drivers/me/location',
          method: 'PUT',
        );
        _checkGeneration(generation);
        final confirmedAt =
            DateTime.tryParse('${result['lastUpdatedAt'] ?? ''}') ?? measuredAt;
        final local = confirmedAt.toLocal().toString().substring(11, 19);
        _location = result['locationUsability'] == 'VALID'
            ? '갱신됨 · $local'
            : '위치 확인 필요 · $local';
        return result;
      case 'drivers/residence':
        final result = await _session._request(
          operation,
          {'residence': data['residence']},
          path: 'drivers/me/profile/residence',
          method: 'PUT',
        );
        _checkGeneration(generation);
        final registration = _registration;
        final residence = result['residence'];
        final version = result['version'];
        if (registration == null || residence is! String || version is! int) {
          throw const ServiceFailure(0, '서버 응답 형식을 확인해 주세요.');
        }
        if (version >= (registration['version'] as num? ?? 0)) {
          final profile = registration['profile'] as ApiData;
          _registration = {
            ...registration,
            'version': version,
            'profile': {...profile, 'residence': residence},
          };
        }
        return {'state': _state()};
      case 'drivers/dispatch-criteria':
        final result = await _session._request(
          operation,
          {
            'expectedVersion': data['expectedVersion'],
            'specialties': _specialtyCodes(data['specialties'] as List),
            'activityRegions': data['activityRegions'],
          },
          path: 'drivers/me/profile/dispatch-criteria',
          method: 'PUT',
        );
        _checkGeneration(generation);
        final version = result['version'];
        if (version is! int || result['profile'] is! ApiData) {
          throw const ServiceFailure(0, '서버 응답 형식을 확인해 주세요.');
        }
        if (version >= (_registration?['version'] as num? ?? 0)) {
          _registration = result;
        }
        return {'state': _state()};
      case 'auth/kakao':
        final login = await _session.call(operation, {
          'kakaoAccessToken': data['accessToken'],
        });
        _checkGeneration(generation);
        _user = Map<String, dynamic>.from(login['user'] as Map);
        final state = await _fetchState(generation);
        return {'account': state['account'], 'state': state};
      case 'auth/logout':
        try {
          final token = _session._refreshToken;
          if (token != null) {
            await _session.call(operation, {'refreshToken': token});
          }
          return {};
        } finally {
          clearSession();
        }
      case 'workflow/state':
        return {'state': await _fetchState(generation)};
      case 'drivers/withdraw':
        return _session._request(
          operation,
          {
            'expectedVersion': data['expectedVersion'],
            'confirmed': data['confirmed'],
          },
          path: 'drivers/me/withdrawal',
          headers: {'Idempotency-Key': data['requestId'] as String},
        );
      case 'drivers/business-check':
        final result = await _session._request(operation, {
          'businessRegistrationNumber': data['businessNumber'],
          'openedOn': registrationOpeningDateForApi(data['openedOn'] as String),
          'representativeName': data['owner'],
        }, path: 'drivers/business-verifications');
        _checkGeneration(generation);
        if (result['status'] != 'VERIFIED') {
          throw const ServiceFailure(0, '사업자 확인 응답을 확인해 주세요.');
        }
        return {'verified': true};
      case 'drivers/register':
        final flat = Map<String, dynamic>.from(data['profile'] as Map);
        final registration = _requestRegistration(flat);
        final resubmitting = _registration?['accountStatus'] == 'REJECTED';
        final result = await _session._request(
          operation,
          resubmitting
              ? {
                  'expectedVersion': _registration!['version'],
                  'registration': registration,
                }
              : registration,
          path: resubmitting
              ? 'drivers/me/registration/resubmission'
              : 'drivers/me/registration',
          headers: {'Idempotency-Key': data['requestId'] as String},
        );
        _checkGeneration(generation);
        _registration = {...result, ...registration};
        return {'state': _state()};
      // The backend does not yet expose a notification inbox. Push registration
      // and other workflow commands require their own REST adapters.
      case 'notifications/list':
        return {'items': <ApiData>[]};
      default:
        throw const ServiceFailure(501, '이 기능은 아직 서버에 연결되지 않았습니다.');
    }
  }

  void _checkGeneration(int generation) {
    if (generation != _generation) {
      throw const ServiceFailure(499, '요청이 취소되었습니다.');
    }
  }

  Future<ApiData> _fetchState(int generation) async {
    try {
      final registration = await _session._request(
        'drivers/registration',
        {},
        method: 'GET',
        path: 'drivers/me/registration',
      );
      _checkGeneration(generation);
      if ((registration['version'] as num? ?? 0) >=
          (_registration?['version'] as num? ?? 0)) {
        _registration = registration;
      }
    } on ServiceFailure catch (error) {
      _checkGeneration(generation);
      if (error.status != 404 || error.code != 'DRIVER_NOT_FOUND') rethrow;
      _registration = null;
    }
    if (_registration?['accountStatus'] == 'ACTIVATED') {
      try {
        final state = await _session._request(
          'drivers/availability',
          const {},
          method: 'GET',
          path: 'drivers/me/availability',
        );
        _checkGeneration(generation);
        _availability = state['availability'] == 'READY' ? '대기' : '휴식';
      } on ServiceFailure catch (error) {
        // Registration status still renders; availability is retried on refresh.
        if (error.status == 401 || error.status == 499) rethrow;
      }
    } else {
      _availability = '휴식';
    }
    return _state();
  }

  static const _workTypes = {
    '막힘': 'BLOCKAGE',
    '내벽 누수': 'INTERIOR_LEAK',
    '외벽 누수': 'EXTERIOR_LEAK',
    '보일러': 'BOILER',
    '방수': 'WATERPROOFING',
  };
  static List<String> _specialtyCodes(List values) {
    final specialties = values.map((value) {
      final workType = _workTypes[value];
      if (workType == null) {
        throw const ServiceFailure(400, '지원하는 전문 분야를 선택해 주세요.');
      }
      return workType;
    }).toList();
    if (specialties.isEmpty || specialties.length > 3) {
      throw const ServiceFailure(400, '전문 분야는 1~3개만 선택해 주세요.');
    }
    return specialties;
  }

  ApiData _requestRegistration(ApiData flat) {
    final specialties = _specialtyCodes(flat['specialties'] as List);
    final accountNumber = flat['bankAccount'] as String? ?? '';
    if (accountNumber.length < 6 || accountNumber.length > 30 ||
        !RegExp(r'^[0-9]+(?:-[0-9]+)*$').hasMatch(accountNumber)) {
      throw const ServiceFailure(400, '계좌번호는 6~30자로, 숫자와 숫자 사이의 -만 입력해 주세요.');
    }
    if (!RegExp(r'^[0-9+-]{9,20}$').hasMatch(flat['companyPhone'] as String? ?? '')) {
      throw const ServiceFailure(400, '회사 대표번호는 숫자·+·-로 9~20자를 입력해 주세요.');
    }
    List<String> collection(String key, String other) => {
      ...((flat[key] as List?) ?? []).cast<String>(),
      if ((flat[other] as String?)?.trim().isNotEmpty == true)
        (flat[other] as String).trim(),
    }.toList();
    return {
      'profile': {
        'workerName': flat['name'],
        'phone': flat['phone'],
        'email': flat['email'],
        'residence': flat['address'],
        'vehicleNumber': flat['vehicle'],
        'settlementAccount': {
          'bankName': flat['bank'],
          'accountNumber': flat['bankAccount'],
          'holderName': flat['bankOwner'],
        },
        'taxInvoiceEmail': flat['taxEmail'],
        'specialties': specialties,
        'activityRegions': collection('regions', 'otherRegion'),
        'equipment': collection('equipment', 'otherEquipment'),
      },
      'business': {
        'businessName': flat['company'],
        'businessRegistrationNumber': (flat['businessNumber'] as String)
            .replaceAll('-', ''),
        'openedOn': registrationOpeningDateForApi(flat['openedOn'] as String),
        'representativeName': flat['owner'],
        'companyPhone': flat['companyPhone'],
        'businessType': flat['businessType'],
        'businessItem': flat['businessItem'],
        'companyAddress': flat['companyAddress'],
      },
    };
  }

  ApiData _state() {
    final registration = _registration;
    ApiData? account;
    if (registration != null) {
      final profile = registration['profile'] as Map;
      final business = registration['business'] as Map;
      final bank = profile['settlementAccount'] as Map;
      final status = switch (registration['accountStatus']) {
        'PENDING_APPROVAL' => '승인 대기',
        'ACTIVATED' => '활성',
        'REJECTED' => '반려',
        'WITHDRAWN' => '탈퇴',
        _ => throw const ServiceFailure(0, '가입 상태 응답을 확인해 주세요.'),
      };
      account = {
        'accountId': _user?['accountId'],
        'driverId': registration['driverId'],
        'status': status,
        'version': registration['version'],
        'reason': (registration['rejection'] as Map?)?['reason'],
        'profile': {
          'name': profile['workerName'],
          'phone': profile['phone'],
          'email': profile['email'],
          'address': profile['residence'],
          'vehicle': profile['vehicleNumber'],
          'bank': bank['bankName'],
          'bankAccount': bank['accountNumber'],
          'bankOwner': bank['holderName'],
          'taxEmail': profile['taxInvoiceEmail'],
          'specialties': (profile['specialties'] as List)
              .map(
                (value) =>
                    _workTypes.entries.firstWhere((e) => e.value == value).key,
              )
              .toList(),
          'regions': profile['activityRegions'],
          'equipment': profile['equipment'],
          'company': business['businessName'],
          'businessNumber': business['businessRegistrationNumber'],
          'openedOn': business['openedOn'],
          'owner': business['representativeName'],
          'companyPhone': business['companyPhone'],
          'businessType': business['businessType'],
          'businessItem': business['businessItem'],
          'companyAddress': business['companyAddress'],
        },
      };
    }
    return {
      'schema': 1,
      'account': account,
      'draft': <String, dynamic>{},
      'jobs': <ApiData>[],
      'drivers': <ApiData>[],
      'consultations': <ApiData>[],
      'reports': <String, dynamic>{},
      'cancellations': <ApiData>[],
      'threads': <String, dynamic>{},
      'messages': <ApiData>[],
      'role': 'editor',
      'availability': _availability,
      'notifications': [true, true, true, true],
      'location': _location,
    };
  }
}
