part of '../allcheck_ui.dart';

String _formatWon(String amount) =>
    '${amount.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')}원';

String _driverStatisticsMonth(DateTime time) =>
    time.toUtc().add(const Duration(hours: 9)).toIso8601String().substring(0, 7);
extension DriverScreens on _WorkflowShellState {
  static const specialties=['막힘','내벽 누수','외벽 누수','방수','보일러'];
  static const regions=['서울 강남구','서울 서초구','서울 송파구','서울 강동구','경기 성남시','경기 용인시'];
  static const equipment=['고압세척기','내시경 카메라','누수 탐지기','사다리'];
  Widget driverRegistration(){final d=s.draft;final keys=registrationStep==1?['name','phone','email','address','addressDetail','vehicle']:registrationStep==2?['businessNumber','openedOn','company','owner','companyPhone','businessType','businessItem','companyAddress','companyAddressDetail']:registrationStep==3?<String>[]:['bank','bankAccount','bankOwner','taxEmail'];
    final labels={'name':'근로자명','phone':'휴대폰 번호','email':'이메일','address':'거주지 주소','addressDetail':'상세주소 (동·호수 등)','vehicle':'차량번호','businessNumber':'사업자등록번호','openedOn':'개업일자 (YYYYMMDD)','company':'사업체명','owner':'대표자명','companyPhone':'회사 대표번호','businessType':'업태','businessItem':'종목','companyAddress':'회사 주소','companyAddressDetail':'상세주소 (층·호수 등)','otherRegion':'기타 활동 지역','otherEquipment':'기타 장비','bank':'은행','bankAccount':'계좌번호','bankOwner':'예금주','taxEmail':'세금계산서 이메일'};
    const hints={
      'phone':'(-) 없이 숫자만 입력해 주세요. 예시 01012345678',
      'businessNumber':'(-) 없이 숫자 10자리를 입력해 주세요.',
      'openedOn':'(-) 없이 날짜를 숫자 8자리로 입력해 주세요. 예시 20200115',
      'owner':'등록증에 적힌 대표자명을 그대로 입력하세요.',
      'company':'등록증의 상호를 그대로 입력하세요. (주)·주식회사 표기도 유지하세요.',
      'companyPhone':'(-) 없이 숫자만 입력해 주세요. 예시 0212345678',
      'bankAccount':'(-) 없이 숫자만 입력해 주세요.',
    };
    return form([box([heading('가입 정보 등록 · $registrationStep / 4'),_CheckRail(steps:const ['기본 정보','사업자','전문 분야','정산'],current:registrationStep-1)]),if(registrationStep==2)businessOcrActions(),for(final key in keys)registrationField(key,labels[key]!,text(d,key),hints[key]??''),if(registrationStep==2)...<Widget>[button('사업자 정보 확인',()=>checkBusiness(keys),secondary:true)],if(registrationStep==3)...<Widget>[choices('specialties','전문 분야 * (1~3개)',specialties,initial:strings(d['specialties'])),choices('regions','활동 지역 *',regions,initial:strings(d['regions'])),choices('equipment','보유 장비',equipment,initial:strings(d['equipment']))],if(registrationStep==4)...<Widget>[_Group([CheckboxListTile(title:const Text('입력 정보 확인 및 가입 신청에 동의합니다.'),value:choiceValue('consent').contains('yes'),onChanged:(v)=>refresh(()=>v==true?choiceValue('consent').add('yes'):choiceValue('consent').remove('yes')))])],button(registrationStep==4?'가입 신청':'다음',()async{
      if(!(formKey.currentState?.validate()??false))return;
      if(registrationStep==2&&(s.draft['businessChecked']!=true||s.draft['checkedIdentity']!=jsonEncode(businessIdentityInput()))){message('사업자등록번호·개업일자·대표자명을 다시 확인해 주세요.');return;}
      if(registrationStep==3&&(choiceValue('specialties').isEmpty||choiceValue('regions').isEmpty)){message('전문 분야와 활동 지역을 선택해 주세요.');return;}
      if(registrationStep==3&&choiceValue('specialties').length>3){message('전문 분야는 1~3개만 선택해 주세요.');return;}
      if(registrationStep==4&&!choiceValue('consent').contains('yes')){message('가입 신청 동의를 확인해 주세요.');return;}
      if(registrationStep==4&&!developmentSession){
        if(widget.backend==null){message('서버 연결 후 가입 신청을 제출할 수 있습니다.');return;}
        final profile=_registrationProfile({...s.draft,...registrationValues(keys)});
        if(await command('drivers/register',{'profile':profile,'consent':true},(){})){signedIn=true;go('home');unawaited(afterAuthentication());}return;
      }
      if(await act((){s.draft.addAll(registrationValues(keys));if(registrationStep==1&&sdkOnlySession){s.profile['name']=value('name');s.displayNames[text(s.account!,'userId')]=value('name');}if(registrationStep==3){s.draft.remove('otherRegion');s.draft.remove('otherEquipment');for(final key in ['specialties','regions','equipment'])s.draft[key]=choiceValue(key).toList();}if(registrationStep==4){s.data['account']=<String,dynamic>{'status':'승인 대기','profile':_registrationProfile(s.draft)};s.data['draft']=<String,dynamic>{};}},operation:'register')){if(registrationStep<4)refresh(()=>registrationStep++);else{signedIn=true;go('home');}}
    }),if(registrationStep>1)button('이전',()async{if(await act(()=>s.draft.addAll(registrationValues(keys))))refresh(()=>registrationStep--);},secondary:true),button('로그아웃',logout,secondary:true)]);
  }
  /// The first thing a driver sees: who they are and whether work can reach them.
  Widget availabilityBox() {
    final status = text(s.data, 'availability');
    return _Hero(children: [
      greeting(text(s.profile, 'name', '기사')),
      const SizedBox(height: _Space.xs),
      Row(children: [
        Expanded(child: Text('작업 가능 상태', style: type.labelLarge!.copyWith(color: Colors.white))),
        pill(status),
      ]),
      availabilitySwitch(status),
      Text(
        status == '대기'
            ? (developmentSession ? '배차 조건을 만족하면 후보로 반영됩니다.' : '대기 상태에서 최근 5분 안의 위치가 서버에 있어야 배차 후보가 됩니다. 앱을 켜 두면 위치를 자동으로 갱신합니다.')
            : '휴식 중에는 신규 배차를 받지 않습니다.',
        style: type.bodySmall!.copyWith(color: const Color(0xeaffffff)),
      ),
    ]);
  }
  Widget availabilitySwitch(String status) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        chipTheme: theme.chipTheme.copyWith(
          // Opaque, because a chip paints over the canvas rather than the hero.
          color: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : Color.alphaBlend(const Color(0x1fffffff), theme.colorScheme.primary)),
          labelStyle: type.labelLarge!.copyWith(color: WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? theme.colorScheme.primary : Colors.white)),
          side: WidgetStateBorderSide.resolveWith((states) => BorderSide(color: states.contains(WidgetState.selected) ? Colors.white : const Color(0x80ffffff))),
          padding: const EdgeInsets.symmetric(horizontal: _Space.sm, vertical: _Space.md),
        ),
      ),
      child: Row(children: [
        for (final (index, option) in const ['대기', '휴식'].indexed) ...[
          if (index > 0) const SizedBox(width: _Space.sm),
          Expanded(
            child: ChoiceChip(
              showCheckmark: false,
              label: SizedBox(width: double.infinity, child: Text(option, textAlign: TextAlign.center)),
              selected: option == status,
              onSelected: busy ? null : (_) {
                if (option != s.data['availability']) unawaited(changeAvailability(option));
              },
            ),
          ),
        ],
      ]),
    );
  }
  Widget locationBox() => box([
    heading('현재 위치'),
    _MetaLine(Icons.place_outlined, text(s.data, 'location', '미확인')),
    if (s.data['availability'] == '대기')
      _MetaLine(Icons.sync_rounded, '위치 자동 갱신: ${locationError.isNotEmpty ? '확인 필요' : locationSubscription == null ? '꺼짐' : '켜짐'}'),
    if (locationError.isNotEmpty) notice(locationError, error: true),
    const SizedBox(height: _Space.xs),
    OutlinedButton(
      // Narrow side padding keeps this long label on one line on small phones.
      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: _Space.xs, vertical: _Space.md)),
      onPressed: busy ? null : requestLocation,
      child: const Text('위치 권한 요청 · 현재 위치 확인', textAlign: TextAlign.center),
    ),
    button('대기 중 위치 갱신 켜기', startLocationUpdates, secondary: true),
  ]);
  Widget driverHome(){
    if(widget.backend is DriverOnboardingBackend&&!developmentSession){
      return stack([availabilityBox(),locationBox(),const SizedBox(height:_Space.xs),homeLink('배차 요청 내역','requests'),tile('내 작업',Icons.handyman_outlined,'jobs'),tile('나의 작업 통계',Icons.bar_chart_rounded,'stats')]);
    }
    final completed=s.jobs.where((j)=>j['status']=='작업 완료'&&text(j,'completed').startsWith(nowIso().substring(0,7))).length;
    final ongoing=s.jobs.where((j)=>j['assigned']==true&&AppStore.workStates.contains(j['status'])).toList();
    return stack([
      availabilityBox(),
      locationBox(),
      box([heading('이번 달 작업 요약'),_figures({'완료':'$completed건','진행 중':'${ongoing.length}건','취소':'${s.jobs.where((j)=>j['status']=='배차 취소').length}건'}),link('상세 통계','stats')]),
      _SectionTitle('현재 배정된 작업'),
      for(final j in ongoing)jobCard(j),
      if(ongoing.isEmpty)empty('현재 배정된 작업이 없습니다.'),
      homeLink('배차 요청 내역','requests'),
    ]);
  }
  Widget driverJobs()=>widget.backend is DriverOnboardingBackend&&!developmentSession?stack([Row(children:[Expanded(child:link('배차 요청 내역','requests')),const SizedBox(width:_Space.md),Expanded(child:link('지난 작업','work-history'))]),_ConnectedWorkflow(api:api,operation:'driver/works',reload:connectedReload,onOpen:(workId)=>go('work',item:workId))]):stack([tabs(['진행 중','완료','취소'],jobFilter,(v)=>jobFilter=v),link('배차 요청 내역','requests'),for(final j in s.jobs.where((j)=>jobFilter=='완료'?j['status']=='작업 완료':jobFilter=='취소'?j['status']=='배차 취소':j['assigned']==true&&AppStore.workStates.contains(j['status'])))jobCard(j),if(s.jobs.isEmpty)empty('작업 내역이 없습니다.')]);
  Widget driverRequests()=>widget.backend is DriverOnboardingBackend&&!developmentSession?_ConnectedWorkflow(api:api,operation:'driver/offers',reload:connectedReload,onOpen:(offerId)=>go('server-offer',item:offerId),onWorkAssigned:(workId)=>go('work',item:workId)):stack([tabs(['대기','수락','거절'],requestFilter,(v)=>requestFilter=v),for(final j in s.jobs.where((j)=>requestFilter=='대기'?j['status']=='응답 대기':requestFilter=='거절'?j['status']=='거절':j['assigned']==true||j['status']=='배차 취소'))jobCard(j),if(s.jobs.isEmpty)empty('배차 요청이 없습니다.')]);
  Widget driverRequest(){final j=s.job(id);final expires=DateTime.tryParse(text(j,'expires'));final seconds=math.max(0,expires?.difference(DateTime.now()).inSeconds??0);return stack([Row(children:[tag('배차 요청'),const Spacer(),pill(seconds>0?'남은 시간 ${seconds~/60}:${(seconds%60).toString().padLeft(2,'0')}':'유효시간 만료')]),heading(text(j,'type')),box([kv('희망 방문 시간',j['visit']),kv('주소',j['area']),small('정확한 주소는 수락 후 확인됩니다.'),kv('증상',j['symptom'])]),const SizedBox(height:_Space.xs),if(seconds>0)_decision(secondary:_rejectOffer(),primary:button('수락',()async{final next=id;if(await command('dispatch/respond',{'id':next,'accept':true},()=>s.respond(next,true)))result('배차가 확정되었습니다!',target:'detail',item:next);}))else _rejectOffer()]);}
  Widget _rejectOffer()=>button('거절',()async{if(await confirm('이 요청을 거절할까요?')&&await command('dispatch/respond',{'id':id,'accept':false},()=>s.respond(id,false)))result('배차 요청을 거절했습니다.');},secondary:true);
  Widget driverDetail() {
    final job = s.job(id);
    final isAssigned = job['assigned'] == true;
    final status = text(job, 'status');
    final arrivalDraft = isAssigned && status == '현장 도착'
        ? _driverReportDraft()
        : null;
    final needsPhotos =
        arrivalDraft != null &&
        records(arrivalDraft['before']).length < _minimumBeforePhotos;
    final stage = const {'이동 중': 1, '현장 도착': 2, '작업 중': 3, '재방문 필요': 3, '작업 완료': 5}[status];
    final next = const {
      '이동 중': '현장 도착',
      '현장 도착': '작업 중',
      '작업 중': '작업 완료',
      '재방문 필요': '이동 중',
    }[status];
    return stack([
      tag(text(job, 'type')),
      Text(text(job, 'title'), style: type.titleLarge),
      box([
        Row(children: [Expanded(child: heading('작업 진행 현황')), pill(status)]),
        if (stage != null) _CheckRail(steps: _workSteps, current: stage, attention: status == '재방문 필요'),
      ]),
      box([
        kv('방문 주소', isAssigned ? job['address'] : job['area']),
        kv('희망 방문 시간', job['visit']),
        if (isAssigned) kv('고객 연락처', job['phone']),
      ]),
      box([heading('고객 요청 내용'), Text(text(job, 'symptom'))]),
      if (arrivalDraft != null) ...[
        small('현장 사진을 ${_minimumBeforePhotos}장 이상 첨부하면 작업을 시작할 수 있습니다.'),
        photoSection('before', arrivalDraft),
      ],
      if (isAssigned && next != null) ...[
        button(
          '$next 단계로 이동',
          needsPhotos ? null : () async {
            if (next == '작업 완료' && !await confirm('작업을 완료 처리할까요?')) return;
            await command('work/advance', {
              'id': id,
              'status': next,
            }, () => s.advance(id, next));
          },
        ),
        link('관리자 문의', 'chat'),
        link('배차 취소', 'cancel', item: id),
      ],
      if (isAssigned && status == '작업 완료')
        link(
          (s.reports[id] as Json?)?['submitted'] == null ? '보고서 제출 단계로 이동' : '작업 보고서',
          'report',
          item: id,
        ),
      if (status == '배차 취소') notice('취소 접수 후 배정이 해제되었습니다.'),
      if (job['revisitReason'] != null) notice(text(job, 'revisitReason')),
      if (isAssigned && status == '작업 중') link('재방문 필요 (선택)', 'revisit', item: id),
    ]);
  }
  Widget reasonForm(bool revisit)=>form([heading(revisit?'재방문 사유':'취소 사유'),notice(revisit?'추가 방문에 필요한 내용을 기록합니다.':'취소 접수 후 배정이 즉시 해제됩니다. 고객 의뢰 자체는 취소되지 않습니다.'),field('reason','사유',lines:true),button(revisit?'재방문 필요 단계로 이동':'취소 요청 접수',()async{if(!(formKey.currentState?.validate()??false)||!await confirm('처리할까요?'))return;if(await command(revisit?'work/revisit':'dispatch/cancel',{'id':id,'reason':value('reason')},(){if(revisit){s.advance(id,'재방문 필요');s.job(id)['revisitReason']=value('reason');}else{s.cancelWork(id,value('reason'));}}))result(revisit?'재방문 필요로 변경했습니다.':'취소 요청이 접수되었습니다.',target:'jobs');})]);
  Json _driverReportDraft() {
    if (draftReportId != id || reportDraft == null) {
      final saved = s.reports[id];
      reportDraft = saved == null ? <String, dynamic>{} : jsonDecode(jsonEncode(saved)) as Json;
      draftReportId = id;
    }
    return reportDraft!;
  }

  Widget _connectedDriverWork() => _ConnectedWorkflow(
    key: ValueKey('work/$id'),
    api: api,
    operation: 'driver/work',
    threadId: id,
    reload: connectedReload,
    workPhotoDraft: _workPhotoDrafts.putIfAbsent(id, _WorkPhotoDraft.new),
    onOpen: (report) => go('server-report', item: report),
  );

  Widget driverReport(){final j=s.job(id);if(j['assigned']!=true||j['status']!='작업 완료')return notice('배정된 완료 작업만 보고서를 제출할 수 있습니다.',error:true);final r=_driverReportDraft();
    if(r['submitted']!=null)return stack([photoSection('before',r,editable:false),photoSection('after',r,editable:false),for(final key in ['content','diagnosis','cost'])kv({'content':'작업 내용','diagnosis':'진단 결과','cost':'작업 비용'}[key]!,r[key])]);
    void capture(){r.addAll(values(['content','diagnosis','cost']));}
    return form([heading('작업 완료 보고서'),photoSection('before',r,beforePick:capture),photoSection('after',r,beforePick:capture),field('content','작업 내용',initial:text(r,'content'),lines:true),field('diagnosis','진단 결과',initial:text(r,'diagnosis')),field('cost','작업 비용',initial:text(r,'cost'),number:true),button('임시 저장',()async{capture();if(await command('reports/draft',{'id':id,'report':r},()=>s.reports[id]=jsonDecode(jsonEncode(r)) as Json))message('임시 저장했습니다.');},secondary:true),button('제출',()async{if(!(formKey.currentState?.validate()??false))return;capture();final next=id;if(await command('reports/submit',{'id':next,'report':r},()=>s.submitReport(next,r))){reportDraft=null;draftReportId='';result('보고서 제출이 완료되었습니다.',target:'detail',item:next);}})]);
  }
  Widget driverStatistics() {
    void shift(int delta) {
      final date = DateTime.parse('$month-01');
      final next = DateTime.utc(date.year, date.month + delta);
      refresh(() => month = _driverStatisticsMonth(next));
    }
    return stack([
      _Panel(padding: const EdgeInsets.symmetric(horizontal: _Space.sm, vertical: _Space.xs), children: [
        Row(children: [
          IconButton(
            onPressed: () => shift(-1),
            icon: const Icon(Icons.chevron_left),
            tooltip: '이전 달',
          ),
          Expanded(child: Center(child: heading(month))),
          IconButton(
            onPressed: () => shift(1),
            icon: const Icon(Icons.chevron_right),
            tooltip: '다음 달',
          ),
        ]),
      ]),
      if (widget.backend is DriverOnboardingBackend && !developmentSession)
        _ConnectedWorkflow(
          api: api,
          operation: 'driver/statistics',
          threadId: month,
          reload: connectedReload,
        )
      else ..._localDriverStatistics(),
    ]);
  }

  List<Widget> _localDriverStatistics() {
    final list = s.jobs.where((job) {
      final timestamp = job['completed'] ?? job['cancelAt'] ?? job['created'];
      final date = DateTime.tryParse('$timestamp');
      return date != null && _driverStatisticsMonth(date) == month;
    }).toList();
    final done = list.where((job) => job['status'] == '작업 완료').toList();
    final byType = <String, int>{};
    for (final job in done) {
      byType.update(text(job, 'type'), (count) => count + 1, ifAbsent: () => 1);
    }
    var settlementTotal = BigInt.zero;
    for (final job in s.jobs) {
      if (job['status'] != '작업 완료') continue;
      final report = s.reports[job['id']] as Json? ?? {};
      final submitted = DateTime.tryParse(text(report, 'submitted'));
      if (submitted == null || _driverStatisticsMonth(submitted) != month) continue;
      final amount = text(report['current'] as Json? ?? report, 'cost');
      final wholeWon = BigInt.tryParse(amount);
      if (wholeWon != null) {
        settlementTotal += wholeWon;
      } else if (double.tryParse(amount) case final cost? when cost.isFinite) {
        settlementTotal += BigInt.from(cost.roundToDouble());
      }
    }
    final assigned = list.where((job) => job['assigned'] == true || job['cancelAt'] != null).length;
    final cancelled = list.where((job) => job['status'] == '배차 취소').length;
    return [
      box([
        heading('월별 작업 현황'),
        _figures({'배정': '$assigned건', '완료': '${done.length}건', '취소': '$cancelled건'}),
        const Divider(height: _Space.sm),
        _Figure('월별 정산금 합계', _formatWon(settlementTotal.toString())),
      ]),
      box([
        heading('전문 분야별 완료 건수'),
        _divided([for (final item in byType.entries) _CountRow(item.key, '${item.value}건 · ${(item.value / done.length * 100).round()}%')]),
      ]),
      const _SectionTitle('작업 내역'),
      for (final job in list) jobCard(job),
      if (list.isEmpty) empty('해당 월의 작업 내역이 없습니다.'),
    ];
  }
  Widget driverMore()=>stack([
    box([Row(children:[_Avatar(text(s.profile,'name','기사')),const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[heading(text(s.profile,'name','기사')),small(text(s.profile,'phone'))]))])]),
    _Group([
      menu('내 정보 수정','settings',item:'profile',icon:Icons.person_outline_rounded),
      menu('사업자 정보','settings',item:'business',icon:Icons.storefront_outlined),
      menu('전문 분야 및 활동 지역','settings',item:'work',icon:Icons.map_outlined),
      menu('보유 장비 관리','settings',item:'equipment',icon:Icons.handyman_outlined),
      menu('개인정보 · 정산 정보','settings',item:'bank',icon:Icons.account_balance_wallet_outlined),
    ]),
    _Group([
      menu('알림 설정','settings',item:'notifications',icon:Icons.tune_rounded),
      menu('나의 작업 통계','stats',icon:Icons.bar_chart_rounded),
      menu('알림','notifications',icon:Icons.notifications_none_rounded),
      menu('회원 탈퇴','withdraw',icon:Icons.person_remove_outlined),
    ]),
    button('로그아웃',logout,secondary:true),
  ]);
  Widget withdrawPage() {
    final blocked =
        developmentSession &&
        s.jobs.any(
          (job) =>
              job['assigned'] == true &&
              AppStore.workStates.contains(job['status']),
        );
    return stack([
      heading('탈퇴 전 확인해 주세요.'),
      if (blocked) ...[
        notice('진행 중인 작업이 있어 탈퇴할 수 없습니다.', error: true),
        link('내 작업 확인', 'jobs'),
      ] else ...[
        notice('탈퇴 후 해당 계정으로 로그인하거나 배차를 받을 수 없습니다. 미완료 작업이 있으면 탈퇴할 수 없습니다.'),
        button('회원 탈퇴', _withdrawDriver, danger: true),
      ],
    ]);
  }

  Future<void> _withdrawDriver() async {
    final driverId = s.account?['driverId'];
    final version = s.account?['version'];
    if (busy || !await confirm('정말 탈퇴할까요?')) return;
    if (!mounted ||
        busy ||
        !signedIn ||
        page != 'withdraw' ||
        s.account?['status'] != '활성' ||
        driverId != s.account?['driverId']) {
      return;
    }
    if (developmentSession) {
      if (await act(s.withdraw)) await _finishWithdrawal('회원 탈퇴가 완료되었습니다.');
      return;
    }

    const versionChanged = '최신 가입 정보를 확인한 뒤 탈퇴를 다시 확인해 주세요.';
    if (version is! int || version < 1 || version != s.account?['version']) {
      message(versionChanged);
      await refreshState();
      return;
    }

    const operation = 'drivers/withdraw';
    final retryKey = '$operation/$driverId/$version';
    final requestId = retryKeys.putIfAbsent(retryKey, uid);
    final sessionVersion = ++stateVersion;
    var refreshAccount = false;
    refresh(() => busy = true);
    ScaffoldMessenger.of(context).clearSnackBars();
    try {
      final response = await api.call(operation, {
        'expectedVersion': version,
        'confirmed': true,
        'requestId': requestId,
      });
      if (!mounted || sessionVersion != stateVersion) return;
      if (response['accountStatus'] != 'WITHDRAWN') {
        throw const ServiceFailure(0, '탈퇴 결과를 확인하지 못했습니다. 다시 시도해 주세요.');
      }
      await _finishWithdrawal('회원 탈퇴가 완료되었습니다.');
    } on ServiceFailure catch (error) {
      if (!mounted || sessionVersion != stateVersion || error.status == 499) {
        return;
      }
      if (error.code == 'OPERATION_IN_PROGRESS') {
        message('탈퇴 요청을 처리 중입니다. 잠시 후 다시 시도해 주세요.');
        return;
      }
      if (error.status >= 400 && error.status < 500) retryKeys.remove(retryKey);
      if (error.status == 401) {
        await _finishWithdrawal('인증이 만료되었습니다. 다시 로그인해 주세요.');
      } else if (error.code == 'WITHDRAWAL_BLOCKED_ACTIVE_WORK') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('진행 중인 작업이 있어 탈퇴할 수 없습니다.'),
            action: SnackBarAction(
              label: '내 작업 확인',
              onPressed: () {
                if (mounted && signedIn && s.account?['driverId'] == driverId) {
                  go('jobs');
                }
              },
            ),
          ),
        );
      } else if (error.code == 'VERSION_CONFLICT') {
        refreshAccount = true;
        message(versionChanged);
      } else {
        failure(error);
      }
    } catch (error) {
      if (sessionVersion == stateVersion) failure(error);
    } finally {
      if (mounted) {
        refresh(() => busy = false);
        if (refreshAccount) await refreshState();
        drainPending();
      }
    }
  }

  Future<void> _finishWithdrawal(String feedback) async {
    try {
      // Withdrawal and an expired session both require local device cleanup.
      await closeSession(unregisterDevice: false);
    } finally {
      if (!developmentSession) {
        try {
          await driverAuth.signOut();
        } catch (_) {}
      }
      if (mounted) {
        developmentSession = false;
        locationError = pushStatus = '';
        history.clear();
        for (final field in fields.values) {
          field.dispose();
        }
        fields.clear();
        selections.clear();
        go('login', replace: true);
        message(feedback);
      }
    }
  }

  Widget driverPage(){switch(page){case 'home':return driverHome();case 'jobs':return driverJobs();case 'server-offer':return _ConnectedWorkflow(api:api,operation:'driver/offer',threadId:id,reload:connectedReload,onWorkAssigned:(workId)=>go('work',item:workId));case 'work-history':return _ConnectedWorkflow(api:api,operation:'driver/history',reload:connectedReload,onOpen:(workId)=>go('work',item:workId));case 'server-report':return _ConnectedWorkflow(api:api,operation:'work/report-detail',threadId:id,reload:connectedReload);case 'work':return _connectedDriverWork();case 'requests':return driverRequests();case 'request':return driverRequest();case 'detail':return driverDetail();case 'cancel':return reasonForm(false);case 'revisit':return reasonForm(true);case 'report':return driverReport();case 'stats':return driverStatistics();case 'more':return driverMore();case 'settings':return genericSettings();case 'chat':return chatScreen();case 'withdraw':return withdrawPage();case 'notifications':return stack([for(final j in s.jobs)_Group([menu(text(j,'title'),j['status']=='응답 대기'?'request':'detail',item:text(j,'id'),subtitle:text(j,'status'))])]);default:return driverHome();}}
}
