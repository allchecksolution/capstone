part of '../allcheck_ui.dart';

const _minimumBeforePhotos = 2;
const _minimumAfterPhotos = 3;
const _maximumReportPhotos = 5;
const _reportPhotoRequirements =
    '작업 전 사진 $_minimumBeforePhotos~${_maximumReportPhotos}장과 '
    '작업 후 사진 $_minimumAfterPhotos~${_maximumReportPhotos}장을 첨부해 주세요.';

class _WorkReportPhoto {
  const _WorkReportPhoto(this.file, this.checksum, this.contentType);

  final XFile file;
  final String checksum;
  final String contentType;
}

class _WorkPhotoDraft {
  final photos = {
    'BEFORE': <String, _WorkReportPhoto>{},
    'AFTER': <String, _WorkReportPhoto>{},
  };
  final uploadedPhotoIds = <String, String>{};
  final uploadKeys = <String, String>{};

  void clear() {
    for (final phase in photos.values) {
      phase.clear();
    }
    uploadedPhotoIds.clear();
    uploadKeys.clear();
  }
}

class _WorkActions extends StatefulWidget {
  const _WorkActions({
    super.key,
    required this.api,
    required this.work,
    required this.photoDraft,
    required this.onChanged,
  });
  final FrontendBackend api;
  final Json work;
  final _WorkPhotoDraft photoDraft;
  final VoidCallback onChanged;
  @override
  State<_WorkActions> createState() => _WorkActionsState();
}

class _WorkActionsState extends State<_WorkActions> {
  final revisitReason = TextEditingController(),
      cancelReason = TextEditingController(),
      description = TextEditingController(),
      diagnosis = TextEditingController(),
      cost = TextEditingController();
  Map<String, Map<String, _WorkReportPhoto>> get photos =>
      widget.photoDraft.photos;
  final keys = <String, String>{};
  String cancellation = 'OTHER', error = '';
  String? reportProgress;
  bool busy = false;

