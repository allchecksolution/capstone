part of '../allcheck_ui.dart';
class WorkflowShell extends StatefulWidget {
  const WorkflowShell({super.key, required this.role, required this.store, this.driverAuth, this.onKakaoAuthenticated, this.backend, this.push, this.businessScanner});
  final BusinessDocumentScanner? businessScanner;
  final AppRole role; final AppStore store;
  final FrontendBackend? backend;
  final AppPush? push;
  final DriverAuth? driverAuth;
  final Future<Json?> Function(KakaoIdentity)? onKakaoAuthenticated;
  @override State<WorkflowShell> createState()=>_WorkflowShellState();
}
class _WorkflowShellState extends State<WorkflowShell> with WidgetsBindingObserver {
  AppPush? get appPush=>widget.push;
  final pushSubscriptions=<StreamSubscription<dynamic>>[];
  final publicDocuments=<String,Future<Json>>{};final alerts=<AppAlert>[];final seenAlerts=<String>{};final retryKeys=<String,String>{};
  AppAlert? pendingAlert;String lastResourceId="",pushStatus="",locationError="";String? deviceToken;Future<void>? deviceRegistration;String? queuedDeviceToken;bool detachingDevice=false,loggingOut=false;bool refreshingState=false,sendingLocation=false,afterAuthRunning=false;int stateVersion=0;
  StreamSubscription<Position>? locationSubscription;Timer? locationHeartbeat;DateTime? lastLocationConfirmedAt;
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed){unawaited(refreshState());unawaited(afterAuthentication());unawaited(pollRecordings());}}
  AppStore get s=>widget.store; bool get admin=>widget.role==AppRole.admin;
  String page='login', id='', outcomeTitle='', outcomeText='', outcomeTarget='home', outcomeId='', search='', statusFilter='', typeFilter='', driverFilter='', regionFilter='', requestFilter='대기', jobFilter='진행 중', month='';
  int registrationStep=1,period=30;DateTime? fromDate,toDate;
  bool signedIn=false,busy=false,expanded=false,readonly=false,folderConnected=false,developmentSession=false;
  Future<Json>? adminAccountRequest; int adminAccountPage=1; Json? editingAdministrator;
  String adminName='';Json? reportDraft;String draftReportId='';KakaoIdentity? kakaoIdentity;
  final _workPhotoDrafts = <String, _WorkPhotoDraft>{};
  Json receptionPage = {};
  /// Bumped by the app bar refresh so server-backed list widgets refetch.
  int connectedReload = 0;
  final receptionEditVersions = <String, int>{};
  final receptionEditValues = <String, Map<String, String>>{};
  final recordingQueue = AndroidRecordingQueue();
  RecordingSynchronizer? recordingSynchronizer;
  Json recordingCollection = {};
  bool recordingPolling = false, includeExistingRecordings = false;
  String recordingUploadError = '';
  Timer? recordingClock;
  bool get sdkOnlySession=>!admin&&signedIn&&widget.backend==null&&widget.onKakaoAuthenticated==null&&!developmentSession;
  late final DriverAuth driverAuth=widget.driverAuth??KakaoDriverAuth();
  late final BusinessDocumentScanner businessScanner = widget.businessScanner ?? BusinessDocumentScanner();
  final formKey=GlobalKey<FormState>();final fields=<String,TextEditingController>{};final selections=<String,Set<String>>{};final history=<Json>[];Timer? clock;Timer? syncClock;
  @override void initState(){super.initState();month=_driverStatisticsMonth(DateTime.now());s.addListener(_changed);if(admin&&widget.backend is SpringFrontendBackend&&(widget.backend as SpringFrontendBackend).hasServiceSession){signedIn=true;page="receptions";WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)unawaited(loadReceptions());});}WidgetsBinding.instance.addObserver(this);if(admin&&recordingQueue.supported){unawaited(pollRecordings());recordingClock=Timer.periodic(const Duration(seconds:10),(_){unawaited(pollRecordings());});}unawaited(initializePush());syncClock=Timer.periodic(const Duration(seconds:15),(_){if(WidgetsBinding.instance.lifecycleState==AppLifecycleState.resumed){unawaited(refreshState());}});clock=Timer.periodic(const Duration(seconds:1),(_){if(mounted&&page=='request')setState((){});});}
  void refresh(void Function() change){if(mounted)setState(change);}
  void _changed(){if(mounted)setState((){});}
  @override void dispose(){clock?.cancel();syncClock?.cancel();recordingClock?.cancel();locationHeartbeat?.cancel();WidgetsBinding.instance.removeObserver(this);for(final sub in pushSubscriptions){unawaited(sub.cancel());}unawaited(appPush?.dispose());unawaited(locationSubscription?.cancel());s.removeListener(_changed);for(final c in fields.values){c.dispose();}super.dispose();}
  TextEditingController controller(String key,[String value=''])=>fields.putIfAbsent('$page/$id/$key',()=>TextEditingController(text:value));
  String value(String key)=>controller(key).text.trim();
  Json values(Iterable<String> names)=>{for(final key in names)key:value(key)};
  Set<String> choiceValue(String key,[List<String> initial=const []])=>selections.putIfAbsent('$page/$id/$key',()=>initial.toSet());
  void go(String next,{String item='',bool replace=false}){if(receptionOnlySession&&next=='home')next='receptions';if(!replace&&(page!=next||id!=item))history.add(<String,dynamic>{'page':page,'id':id});setState((){if(next=='login'){signedIn=false;_workPhotoDrafts.clear();reportDraft=null;draftReportId='';}page=next;id=item;if(!['export','detail','report','report-edit','report-history','dispatch'].contains(next)){search='';statusFilter='';}});if(springReceptions&&signedIn&&['receptions','reception'].contains(next))unawaited(loadReceptions());}
  void back(){if(history.isNotEmpty){final last=history.removeLast();setState((){page=text(last,'page','home');id=text(last,'id');});}else{go(signedIn?'home':'login',replace:true);}}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<bool> act(void Function() update,{String operation=''})async{
    if(busy)return false;setState(()=>busy=true);
    try{await s.change(update);return true;}
    catch(e){message(e.toString().replaceFirst('Bad state: ',''));return false;}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<bool> submit(void Function() update,{String operation=''})async{
    if(!(formKey.currentState?.validate()??false))return false;
    const routes={'new':'jobs/create','reception':'receptions/review','report-edit':'reports/edit','settings':'drivers/settings'};
    final route=routes[page];
    if(route==null)return act(update,operation:operation);
    final prefix='$page/$id/';
    return command(route,{'id':id,'fields':{for(final e in fields.entries)if(e.key.startsWith(prefix))e.key.substring(prefix.length):e.value.text.trim()},'selections':{for(final e in selections.entries)if(e.key.startsWith(prefix))e.key.substring(prefix.length):e.value.toList()}},update);
  }
  Future<bool> confirm(String title)async=>await showDialog<bool>(context:context,builder:(context)=>AlertDialog(title:Text(title),actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('취소')),FilledButton(onPressed:()=>Navigator.pop(context,true),child:const Text('확인'))]))??false;
  void result(String title,{String description='처리 결과를 확인해 주세요.',String target='home',String item=''}){outcomeTitle=title;outcomeText=description;outcomeTarget=target;outcomeId=item;go('result');}
  Widget brandLogo()=>Center(child:Container(width:208,height:208,clipBehavior:Clip.antiAlias,decoration:BoxDecoration(color:_Brand.surface,borderRadius:BorderRadius.circular(48),border:Border.all(color:_Brand.line)),child:Image.asset(admin?'assets/branding/admin_logo.png':'assets/branding/driver_logo.png',package:'allcheck_ui',fit:BoxFit.contain,semanticLabel:admin?'올체크 관리자앱 로고':'올체크 기사앱 로고')));
  TextTheme get type=>Theme.of(context).textTheme;
  Widget heading(String title)=>Text(title,style:type.titleMedium);
  Widget centered(String text,TextStyle? style)=>Text(text,textAlign:TextAlign.center,style:style);
  Widget greeting(String name)=>Text('$name님, 안녕하세요',style:type.headlineSmall!.copyWith(color:Colors.white));
  Widget small(String text)=>Text(text,style:type.bodySmall);
  Widget notice(String text,{bool error=false})=>_Notice(text,error:error);
  Widget box(List<Widget> children) => _Panel(children: children);
  Widget stack(List<Widget> children)=>_gapped(children);
  Widget button(String text,VoidCallback? fn,{bool secondary=false,bool danger=false}){final label=Text(text,textAlign:TextAlign.center);return secondary?OutlinedButton(onPressed:busy?null:fn,child:label):FilledButton(style:danger?FilledButton.styleFrom(backgroundColor:_Brand.dangerSoft,foregroundColor:_Brand.danger):null,onPressed:busy?null:fn,child:label);}
  Widget link(String title,String target,{String item=''})=>button(title,()=>go(target,item:item),secondary:true);
  /// Navigation drawn as full-width tiles: the main destination is filled.
  Widget homeLink(String title, String target, [IconData icon = Icons.inbox_outlined]) => FilledButton(
    onPressed: busy ? null : () => go(target),
    style: FilledButton.styleFrom(minimumSize: const Size(0, 68), padding: _tilePadding),
    child: _TileLabel(icon, title),
  );
  Widget tile(String title, IconData icon, String target) => OutlinedButton(
    onPressed: busy ? null : () => go(target),
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 62), padding: _tilePadding),
    child: _TileLabel(icon, title),
  );
  Widget actionTile(String title, IconData icon, VoidCallback onPressed) => FilledButton(
    onPressed: busy ? null : onPressed,
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 62),
      padding: _tilePadding,
      backgroundColor: _Brand.surface,
      foregroundColor: _Brand.navy,
      side: const BorderSide(color: _Brand.lineStrong),
    ),
    child: _TileLabel(icon, title),
  );
  Widget kv(String label,Object? content)=>_InfoRow(label,content?.toString().isNotEmpty==true?content.toString():'미등록');
  Widget field(String key,String label,{String initial='',String helperText='',bool required=true,bool lines=false,bool number=false,bool email=false,bool readOnly=false,TextInputType? keyboard,List<TextInputFormatter>? inputFormatters,Widget? suffixIcon,ValueChanged<String>? onChanged,String? Function(String)? extraValidator})=>TextFormField(key:ValueKey('$page/$id/$key'),controller:controller(key,initial),obscureText:key=='password'||key=='currentPassword',readOnly:readOnly,maxLines:lines?4:1,keyboardType:keyboard??(number?TextInputType.number:email?TextInputType.emailAddress:TextInputType.text),inputFormatters:inputFormatters,onChanged:onChanged,decoration:InputDecoration(suffixIcon:suffixIcon,labelText:'$label${required?' *':''}',helperText:helperText.isEmpty?null:helperText,helperMaxLines:3),validator:(v){if(required&&(v??'').trim().isEmpty)return '필수 항목입니다.';if(number&&v?.isNotEmpty==true&&(double.tryParse(v!)==null||double.parse(v)<0))return '0 이상의 숫자를 입력해 주세요.';if(email&&v?.isNotEmpty==true&&!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v!))return '이메일 형식을 확인해 주세요.';return extraValidator?.call((v??'').trim());});
  Widget dropdown(String key,String label,List<String> options,{String initial='',bool required=false}){final c=controller(key,initial);final selected=options.contains(c.text)?c.text:null;return DropdownButtonFormField<String>(initialValue:selected,isExpanded:true,decoration:InputDecoration(labelText:label),items:options.map((v)=>DropdownMenuItem(value:v,child:Text(v,overflow:TextOverflow.ellipsis))).toList(),onChanged:(v){c.text=v??'';setState((){});},validator:required?((v)=>v==null||v.isEmpty?'선택해 주세요.':null):null);}
  Widget choices(String key,String label,List<String> options,{List<String> initial=const []}){final selected=choiceValue(key,initial);return stack([heading(label),Wrap(spacing:8,runSpacing:8,children:options.map((v)=>FilterChip(label:Text(v),selected:selected.contains(v),onSelected:busy?null:(yes)=>setState(()=>yes?selected.add(v):selected.remove(v)))).toList())]);}
  Widget form(List<Widget> children)=>Form(key:formKey,child:_gapped(children,gap:_Space.lg));
  Widget menu(String title,String target,{String item='',String subtitle='',IconData? icon})=>ListTile(minTileHeight:58,leading:icon==null?null:Icon(icon,color:Theme.of(context).colorScheme.primary),title:Text(title),subtitle:subtitle.isEmpty?null:Text(subtitle),trailing:const Icon(Icons.chevron_right),onTap:()async{if(admin&&target=='drivers'&&widget.backend is AdminRestBackend&&!developmentSession){await openDriverList();return;}go(target,item:item);});
  Widget empty(String label)=>_EmptyState(label);
  Widget pill(String label)=>Align(alignment:Alignment.centerLeft,widthFactor:1,child:_StatusPill(label));
  Widget tag(String label)=>Align(alignment:Alignment.centerLeft,widthFactor:1,child:_StatusPill.tag(label));
  Widget jobCard(Json j)=>box([Row(children:[Flexible(child:tag(text(j,'type'))),const Spacer(),pill(text(j,'status'))]),heading(text(j,'title',text(j,'symptom','작업 의뢰'))),_MetaLine(Icons.place_outlined,text(j,'area',text(j,'address'))),link('상세 보기',j['status']=='응답 대기'?'request':'detail',item:text(j,'id'))]);
  Widget tabs(List<String> options,String selected,void Function(String) change)=>Wrap(spacing:8,runSpacing:8,children:options.map((v)=>ChoiceChip(label:Text(v),selected:v==selected,onSelected:busy?null:(_)=>setState(()=>change(v)))).toList());
  String get title=>({'server-request':'의뢰 상세','server-offer':'배차 요청','work-history':'지난 작업','server-report':'작업 보고서','server-statistics':'작업 통계','admin-accounts':'관리자 계정 관리','admin-create':'관리자 추가','admin-edit':'관리자 수정','admin-password':'내 비밀번호 변경','login':admin?'관리자앱':'기사앱','kakao-connected':'기사앱','home':'홈','jobs':'작업목록','work':'작업 상세','chat':admin?'기사 문의':'관리자 문의','more':'더보기','register':'가입 정보 등록','detail':'작업 상세','report':'작업 보고서','receptions':'상담 접수','reception':'접수 상세','dispatch':'배차 요청','drivers':'기사 관리','driver':'기사 정보','reports':'작업 보고서','report-edit':'보고서 수정','report-history':'원본 및 수정 이력','cancellations':'배차 취소 요청','cancellation':'취소 요청 검토','stats':'나의 작업 통계','result':'처리 결과','settings':'설정','requests':'배차 요청 내역','request':'배차 요청','cancel':'취소 사유','revisit':'재방문 사유','withdraw':'회원 탈퇴','recordings':'Softphone 녹음 연결','export':'조회 결과 내보내기','notifications':'알림'})[page]??'올체크';
  Widget publicPage(){
    if(!admin&&page=='register')return this.driverRegistration();
    if(page=='terms'||page=='privacy')return widget.backend==null?notice('문서를 불러올 수 없습니다. 잠시 후 다시 시도해 주세요.'):documentPage();
    if(admin)return _narrow(form([brandLogo(),centered('관리자앱',type.headlineSmall),field('username','아이디'),field('password','비밀번호'),button('로그인',loginAdmin),centered('계정을 발급받은 후 로그인해 주세요. 로그인할 수 없으면 운영 담당자에게 문의해 주세요.',type.bodySmall)]));
    if(page=='kakao-connected')return _narrow(stack([const SizedBox(height:_Space.xxxl),const _Emblem(Icons.check_rounded,tone:_Tone.success),const SizedBox(height:_Space.sm),centered('카카오 계정이 확인되었습니다.',type.titleLarge),if(kakaoIdentity?.nickname!=null)centered(kakaoIdentity!.nickname!,type.bodyLarge),const SizedBox(height:_Space.md),button('계속',completeKakaoSignIn),button('로그아웃',logout,secondary:true)]));
    return _narrow(stack([const SizedBox(height:_Space.sm),brandLogo(),const SizedBox(height:_Space.xs),centered('기사앱',type.headlineSmall),centered('빠르고 간편한 기사 업무 관리',type.bodySmall),const SizedBox(height:_Space.lg),FilledButton(style:FilledButton.styleFrom(minimumSize:const Size(0,56),backgroundColor:const Color(0xfffee500),foregroundColor:const Color(0xe6000000)),onPressed:busy?null:signInWithKakao,child:const Text('카카오 로그인')),Wrap(alignment:WrapAlignment.center,spacing:_Space.md,children:[TextButton(onPressed:()=>go('terms'),child:const Text('이용약관')),TextButton(onPressed:()=>go('privacy'),child:const Text('개인정보 처리방침'))])]));
  }
  Future<void> signInWithKakao()async{
    if(busy)return;setState((){busy=true;kakaoIdentity=null;});
    try{final identity=await driverAuth.signIn();if(!mounted||identity==null)return;kakaoIdentity=identity;history.clear();go('kakao-connected',replace:true);}
    catch(e){message(e.toString().replaceFirst('Bad state: ',''));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  bool get canSkipReview=>temporaryReviewAccessEnabled&&!admin&&signedIn&&!developmentSession&&s.account?['status']=='승인 대기';
  Future<void> enterDevelopment({bool preserveProfile=false,bool skipReview=false})async{
    if(busy||!(skipReview?canSkipReview:developmentAccessEnabled))return;
    final profile=preserveProfile?<String,dynamic>{...s.profile,...s.draft,
      if(page=='register')...{for(final e in fields.entries)if(e.key.startsWith('register/$id/'))e.key.substring('register/$id/'.length):e.value.text.trim()}}:<String,dynamic>{'name':'기사','phone':''};
    final wasTransient=s.transientSession;
    s.transientSession=true;
    if(!await act((){
      final names=Map<String,dynamic>.from(s.displayNames);
      s.data=AppStore.empty(widget.role);s.data['displayNames']=names;
      if(!admin)s.data['account']=<String,dynamic>{'status':'활성','profile':profile};
    })){s.transientSession=wasTransient;return;}
    if(!mounted)return;
    stateVersion++;
    developmentSession=true;adminName=admin?'관리자':'';signedIn=true;
    kakaoIdentity=null;history.clear();go('home',replace:true);
  }
  Future<void> completeKakaoSignIn()async{
    final identity=kakaoIdentity;if(identity==null||busy)return;
    final resolve=widget.onKakaoAuthenticated;
    if(resolve==null&&widget.backend==null){
      setState(()=>busy=true);
      try{
        await s.change((){
          final names=Map<String,dynamic>.from(s.displayNames);
          s.data=AppStore.empty(AppRole.driver);
          s.data['displayNames']=names;
          s.data['account']=<String,dynamic>{'provider':'kakao','userId':identity.userId,'status':'미신청',
            'profile':<String,dynamic>{'name':names[identity.userId]??(identity.nickname?.trim().isNotEmpty==true?identity.nickname!.trim():'카카오 사용자'),if(identity.email!=null)'email':identity.email}};
          s.data['draft']=Map<String,dynamic>.from(s.profile);
        });
        if(!mounted)return;
        for(final c in fields.values){c.dispose();}fields.clear();selections.clear();history.clear();
        signedIn=true;kakaoIdentity=null;registrationStep=1;go('register',replace:true);
      }catch(_){message('로그인 정보를 준비하지 못했습니다. 다시 시도해 주세요.');}
      finally{if(mounted)setState(()=>busy=false);}
      return;
    }
    setState(()=>busy=true);
    try{
      final response=resolve==null?await api.call('auth/kakao',{'accessToken':identity.accessToken}):null;final account=resolve!=null?await resolve(identity):response!['account'] as Json?;if(!mounted)return;
      // Drop device-only workflow data: it is never a server session or approval.
      await s.change((){s.data=AppStore.empty(AppRole.driver);s.data['account']=account;});
      if(!mounted)return;for(final c in fields.values){c.dispose();}fields.clear();selections.clear();history.clear();
      if(account==null){registrationStep=1;go('register',replace:true);}
      else{signedIn=true;go('home',replace:true);}if(response?['state'] is Json)await applyServerState(response!);
    }on ServiceFailure catch(error){message(error.message);}
    catch(_){message('로그인에 실패했습니다. 잠시 후 다시 시도해 주세요.');}
    finally{if(mounted){setState(()=>busy=false);if(signedIn)unawaited(afterAuthentication());}}
  }

  Widget gated(){
    final rejected=s.account?['status']=='반려';
    return _narrow(stack([
      const SizedBox(height:_Space.xxl),_Emblem(rejected?Icons.assignment_late_outlined:Icons.schedule_rounded,tone:rejected?_Tone.danger:_Tone.info),
      const SizedBox(height:_Space.sm),centered(rejected?'가입 신청이 반려되었습니다.':'가입 상태를 확인해 주세요.',type.titleLarge),
      notice(rejected?text(s.account!,'reason','정보 보완이 필요합니다.'):s.account?['status']=='탈퇴'?'탈퇴 처리된 계정입니다.':'관리자 검토가 진행 중입니다.'),
      if(canSkipReview)...[
        button('임시로 관리자 검토 건너뛰기',()=>enterDevelopment(preserveProfile:true,skipReview:true)),
        small('입력한 정보로 임시 홈에 진입합니다. 실제 승인 상태는 변경되지 않으며, 로그아웃하면 임시 이용이 종료됩니다.'),
      ],
      if(rejected)button('다시 신청하기',()async{if(await act(()=>s.data['draft']=jsonDecode(jsonEncode(s.profile)) as Json)){registrationStep=1;go('register');}}),
      if(widget.backend is DriverOnboardingBackend)button('가입 상태 새로고침',refreshState,secondary:true),
      button('로그아웃',logout,secondary:true),
    ]));
  }
  Future<void> logout()async{
    if(!await confirm('로그아웃할까요?'))return;
    await platformTask(()async{
      loggingOut=true;
      try{
        try{await detachDevice();}catch(_){}
        try{if(!admin&&!developmentSession)await driverAuth.signOut();}catch(_){}
        try{if(widget.backend!=null&&!developmentSession)await api.call('auth/logout');}catch(_){}
        await closeSession(deviceDetached:true);
        if(!mounted)return;
        developmentSession=false;
        for(final c in fields.values){c.dispose();}fields.clear();selections.clear();history.clear();go('login',replace:true);
      }finally{loggingOut=false;}
    });
  }
  Widget commonPage(){
    if(page=='result')return _narrow(stack([const SizedBox(height:_Space.xxxl),const _Emblem(Icons.check_rounded,tone:_Tone.success),const SizedBox(height:_Space.sm),centered(outcomeTitle,type.titleLarge),centered(outcomeText,type.bodySmall),const SizedBox(height:_Space.md),button('계속',()=>go(outcomeTarget,item:outcomeId)),link('홈으로 이동','home')]));
    return const SizedBox.shrink();
  }
  Widget sdkRegistrationPage()=>page=='settings'&&id=='profile'?genericSettings():_narrow(stack([
    _Hero(children:[greeting(text(s.profile,'name','카카오 사용자'))]),
    const SizedBox(height:_Space.sm),
    const _Emblem(Icons.assignment_outlined),
    centered('가입 정보를 입력해 주세요.',type.titleLarge),
    notice('가입 정보를 입력하고 신청을 완료하면 관리자 검토가 시작됩니다.'),
    button('가입 정보 입력',()=>go('register')),
    button('내 정보 수정',()=>go('settings',item:'profile'),secondary:true),
    button('로그아웃',logout,secondary:true),
  ]));
  @override Widget build(BuildContext context){
    final allowed=signedIn&&(admin||!sdkOnlySession&&s.account?['status']=='활성');
    final content=page=='register'?publicPage():sdkOnlySession?sdkRegistrationPage():page=='notifications'&&signedIn?inbox():page=='result'?commonPage():!signedIn?publicPage():!allowed?gated():page=='result'?commonPage():admin?this.adminPage():this.driverPage();
    final navPages=['home','jobs','chat','more'];final index=page=='chat'?2:['more','settings','recordings','drivers','driver','cancellations','cancellation'].contains(page)?3:['home','stats','notifications'].contains(page)?0:1;final showNav=allowed&&!receptionOnlySession&&!['register','login'].contains(page);
    final wide=admin&&showNav&&MediaQuery.sizeOf(context).width>900;
    final chatThread = allowed && page == 'chat' && usesConnectedChat &&
        (!admin || id.isNotEmpty);
    final viewport = chatThread
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: _Space.xl, vertical: _Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.startupWarning.isNotEmpty)
                  notice(s.startupWarning, error: true),
                Expanded(child: content),
              ],
            ),
          )
        : SingleChildScrollView(padding:const EdgeInsets.fromLTRB(_Space.xl,_Space.lg,_Space.xl,_Space.xxxl),child:stack([if(sdkOnlySession)notice('카카오 로그인 완료 · 가입 정보는 입력할 수 있으며 사업자 확인과 가입 신청은 서버 연결 후 가능합니다.'),if(developmentSession)notice('개발용 화면입니다. 실제 가입 승인이나 서버 데이터 변경은 이루어지지 않습니다.'),if(s.startupWarning.isNotEmpty)notice(s.startupWarning,error:true),if(developmentAccessEnabled&&page=='login')button('개발용으로 입장',enterDevelopment,secondary:true),if(developmentAccessEnabled&&!admin&&!developmentSession&&page=='register')button('개발용: 승인 대기 건너뛰기',()=>enterDevelopment(preserveProfile:true),secondary:true),content]));
    final scroll = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: admin ? 960 : 560),
        child: viewport,
      ),
    );
    return PopScope(canPop:false,onPopInvokedWithResult:(didPop,result){if(!didPop)back();},child:Scaffold(appBar:AppBar(titleSpacing:history.isNotEmpty?_Space.xs:_Space.xl,title:Text(title),leading:history.isNotEmpty?IconButton(icon:const Icon(Icons.chevron_left),onPressed:back):null,actions:[if(allowed&&receptionOnlySession)IconButton(tooltip:'녹음 폴더',icon:const Icon(Icons.folder_open),onPressed:()=>go('recordings')),if(allowed&&receptionOnlySession)IconButton(tooltip:'로그아웃',icon:const Icon(Icons.logout),onPressed:logout),if(allowed&&!receptionOnlySession)IconButton(tooltip:'알림',icon:const Icon(Icons.notifications_outlined),onPressed:(){go('notifications');unawaited(loadInbox());}),if(allowed)IconButton(tooltip:'새로고침',icon:const Icon(Icons.refresh),onPressed:busy?null:(){refresh(()=>connectedReload++);unawaited(refreshState());}),if(busy)const Padding(padding:EdgeInsets.all(16),child:SizedBox(width:22,height:22,child:CircularProgressIndicator(strokeWidth:2)))]),body:SafeArea(top:false,child:LayoutBuilder(builder:(context,constraints)=>admin&&showNav&&constraints.maxWidth>900?Row(children:[NavigationRail(selectedIndex:index,onDestinationSelected:(i)=>go(navPages[i]),labelType:NavigationRailLabelType.all,minWidth:96,leading:Padding(padding:const EdgeInsets.symmetric(vertical:_Space.md),child:Image.asset('assets/branding/startup_logo.png',package:'allcheck_ui',width:44,height:44,excludeFromSemantics:true)),destinations:const [NavigationRailDestination(padding:EdgeInsets.symmetric(vertical:_Space.xs),icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home_rounded),label:Text('홈')),NavigationRailDestination(padding:EdgeInsets.symmetric(vertical:_Space.xs),icon:Icon(Icons.assignment_outlined),selectedIcon:Icon(Icons.assignment),label:Text('작업목록')),NavigationRailDestination(padding:EdgeInsets.symmetric(vertical:_Space.xs),icon:Icon(Icons.chat_bubble_outline),selectedIcon:Icon(Icons.chat_bubble),label:Text('문의')),NavigationRailDestination(padding:EdgeInsets.symmetric(vertical:_Space.xs),icon:Icon(Icons.more_horiz),label:Text('더보기'))]),const VerticalDivider(width:1),Expanded(child:scroll)]):scroll)),bottomNavigationBar:showNav&&!wide?DecoratedBox(decoration:const BoxDecoration(color:_Brand.surface,border:Border(top:BorderSide(color:_Brand.line))),child:Padding(padding:const EdgeInsets.only(top:1),child:NavigationBar(selectedIndex:index,onDestinationSelected:(i)=>go(navPages[i]),destinations:const [NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home_rounded),label:'홈'),NavigationDestination(icon:Icon(Icons.assignment_outlined),selectedIcon:Icon(Icons.assignment),label:'작업목록'),NavigationDestination(icon:Icon(Icons.chat_bubble_outline),selectedIcon:Icon(Icons.chat_bubble),label:'문의'),NavigationDestination(icon:Icon(Icons.more_horiz),label:'더보기')]))):null));
  }
}
