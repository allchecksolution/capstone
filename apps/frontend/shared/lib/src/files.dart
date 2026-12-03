part of '../allcheck_ui.dart';
const _native=MethodChannel('allcheck/platform');

Future<List<XFile>> _pickReportPhotos(XTypeGroup type, {required int limit}) {
  if (!kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS)) {
    return ImagePicker().pickMultiImage(limit: limit, requestFullMetadata: false);
  }
  return openFiles(acceptedTypeGroups: [type]);
}

extension PlatformScreens on _WorkflowShellState {
  Future<void> platformTask(Future<void> Function() task)async{if(busy)return;refresh(()=>busy=true);try{await task();}catch(e){message(e.toString().replaceFirst('Bad state: ',''));}finally{if(mounted)refresh(()=>busy=false);}}
  Future<void> requestLocation() => platformTask(() async {
    await locationPermission();
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: _currentLocationSettings(),
      );
      await sendPosition(position);
      message('현재 위치를 확인했습니다.');
    } on TimeoutException {
      if (mounted) refresh(() => locationError = _locationSignalUnavailable);
    }
  });
  Widget photoThumbnails(List<Json> photos)=>photos.isEmpty?small('등록된 사진이 없습니다.'):Wrap(spacing:_Space.sm,runSpacing:_Space.sm,children:photos.map((p){Widget thumbnail;try{if(p['url']!=null&&Uri.tryParse(text(p,'url'))?.scheme=='https'){thumbnail=Image.network(text(p,'url'),width:104,height:80,fit:BoxFit.cover,errorBuilder:(c,e,st)=>const Icon(Icons.broken_image_outlined));}else{thumbnail=Image.memory(base64Decode(text(p,'base64')),width:104,height:80,fit:BoxFit.cover,errorBuilder:(c,e,st)=>const SizedBox(width:104,height:80,child:Icon(Icons.broken_image_outlined)));}}catch(_){return const Icon(Icons.broken_image_outlined);}return ClipRRect(borderRadius:BorderRadius.circular(_Space.md),child:thumbnail);}).toList());
  Widget photoSection(String key, Json report, {bool editable = true, VoidCallback? beforePick}) {
    report.putIfAbsent(key, () => <Json>[]);
    final photos = records(report[key]);
    final phase = key == 'before' ? '작업 전' : '작업 후';
    final minimum = key == 'before' ? _minimumBeforePhotos : _minimumAfterPhotos;
    return stack([
      heading(editable ? '$phase 사진 ($minimum~${_maximumReportPhotos}장)' : '$phase 사진'),
      photoThumbnails(photos),
      if (editable) ...[
        Wrap(spacing: 8, children: [
          for (var i = 0; i < photos.length; i++)
            TextButton(
              onPressed: () => refresh(() => photos.removeAt(i)),
              child: Text('${i + 1}번 사진 삭제'),
            ),
        ]),
        if (photos.length < _maximumReportPhotos)
          button('사진 여러 장 선택 (${photos.length}/$_maximumReportPhotos)', () => platformTask(() async {
            beforePick?.call();
            const type = XTypeGroup(
              label: '사진',
              extensions: ['jpg', 'jpeg', 'png', 'webp'],
              mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
              uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
            );
            final files = await _pickReportPhotos(
              type,
              limit: _maximumReportPhotos - photos.length,
            );
            if (files.length + photos.length > _maximumReportPhotos) {
              throw StateError('사진은 항목당 ${_maximumReportPhotos}장까지 첨부할 수 있습니다.');
            }
            final loaded = <Json>[];
            for (final file in files) {
              final bytes = await file.readAsBytes();
              if (bytes.length > 3 * 1024 * 1024) throw StateError('사진은 장당 3MB 이하로 선택해 주세요.');
              loaded.add({'name': file.name, 'base64': base64Encode(bytes)});
            }
            if (mounted && loaded.isNotEmpty) refresh(() => photos.addAll(loaded));
          }), secondary: true),
      ],
    ]);
  }
  Widget genericSettings(){if(admin){if(id=='account')return box([heading('내 계정'),kv('아이디',adminName),]);return notificationSettings();}
    final p=s.profile;
    if(id=='profile'&&sdkOnlySession)return form([
      heading('표시 이름 설정'),
      small('이 앱에서 사용할 이름입니다. 카카오 계정의 닉네임은 바뀌지 않습니다.'),
      field('name','이름',initial:text(p,'name')),
      button('저장',()async{
        if(!(formKey.currentState?.validate()??false))return;
        final name=value('name');
        if(name.length>30){message('이름은 30자 이내로 입력해 주세요.');return;}
        if(await act((){s.profile['name']=name;s.displayNames[text(s.account!,'userId')]=name;})){
          if(!mounted)return;go('more');message('이름을 저장했습니다.');
        }
      }),
    ]);
    if (id == 'profile' &&
        widget.backend is DriverOnboardingBackend &&
        !developmentSession) {
      return driverResidenceSettings();
    }
    if (id == 'work' &&
        widget.backend is DriverOnboardingBackend &&
        !developmentSession) {
      return _DriverDispatchCriteriaForm(
        version: s.account!['version'] as int,
        specialties: strings(p['specialties']),
        activityRegions: strings(p['regions']),
        busy: busy,
        onSave: (version, specialties, regions) async {
          final saved = await command('drivers/dispatch-criteria', {
            'expectedVersion': version,
            'specialties': specialties,
            'activityRegions': regions,
          }, () {});
          if (!mounted || !saved) return;
          if (page == 'settings' && id == 'work') back();
          message('전문 분야와 활동 지역을 저장했습니다.');
        },
      );
    }
    if(id=='notifications')return notificationSettings();
    if (id == 'business') {
      const labels = BusinessDocumentFields.labels;
      return stack([
        box([
          _divided([
            kv(labels['businessNumber']!, p['businessNumber']),
            kv(labels['company']!, p['company']),
            kv(labels['owner']!, p['owner']),
            kv('회사 대표번호', p['companyPhone']),
            kv(labels['businessType']!, p['businessType']),
            kv(labels['businessItem']!, p['businessItem']),
            kv(labels['companyAddress']!, p['companyAddress']),
          ]),
        ]),
        notice('사업자 정보 변경은 관리자 확인 후 반영됩니다.'),
      ]);
    }
    final keys=id=='profile'?['name','phone','email','address','vehicle']:id=='bank'?['bank','bankAccount','bankOwner','taxEmail']:id=='work'?['otherRegion']:['otherEquipment'];
    final labels={'name':'근로자명','phone':'휴대폰 번호','email':'이메일','address':'거주지 주소','vehicle':'차량번호','bank':'은행','bankAccount':'계좌번호','bankOwner':'예금주','taxEmail':'세금계산서 발행 이메일','otherRegion':'기타 활동 지역','otherEquipment':'기타 장비'};
    return form([for(final key in keys)field(key,labels[key]!,initial:text(p,key),required:!key.startsWith('other'),email:key=='email'||key=='taxEmail'),if(id=='work')...<Widget>[choices('specialties','전문 분야',DriverScreens.specialties,initial:strings(p['specialties'])),choices('regions','활동 지역',DriverScreens.regions,initial:strings(p['regions']))],if(id=='equipment')choices('equipment','보유 장비',DriverScreens.equipment,initial:strings(p['equipment'])),button('저장',()async{if(await submit((){s.requireActive();if(id=='profile'&&!RegExp(r'^0[0-9-]{8,14}$').hasMatch(value('phone')))throw StateError('휴대폰 번호 형식을 확인해 주세요.');p.addAll(values(keys));if(id=='work'){if(choiceValue('specialties').isEmpty||choiceValue('regions').isEmpty&&value('otherRegion').isEmpty)throw StateError('전문 분야와 활동 지역을 선택해 주세요.');p.addAll({'specialties':choiceValue('specialties').toList(),'regions':choiceValue('regions').toList()});}if(id=='equipment')p['equipment']=choiceValue('equipment').toList();},operation:'settings')){go('more');message('변경사항을 저장했습니다.');}})]);
  }

  Widget driverResidenceSettings() {
    final profile = s.profile;
    var residence = text(profile, 'address');
    return form([
      box([
        _divided([
          kv('근로자명', profile['name']),
          kv('휴대폰 번호', profile['phone']),
          kv('이메일', profile['email']),
          kv('차량번호', profile['vehicle']),
        ]),
      ]),
      TextFormField(
        initialValue: residence,
        keyboardType: TextInputType.streetAddress,
        decoration: const InputDecoration(labelText: '거주지 주소 *'),
        validator: (value) {
          final address = (value ?? '').trim();
          if (address.isEmpty) return '거주지 주소를 입력해 주세요.';
          if (address.length > 200) return '거주지 주소는 200자 이내로 입력해 주세요.';
          return null;
        },
        onSaved: (value) => residence = (value ?? '').trim(),
      ),
      button('저장', () async {
        final form = formKey.currentState;
        if (form == null || !form.validate()) return;
        form.save();
        final saved = await command('drivers/residence', {
          'residence': residence,
        }, () {});
        if (!mounted || !saved) return;
        if (page == 'settings' && id == 'profile') back();
        message('거주지 주소를 저장했습니다.');
      }),
    ]);
  }

  Widget notificationSettings()=>stack([button('알림 권한 및 수신 설정',enablePush,secondary:true),if(pushStatus.isNotEmpty)notice(pushStatus),_Group([for(var i=0;i<4;i++)SwitchListTile(title:Text((admin?['새 상담 접수','배차 상태 변경','기사 문의','기타 알림']:['배차 요청','배차 확정·취소','작업 상태 변경','관리자 문의'])[i]),value:(s.data['notifications'] as List)[i] as bool,onChanged:busy?null:(v)=>restWorkflow?s.change(()=>(s.data['notifications'] as List)[i]=v):command('notifications/preferences',{'index':i,'enabled':v},()=>(s.data['notifications'] as List)[i]=v))]),]);
  bool get usesConnectedChat =>
      !developmentSession &&
      (widget.backend is AdminRestBackend ||
          widget.backend is DriverOnboardingBackend);

  Widget chatScreen(){
    if (usesConnectedChat) {
      return _ConnectedWorkflow(
        key: ValueKey(id),
        api: api,
        operation: admin && id.isEmpty ? 'chat/rooms' : 'chat/messages',
        threadId: id,
        reload: connectedReload,
        onThread: (driverId) => go('chat', item: driverId),
      );
    }
    if(admin&&id.isEmpty)return stack([TextField(decoration:const InputDecoration(labelText:'기사명 검색'),onChanged:(v)=>refresh(()=>search=v)),for(final d in s.drivers.where((d)=>text(d,'name').contains(search)))_Group([menu('${text(d,'name')} · ${text(d,'status')}','chat',item:text(d,'id'))]),if(s.drivers.isEmpty)empty('대화할 기사가 없습니다.')]);
    final readOnly = admin && s.find(s.drivers, id)['status'] != '활성';
    final messages = admin ? records((s.data['threads'] as Json)[id]) : s.messages;
    return form([
      if (readOnly) notice('비활성·탈퇴 기사의 과거 대화는 읽기 전용입니다.'),
      if (messages.isNotEmpty)
        _gapped(gap: 0, [
          for (final row in messages)
            _ChatMessageBubble(
              body: text(row, 'text'),
              sentAt: text(row, 'at'),
              outgoing: row['from'] == widget.role.name,
              status: text(row, 'status'),
              retryButton: !readOnly && row['status'] == '전송 실패'
                  ? button(
                      '재전송',
                      () => command(
                        'chat/retry',
                        {'threadId': id, 'messageId': text(row, 'id')},
                        () => s.retryMessage(id, text(row, 'id')),
                      ),
                      secondary: true,
                    )
                  : null,
            ),
        ]),
      if (messages.isEmpty) empty('대화 내역이 없습니다.'),
      if (!readOnly) ...[
        field('message', '메시지', lines: true),
        button('전송', () async {
          if (!(formKey.currentState?.validate() ?? false)) return;
          final body = value('message');
          if (await command(
            'chat/send',
            {'threadId': id, 'text': body},
            () => s.sendMessage(id, body),
          )) {
            controller('message').clear();
            message('저장했습니다.');
          }
        }),
      ],
    ]);
  }
  Widget exportScreen()=>stack([notice('현재 조회 조건에 해당하는 의뢰 ${filteredAdmin().length}건을 내보냅니다.'),dropdown('format','파일 형식',['CSV','XLSX'],initial:'CSV'),button('내보내기',()=>platformTask(()async{final rows=<List<String>>[['의뢰번호','고객명','연락처','주소','작업유형','상태','등록일'],for(final j in filteredAdmin())[for(final key in ['id','customer','phone','address','type','status','created'])text(j,key)]];final excel=value('format')=='XLSX';final bytes=excel?xlsxBytes(rows):Uint8List.fromList(utf8.encode('\uFEFF'+rows.map((r)=>r.map((v)=>'"${(RegExp(r'^[=+@-]').hasMatch(v)?"'$v":v).replaceAll('"','""')}"').join(',')).join('\r\n')));final name='올체크-의뢰목록.${excel?'xlsx':'csv'}';final mime=excel?'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet':'text/csv';if(!kIsWeb&&defaultTargetPlatform==TargetPlatform.android){await _native.invokeMethod<void>('saveFile',{'name':name,'mime':mime,'bytes':bytes});}else{final box=context.findRenderObject() as RenderBox?;await SharePlus.instance.share(ShareParams(files:[XFile.fromData(bytes,mimeType:mime)],fileNameOverrides:[name],sharePositionOrigin:box==null?null:box.localToGlobal(Offset.zero)&box.size));}}))]);
}
Uint8List xlsxBytes(List<List<String>> rows){
  String escape(String s)=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
  String column(int n){var result='';for(n++;n>0;n=n~/26){n--;result=String.fromCharCode(65+n%26)+result;}return result;}
  final sheet=StringBuffer('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');for(var i=0;i<rows.length;i++){sheet.write('<row r="${i+1}">');for(var j=0;j<rows[i].length;j++){sheet.write('<c r="${column(j)}${i+1}" t="inlineStr"><is><t xml:space="preserve">${escape(rows[i][j])}</t></is></c>');}sheet.write('</row>');}sheet.write('</sheetData></worksheet>');
  final files=<String,String>{'[Content_Types].xml':'<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>','_rels/.rels':'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>','xl/workbook.xml':'<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="의뢰 목록" sheetId="1" r:id="rId1"/></sheets></workbook>','xl/_rels/workbook.xml.rels':'<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>','xl/worksheets/sheet1.xml':sheet.toString()};
  int crc(List<int> bytes){var c=0xffffffff;for(final b in bytes){c^=b;for(var k=0;k<8;k++){c=(c>>>1)^((c&1)!=0?0xedb88320:0);}}return(c^0xffffffff)&0xffffffff;}
  final body=BytesBuilder(),central=BytesBuilder();var offset=0;for(final e in files.entries){final name=utf8.encode(e.key),data=utf8.encode(e.value),checksum=crc(data);final h=ByteData(30+name.length);h.setUint32(0,0x04034b50,Endian.little);h.setUint16(4,20,Endian.little);h.setUint16(6,0x800,Endian.little);h.setUint32(14,checksum,Endian.little);h.setUint32(18,data.length,Endian.little);h.setUint32(22,data.length,Endian.little);h.setUint16(26,name.length,Endian.little);h.buffer.asUint8List().setRange(30,30+name.length,name);body.add(h.buffer.asUint8List());body.add(data);final c=ByteData(46+name.length);c.setUint32(0,0x02014b50,Endian.little);c.setUint16(4,20,Endian.little);c.setUint16(6,20,Endian.little);c.setUint16(8,0x800,Endian.little);c.setUint32(16,checksum,Endian.little);c.setUint32(20,data.length,Endian.little);c.setUint32(24,data.length,Endian.little);c.setUint16(28,name.length,Endian.little);c.setUint32(42,offset,Endian.little);c.buffer.asUint8List().setRange(46,46+name.length,name);central.add(c.buffer.asUint8List());offset+=h.lengthInBytes+data.length;}final end=ByteData(22);end.setUint32(0,0x06054b50,Endian.little);end.setUint16(8,files.length,Endian.little);end.setUint16(10,files.length,Endian.little);end.setUint32(12,central.length,Endian.little);end.setUint32(16,offset,Endian.little);body.add(central.takeBytes());body.add(end.buffer.asUint8List());return body.takeBytes();
}
class _AudioPreview extends StatefulWidget {
  const _AudioPreview({required this.url});
  final String url;
  @override State<_AudioPreview> createState()=>_AudioPreviewState();
}
class _AudioPreviewState extends State<_AudioPreview> {
  final player=AudioPlayer();StreamSubscription<PlayerState>? subscription;bool playing=false;
  @override void initState(){super.initState();subscription=player.onPlayerStateChanged.listen((state){if(mounted)setState(()=>playing=state==PlayerState.playing);});}
  @override void dispose(){unawaited(subscription?.cancel());unawaited(player.dispose());super.dispose();}
  @override Widget build(BuildContext context)=>OutlinedButton.icon(icon:Icon(playing?Icons.pause:Icons.play_arrow),label:Text(playing?'녹음 일시정지':'녹음 원본 재생'),onPressed:()async{try{if(playing){await player.pause();return;}final uri=Uri.tryParse(widget.url);if(uri==null||!['https','http','data'].contains(uri.scheme))throw StateError('재생 가능한 녹음 주소가 없습니다.');if(uri.scheme=='data'){final data=UriData.fromUri(uri);await player.play(BytesSource(data.contentAsBytes()));}else{await player.play(UrlSource(widget.url));}}catch(_){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('녹음을 재생하지 못했습니다. 파일 주소·연결 상태를 확인해 주세요.')));}});
}