  @override
  void dispose() {
    for (final c in [
      revisitReason,
      cancelReason,
      description,
      diagnosis,
      cost,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is ServiceFailure
              ? e.message
              : '처리하지 못했습니다. 다시 시도해 주세요.',
        );
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          reportProgress = null;
        });
      }
    }
  }

  Future<void> command(String op, Json values) =>
      run(() => sendCommand(op, values));

  Future<void> sendCommand(String op, Json values) async {
    final body = {'expectedVersion': widget.work['version'], ...values};
    final fingerprint = '$op/${jsonEncode(body)}';
    final photoDraft = widget.photoDraft;
    try {
      await widget.api.call(op, {
        'workId': widget.work['workId'],
        'body': body,
        'requestId': keys.putIfAbsent(fingerprint, uid),
      });
    } on ServiceFailure catch (e) {
      if (mounted && e.status == 409) widget.onChanged();
      rethrow;
    }
    if (op == 'work/cancel' || op == 'work/submit') photoDraft.clear();
    if (mounted) widget.onChanged();
  }

  Future<Uint8List> readPhoto(XFile file) async {
    final size = await file.length();
    if (size <= 0 || size > 10000000) {
      throw const ServiceFailure(400, '사진은 장당 10MB 이하로 선택해 주세요.');
    }
    return file.readAsBytes();
  }

  Future<void> addPhotos(String phase) => run(() async {
    const type = XTypeGroup(
      label: '사진',
      extensions: ['jpg', 'jpeg', 'png'],
      mimeTypes: ['image/jpeg', 'image/png'],
      uniformTypeIdentifiers: ['public.jpeg', 'public.png'],
    );
    final selected = photos[phase]!;
    final files = await _pickReportPhotos(
      type,
      limit: _maximumReportPhotos - selected.length,
    );
    if (!mounted || files.isEmpty) return;
    if (files.length > _maximumReportPhotos) {
      throw const ServiceFailure(400, '작업 전후 사진은 각각 최대 5장입니다.');
    }
    final additions = <String, _WorkReportPhoto>{};
    for (final file in files) {
      if (!mounted) return;
      final bytes = await readPhoto(file);
      final mime = bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xd8
          ? 'image/jpeg'
          : bytes.length >= 8 && bytes[0] == 137 && bytes[1] == 80
          ? 'image/png'
          : null;
      if (mime == null) {
        throw const ServiceFailure(400, 'JPEG 또는 PNG 사진을 선택해 주세요.');
      }
      final checksum = sha256.convert(bytes).toString();
      final key = '$phase/$checksum/${file.name}';
      additions[key] = _WorkReportPhoto(file, checksum, mime);
    }
    if ({...selected.keys, ...additions.keys}.length > _maximumReportPhotos) {
      throw const ServiceFailure(400, '작업 전후 사진은 각각 최대 5장입니다.');
    }
    if (mounted) setState(() => selected.addAll(additions));
  });

  Future<void> submitReport() => run(() async {
    final photoDraft = widget.photoDraft;
    final workDescription = description.text.trim();
    final diagnosisText = diagnosis.text.trim();
    final amount = int.tryParse(cost.text.trim());
    if (workDescription.isEmpty ||
        diagnosisText.isEmpty ||
        amount == null ||
        amount < 0) {
      throw const ServiceFailure(400, '작업 내용, 진단 결과, 원 단위 비용을 입력해 주세요.');
    }
    if (photos['BEFORE']!.length < _minimumBeforePhotos ||
        photos['AFTER']!.length < _minimumAfterPhotos) {
      throw const ServiceFailure(400, _reportPhotoRequirements);
    }

    final ids = {'BEFORE': <String>[], 'AFTER': <String>[]};
    final total = photos['BEFORE']!.length + photos['AFTER']!.length;
    var processed = 0;
    for (final phase in photos.keys) {
      for (final entry in photos[phase]!.entries.toList()) {
        if (!mounted) return;
        var id = photoDraft.uploadedPhotoIds[entry.key];
        if (id == null) {
          setState(() => reportProgress = '사진 업로드 중 (${processed + 1}/$total)');
          final photo = entry.value;
          final bytes = await readPhoto(photo.file);
          if (sha256.convert(bytes).toString() != photo.checksum) {
            throw ServiceFailure(
              400,
              '${photo.file.name} 파일이 변경됐습니다. 사진을 다시 추가해 주세요.',
            );
          }
          if (!mounted) return;
          final result = await widget.api.call('work/photo', {
            'workId': widget.work['workId'],
            'phase': phase,
            'bytes': bytes,
            'contentType': photo.contentType,
            'filename': photo.file.name,
            'requestId': photoDraft.uploadKeys.putIfAbsent(entry.key, uid),
          });
          id = photoDraft.uploadedPhotoIds[entry.key] =
              result['photoFileId'] as String;
        }
        ids[phase]!.add(id);
        processed++;
      }
    }
    if (!mounted) return;
    setState(() => reportProgress = '보고서 제출 중');
    await sendCommand('work/submit', {
      'workDescription': workDescription,
      'diagnosis': diagnosisText,
      'totalCost': amount,
      'beforePhotoIds': ids['BEFORE'],
      'afterPhotoIds': ids['AFTER'],
    });
  });

  Future<void> chooseRevisitTime(Object? scheduledAt) async {
    final current = DateTime.tryParse('${scheduledAt ?? ''}')?.toLocal();
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final initialDate = current != null && !current.isBefore(today)
        ? current
        : today;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: DateTime(math.max(initialDate.year, 2100), 12, 31),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay.now()
          : TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final planned = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    await command('work/revisit-plan', {
      'plannedRevisitAt': planned.toUtc().toIso8601String(),
    });
  }

  Widget input(
    TextEditingController controller,
    String label, {
    bool number = false,
    ValueChanged<String>? onChanged,
  }) => TextField(
    controller: controller,
    enabled: !busy,
    onChanged: onChanged,
    keyboardType: number ? TextInputType.number : TextInputType.text,
    decoration: InputDecoration(labelText: label),
  );

  Iterable<Widget> photoSelection(String phase) sync* {
    final selected = photos[phase]!;
    yield OutlinedButton(
      onPressed: busy || selected.length == _maximumReportPhotos
          ? null
          : () => addPhotos(phase),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.add_a_photo_outlined, size: 20),
          const SizedBox(width: _Space.sm),
          Flexible(
            child: Text(
              '작업 ${phase == 'BEFORE' ? '전' : '후'} 사진 여러 장 선택 (${selected.length}/$_maximumReportPhotos)',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
    for (final entry in selected.entries) {
      yield ListTile(
        tileColor: _Brand.mist,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(_Corner.control)),
        ),
        contentPadding: const EdgeInsets.only(left: 14, right: _Space.xs),
        leading: const Icon(Icons.image_outlined, color: _Brand.blue),
        title: Text(entry.value.file.name),
        trailing: IconButton(
          icon: const Icon(Icons.close),
          tooltip: '사진 제외',
          onPressed: busy
              ? null
              : () => setState(() => selected.remove(entry.key)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.work['workStatus'];
    final canTransition = widget.work['canTransition'] == true;
    final arrived = status == 'ARRIVED' && canTransition;
    final needsPhotos =
        arrived && photos['BEFORE']!.length < _minimumBeforePhotos;
    final plannedRevisit = records(
      widget.work['events'],
    ).lastOrNull?['plannedRevisitAt'];
    final next = const {
      'NOT_STARTED': 'EN_ROUTE',
      'EN_ROUTE': 'ARRIVED',
      'ARRIVED': 'IN_PROGRESS',
      'REVISIT_REQUIRED': 'EN_ROUTE',
    }[status];
    final hint = Theme.of(context).textTheme.bodySmall;
    return _gapped(gap: _Space.lg, [
      if (arrived)
        _Panel(
          title: '작업 전 사진',
          children: [
            Text(
              '현장 사진을 ${_minimumBeforePhotos}장 이상 첨부하면 작업을 시작할 수 있습니다. '
              '첨부한 사진은 보고서의 작업 전 사진에 포함됩니다.',
              style: hint,
            ),
            ...photoSelection('BEFORE'),
          ],
        ),
      if (canTransition && next != null)
        FilledButton(
          onPressed: busy || needsPhotos
              ? null
              : () => command('work/transition', {'targetStatus': next}),
          child: Text('${_ConnectedWorkflowState._workStatus(next)} 단계로 이동'),
        ),
      if (widget.work['canSubmitReport'] == true)
        _Panel(
          title: '보고서 작성',
          gap: 14,
          children: [
            Text(
              '$_reportPhotoRequirements 선택한 사진은 보고서 제출 시 한 번에 업로드됩니다.',
              style: hint,
            ),
            for (final phase in photos.keys) ...photoSelection(phase),
            const Divider(height: _Space.sm),
            input(description, '작업 내용'),
            input(diagnosis, '진단 결과'),
            input(cost, '작업 비용(원)', number: true),
            FilledButton(
              onPressed: busy ? null : submitReport,
              child: const Text(
                '보고서 제출 · 작업 완료 단계로 이동',
                textAlign: TextAlign.center,
              ),
            ),
            if (reportProgress case final progress?) ...[
              const LinearProgressIndicator(),
              Text(progress, style: hint),
            ],
          ],
        ),
      if (canTransition)
        _Group([
          ExpansionTile(
            title: const Text('작업 취소'),
            childrenPadding: _ConnectedWorkflowState._expandedPadding,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _gapped(gap: 14, [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    border: Border.all(color: _Brand.lineStrong),
                    borderRadius: BorderRadius.circular(_Corner.control),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: cancellation,
                      items: [
                        for (final e in {
                          'OTHER': '기타',
                          'SCHEDULE_CONFLICT': '일정 충돌',
                          'EQUIPMENT_UNAVAILABLE': '장비 문제',
                          'TRAVEL_ISSUE': '이동 문제',
                          'CUSTOMER_UNREACHABLE': '고객 연락 불가',
                        }.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: busy
                          ? null
                          : (v) => setState(() => cancellation = v!),
                    ),
                  ),
                ),
                input(cancelReason, '취소 사유'),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _Brand.danger,
                  ),
                  onPressed: busy
                      ? null
                      : () {
                          if (cancelReason.text.trim().isEmpty) {
                            setState(() => error = '취소 사유를 입력해 주세요.');
                            return;
                          }
                          command('work/cancel', {
                            'reasonCode': cancellation,
                            'reasonDetail': cancelReason.text.trim(),
                          });
                        },
                  child: const Text('작업 취소 확정'),
                ),
              ]),
            ],
          ),
        ]),
      if (canTransition && status == 'IN_PROGRESS')
        _Group([
          ExpansionTile(
            title: const Text('재방문 필요 (선택)'),
            childrenPadding: _ConnectedWorkflowState._expandedPadding,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _gapped(gap: 14, [
                input(
                  revisitReason,
                  '재방문 사유',
                  onChanged: (_) => setState(() {}),
                ),
                OutlinedButton(
                  onPressed: busy || revisitReason.text.trim().isEmpty
                      ? null
                      : () => run(() async {
                          await sendCommand('work/transition', {
                            'targetStatus': 'REVISIT_REQUIRED',
                            'reason': revisitReason.text.trim(),
                          });
                          if (mounted) revisitReason.clear();
                        }),
                  child: const Text('재방문 필요 단계로 이동'),
                ),
              ]),
            ],
          ),
        ]),
      if (canTransition && status == 'REVISIT_REQUIRED') ...[
        OutlinedButton(
          onPressed: busy ? null : () => chooseRevisitTime(plannedRevisit),
          child: Text(plannedRevisit == null ? '재방문 일정 등록' : '재방문 일정 변경'),
        ),
        if (plannedRevisit != null)
          TextButton(
            onPressed: busy
                ? null
                : () =>
                      command('work/revisit-plan', {'plannedRevisitAt': null}),
            child: const Text('재방문 일정 미정으로 변경'),
          ),
      ],
      if (error.isNotEmpty) _Notice(error, error: true),
    ]);
  }
}
