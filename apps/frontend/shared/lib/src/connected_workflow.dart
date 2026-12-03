part of '../allcheck_ui.dart';

class _ConnectedWorkflow extends StatefulWidget {
  const _ConnectedWorkflow({
    super.key,
    required this.api,
    required this.operation,
    this.threadId = '',
    this.onThread,
    this.onOpen,
    this.onWorkAssigned,
    this.workPhotoDraft,
    this.reload = 0,
  });

  final FrontendBackend api;
  final String operation;
  final String threadId;
  final void Function(String)? onThread;

  /// Opens a row's detail page; currently a driver's work by `workId`.
  final void Function(String)? onOpen;
  final void Function(String)? onWorkAssigned;
  final _WorkPhotoDraft? workPhotoDraft;

  /// Incremented by the shell's explicit refresh to reload the current query.
  final int reload;

  @override
  State<_ConnectedWorkflow> createState() => _ConnectedWorkflowState();
}

class _ConnectedWorkflowState extends State<_ConnectedWorkflow>
    with WidgetsBindingObserver {
  Timer? _clock;
  WebSocket? _socket;
  bool _connecting = false, _polling = false;
  int _epoch = 0;
  bool get _active =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  void _disconnect() {
    _epoch++;
    _socket?.close();
    _socket = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tick();
    } else {
      _disconnect();
    }
  }

  void _tick() {
    if (!mounted || !_active) return;
    if (widget.operation == 'chat/messages') {
      if (_socket == null) {
        unawaited(_connect());
      } else {
        _socket?.add(jsonEncode({'type': 'PING'}));
      }
    }
    unawaited(_poll());
  }

  Future<void> _connect() async {
    final backend = widget.api;
    if (_connecting || backend is! ChatConnection) return;
    final epoch = _epoch;
    _connecting = true;
    try {
      final socket = await (backend as ChatConnection).openChat(
        widget.threadId,
      );
      if (socket == null) return;
      if (!mounted || epoch != _epoch) {
        await socket.close();
        return;
      }
      _socket = socket;
      socket.listen(
        (frame) {
          if (mounted && epoch == _epoch && frame is String) {
            _handleChatFrame(frame);
          }
        },
        onDone: () {
          if (identical(_socket, socket)) _socket = null;
        },
        onError: (Object _) {},
        cancelOnError: false,
      );
    } catch (_) {
      // REST polling remains active during socket/network interruptions.
    } finally {
      _connecting = false;
    }
  }

  void _handleChatFrame(String frame) {
    try {
      final message = jsonDecode(frame);
      if (message is Map &&
          ['MESSAGE_CREATED', 'SUBSCRIBED'].contains(message['type'])) {
        unawaited(_poll());
      }
    } on FormatException {
      // The periodic REST query still catches up.
    }
  }

  Future<void> _poll() async {
    if (_polling || _sending) return;
    final previous = _result;
    final chat = widget.operation == 'chat/messages';
    final roomVersion = _chatRoomVersion;
    _polling = true;
    try {
      final fresh = chat ? await _syncChat() : await _load();
      // Cache incoming messages while the reader is scrolled up.
      if (mounted &&
          _active &&
          !_sending &&
          (chat
              ? roomVersion == _chatRoomVersion && !_readingHistory
              : identical(previous, _result))) {
        if (chat) {
          _showLatestChat(fresh);
        } else {
          setState(() {
            _result = Future.value(fresh);
          });
        }
      }
    } catch (_) {
      /* Keep the last page and retry on the next tick. */
    } finally {
      _polling = false;
    }
  }

  final _message = TextEditingController();
  final _chatScroll = ScrollController(keepScrollOffset: false);
  final _olderMessages = <Json>[];
  late Future<Json> _result;
  int _page = 1;
  String? _historyCursor;
  bool _loadingHistory = false, _historyFailed = false, _readingHistory = false;
  bool _sending = false;
  String? _readMarker;
  Json? _latestChat;
  Future<Json>? _chatSync;
  int _chatRoomVersion = 0;
  String? _draftKey, _draftText;
  String _sendError = '';
  final Map<String, String> _offerKeys = {};

  void _reload() {
    final result = _load();
    setState(() {
      _result = result;
    });
  }

  @override
  void initState() {
    super.initState();
    _chatScroll.addListener(_onChatScroll);
    _result = _load();
    WidgetsBinding.instance.addObserver(this);
    _clock = Timer.periodic(const Duration(seconds: 5), (_) => _tick());
    if (_active && widget.operation == 'chat/messages') unawaited(_connect());
  }

  /// The shell reuses this State when only the route's query changes, e.g.
  /// statistics → work list, so reload whenever the query or refresh changes.
  @override
  void didUpdateWidget(covariant _ConnectedWorkflow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final queryChanged =
        oldWidget.operation != widget.operation ||
        oldWidget.threadId != widget.threadId;
    if (!queryChanged && oldWidget.reload == widget.reload) return;
    if (queryChanged) {
      _disconnect();
      _readMarker = null;
      _latestChat = null;
      _chatSync = null;
      _chatRoomVersion++;
      _olderMessages.clear();
      _historyCursor = null;
      _loadingHistory = _historyFailed = _readingHistory = false;
      _page = 1;
      _sendError = '';
    }
    if (_readingHistory) {
      unawaited(_poll());
      return;
    }
    _result = _load();
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _disconnect();
    _message.dispose();
    _chatScroll.dispose();
    super.dispose();
  }

  void _showLatestChat(Json page) {
    setState(() {
      _result = Future.value(page);
    });
    unawaited(_markRead(page));
  }

  void _onChatScroll() {
    if (!_chatScroll.hasClients) return;
    final position = _chatScroll.position;
    if (!position.hasContentDimensions) return;
    final wasReadingHistory = _readingHistory;
    _readingHistory = position.extentBefore > 0;
    if (wasReadingHistory && !_readingHistory && !_sending) {
      if (_latestChat case final Json page) _showLatestChat(page);
    }
    if (position.extentAfter < 120 && !_historyFailed) {
      unawaited(_loadOlderChat());
    }
  }

  Future<void> _loadOlderChat() async {
    final cursor = _historyCursor;
    if (cursor == null || _loadingHistory) return;
    final roomVersion = _chatRoomVersion;
    setState(() {
      _loadingHistory = true;
      _historyFailed = false;
    });
    try {
      final page = await widget.api.call('chat/messages', {
        'threadId': widget.threadId,
        'before': cursor,
      });
      if (!mounted || roomVersion != _chatRoomVersion) return;
      final seen = {
        for (final message in records(_latestChat?['items']))
          message['messageId'],
        for (final message in _olderMessages) message['messageId'],
      };
      final older = records(
        page['items'],
      ).where((message) => seen.add(message['messageId'])).toList();
      final next = page['nextCursor'] as String?;
      setState(() {
        _olderMessages.addAll(older);
        _historyCursor = older.isNotEmpty && next != cursor ? next : null;
        _loadingHistory = false;
      });
    } catch (_) {
      if (!mounted || roomVersion != _chatRoomVersion) return;
      setState(() {
        _loadingHistory = false;
        _historyFailed = true;
      });
    }
  }

  Future<Json> _syncChat() {
    final running = _chatSync;
    if (running != null) return running;
    late final Future<Json> pending;
    pending = _fetchLatestChat().whenComplete(() {
      if (identical(_chatSync, pending)) _chatSync = null;
    });
    return _chatSync = pending;
  }

  Future<Json> _fetchLatestChat() async {
    final api = widget.api;
    final threadId = widget.threadId;
    final roomVersion = _chatRoomVersion;
    final previous = _latestChat;
    final existing = records(previous?['items']);
    final newest = existing.firstOrNull?['messageId'] as String?;
    if (newest == null) {
      final first = await api.call('chat/messages', {'threadId': threadId});
      if (mounted && roomVersion == _chatRoomVersion) {
        _latestChat = first;
        _historyCursor = first['nextCursor'] as String?;
      }
      return first;
    }

    final seen = {for (final message in existing) message['messageId']};
    final added = <Json>[];
    final cursors = {newest};
    var cursor = newest;
    var readOnly = previous!['readOnly'];
    while (mounted && roomVersion == _chatRoomVersion) {
      final page = await api.call('chat/messages', {
        'threadId': threadId,
        'after': cursor,
      });
      readOnly = page['readOnly'];
      for (final message in records(page['items'])) {
        if (seen.add(message['messageId'])) added.add(message);
      }
      final next = page['nextCursor'] as String?;
      if (next == null) {
        final updated = {
          ...previous,
          'items': [...added.reversed, ...existing],
          'readOnly': readOnly,
        };
        if (mounted && roomVersion == _chatRoomVersion) _latestChat = updated;
        return updated;
      }
      if (!cursors.add(next)) {
        throw const ServiceFailure(0, '대화 목록을 다시 불러와 주세요.');
      }
      cursor = next;
    }
    return previous;
  }

  Future<Json> _load() async {
    final operation = widget.operation;
    if (operation == 'chat/messages') {
      final roomVersion = _chatRoomVersion;
      final result = await _syncChat();
      if (mounted && roomVersion == _chatRoomVersion && !_readingHistory) {
        unawaited(_markRead(result));
      }
      return result;
    }
    final today = DateTime.now().toUtc().add(const Duration(hours: 9));
    String date(DateTime value) => value.toIso8601String().substring(0, 10);
    final thread = widget.threadId;
    final result = await widget.api.call(operation, {
      'page': _page,
      'threadId': thread,
      if (operation == 'dashboard/statistics') ...{
        'from': date(today.subtract(const Duration(days: 29))),
        'to': date(today),
      },
    });
    if (operation == 'driver/offer' &&
        mounted &&
        widget.threadId == thread &&
        result['viewedAt'] == null) {
      unawaited(
        _acknowledgeOffer(thread, received: result['receivedAt'] != null),
      );
    }
    return result;
  }

  /// Opening the newest page reads everything shown; the server keeps the
  /// position monotonic, so a repeated or older marker is harmless.
  Future<void> _markRead(Json page) async {
    final newest = records(page['items']).firstOrNull;
    if (page['readOnly'] == true || newest == null) return;
    final roomVersion = _chatRoomVersion;
    final marker = text(newest, 'messageId');
    if (marker == _readMarker) return;
    try {
      await widget.api.call('chat/read', {
        'threadId': widget.threadId,
        'lastReadMessageId': marker,
      });
      if (mounted && roomVersion == _chatRoomVersion) _readMarker = marker;
    } catch (_) {
      // Unread counts recover on the next successful open.
    }
  }

  Future<void> _send() async {
    if (_sending) return;
    final body = _message.text.trim();
    if (body.isEmpty) return;
    if (_draftText != body) {
      _draftText = body;
      _draftKey = uid();
    }
    setState(() {
      _sending = true;
      _sendError = '';
    });
    final roomVersion = _chatRoomVersion;
    try {
      await widget.api.call('chat/send', {
        'threadId': widget.threadId,
        'text': body,
        'requestId': _draftKey,
      });
      try {
        await _chatSync;
      } catch (_) {
        // The send succeeded. Loading again will retry the history request.
      }
      if (!mounted || roomVersion != _chatRoomVersion) return;
      _message.clear();
      _draftKey = _draftText = null;
      if (_chatScroll.hasClients) _chatScroll.jumpTo(0);
      _reload();
    } catch (error) {
      if (mounted && roomVersion == _chatRoomVersion) {
        setState(
          () => _sendError = error is ServiceFailure
              ? error.message
              : '전송에 실패했습니다.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _acknowledgeOffer(
    String offerId, {
    required bool received,
  }) async {
    try {
      if (!received)
        await widget.api.call('offer/received', {'offerId': offerId});
      if (mounted && widget.threadId == offerId)
        await widget.api.call('offer/viewed', {'offerId': offerId});
    } catch (_) {
      // The next detail refresh can retry the acknowledgement.
    }
  }

  Future<void> _followUp(Json request, String decision, String label) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label 처리할까요?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('닫기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('확인'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted || _sending) return;
    final body = {
      'expectedVersion': request['version'],
      'target': request['followUpTarget'],
      'decision': decision,
    };
    final key = jsonEncode(body);
    setState(() {
      _sending = true;
      _sendError = '';
    });
    try {
      await widget.api.call('dashboard/follow-up', {
        'threadId': request['requestId'],
        'body': body,
        'requestId': _offerKeys.putIfAbsent(key, uid),
      });
      _offerKeys.remove(key);
      if (mounted) _reload();
    } catch (error) {
      if (mounted)
        setState(() {
          _sendError = error is ServiceFailure
              ? error.message
              : '후속 조치에 실패했습니다.';
          if (error is ServiceFailure && error.status == 409) _result = _load();
        });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _respond(Json offer, String response) async {
    if (_sending) return;
    final id = text(offer, 'offerId');
    final key = '$id/$response';
    setState(() {
      _sending = true;
      _sendError = '';
    });
    try {
      final result = await widget.api.call('driver/respond', {
        'offerId': id,
        'response': response,
        'requestId': _offerKeys.putIfAbsent(key, uid),
      });
      _offerKeys.remove(key);
      if (!mounted) return;
      final workId = result['resourceId'];
      if (response == 'ACCEPT' &&
          workId is String &&
          widget.onWorkAssigned != null) {
        widget.onWorkAssigned!(workId);
      } else {
        _reload();
      }
    } catch (error) {
      if (mounted)
        setState(() {
          _sendError = error is ServiceFailure
              ? error.message
              : '배차 응답에 실패했습니다.';
          if (error is ServiceFailure && error.status == 409) _result = _load();
        });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _chatThread(Json data) {
    final latest = records(data['items']);
    final messageCount = latest.length + _olderMessages.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: messageCount == 0
              ? const Center(child: Text('대화 내역이 없습니다.'))
              : NotificationListener<OverscrollNotification>(
                  onNotification: (event) {
                    if (event.overscroll > 0 && !_historyFailed) {
                      unawaited(_loadOlderChat());
                    }
                    return false;
                  },
                  child: ListView.builder(
                    controller: _chatScroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    // Older pages extend the list above the current viewport.
                    reverse: true,
                    itemCount:
                        messageCount +
                        (_loadingHistory || _historyFailed ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == messageCount) {
                        return Center(
                          child: _historyFailed
                              ? TextButton(
                                  onPressed: _loadOlderChat,
                                  child: const Text('이전 메시지 다시 불러오기'),
                                )
                              : const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      semanticsLabel: '이전 메시지를 불러오는 중',
                                    ),
                                  ),
                                ),
                        );
                      }
                      final row = index < latest.length
                          ? latest[index]
                          : _olderMessages[index - latest.length];
                      return _ChatMessageBubble(
                        body: text(row, 'body'),
                        sentAt: text(row, 'sentAt'),
                        outgoing:
                            row['sender'] ==
                            (widget.api is AdminRestBackend
                                ? 'ADMIN'
                                : 'DRIVER'),
                      );
                    },
                  ),
                ),
        ),
        if (data['readOnly'] == true)
          const _Notice('읽기 전용 대화입니다.')
        else
          Padding(
            padding: const EdgeInsets.only(top: _Space.md),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _message,
                    enabled: !_sending,
                    maxLength: 2000,
                    // The counter only appears when the limit is close.
                    buildCounter:
                        (
                          context, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => currentLength > 1800
                        ? Text('$currentLength / $maxLength')
                        : null,
                    decoration: const InputDecoration(labelText: '메시지'),
                  ),
                ),
                const SizedBox(width: _Space.md),
                FilledButton(
                  onPressed: _sending ? null : _send,
                  child: const Text('전송'),
                ),
              ],
            ),
          ),
        if (_sendError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: _Space.sm),
            child: _Notice(_sendError, error: true),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    key: ValueKey('${widget.operation}/${widget.threadId}'),
    future: _result,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done &&
          !snapshot.hasData) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: _Space.xxxl),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error;
        return _gapped([
          _Notice(
            error is ServiceFailure ? error.message : '조회에 실패했습니다.',
            error: true,
          ),
          OutlinedButton(onPressed: _reload, child: const Text('다시 조회')),
        ]);
      }
      final data = snapshot.data ?? {};
      return switch (widget.operation) {
        'chat/messages' => _chatThread(data),
        'driver/work' => _workDetail(data),
        'dashboard/request' => _requestDetail(data),
        'driver/offer' => _offerDetail(data),
        'driver/statistics' => _driverStatistics(data),
        'work/report-detail' => _reportDetail(data),
        'dashboard/statistics' => _dashboardStatistics(data),
        _ => _list(data),
      };
    },
  );

  Widget _offerDetail(Json data) => _gapped(gap: _Space.lg, [
    _Panel(
      children: [
        _divided([
          _row('작업 유형', _workTypes[data['workType']] ?? ''),
          _row('방문 지역', text(data, 'addressArea')),
          if (data['distanceMeters'] case final num distance)
            _row('직선 거리', '${(distance / 1000).toStringAsFixed(1)} km'),
          _row('증상', text(data, 'symptoms')),
          _row('방문 일정', _visitWindow(data)),
          if (text(data, 'notes').isNotEmpty) _row('특이사항', text(data, 'notes')),
          _row('응답 기한', _dateTime(data['expiresAt'])),
          if (data['canRespond'] != true) _row('배차 상태', _offerStatus(data)),
        ]),
      ],
    ),
    if (data['canRespond'] == true) _responseButtons(data),
    if (_sendError.isNotEmpty) _Notice(_sendError, error: true),
  ]);

  Widget _responseButtons(Json offer) => _decision(
    secondary: OutlinedButton(
      onPressed: _sending ? null : () => _respond(offer, 'REJECT'),
      child: const Text('거절'),
    ),
    primary: FilledButton(
      onPressed: _sending ? null : () => _respond(offer, 'ACCEPT'),
      child: const Text('수락'),
    ),
  );

  Widget _driverStatistics(Json data) {
    final types = records(data['workTypes']);
    return _gapped([
      _AutoGrid(
        minWidth: 88,
        children: [
          for (final e in const {
            'assignments': '배정',
            'completed': '완료',
            'cancelled': '취소',
          }.entries)
            _Stat(e.value, text(data, e.key, '-')),
        ],
      ),
      _Stat(
        '월별 정산금 합계',
        data['settlementTotalKrw'] == null
            ? '—'
            : _formatWon(text(data, 'settlementTotalKrw')),
      ),
      if (types.isNotEmpty)
        _Panel(
          children: [
            _divided([
              for (final type in types)
                _CountRow(
                  _workTypes[type['workType']] ?? text(type, 'workType'),
                  '${text(type, 'count', '0')}건',
                ),
            ]),
          ],
        ),
    ]);
  }

  Widget _reportDetail(Json data) {
    final latest = data['latest'] as Json? ?? {};
    final photos = [
      for (final phase in ['beforePhotoIds', 'afterPhotoIds'])
        for (final photo in strings(data[phase]).indexed)
          OutlinedButton(
            onPressed: () => _photo(data, photo.$2),
            child: Text(
              '작업 ${phase == 'beforePhotoIds' ? '전' : '후'} 사진 ${photo.$1 + 1}',
            ),
          ),
    ];
    return _gapped(gap: _Space.lg, [
      _Panel(children: [_divided(_reportContent(latest))]),
      if (photos.isNotEmpty) _AutoGrid(children: photos),
      _Group([
        ExpansionTile(
          title: const Text('원본 및 수정 이력'),
          childrenPadding: _expandedPadding,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('최초 제출 원본', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: _Space.md),
            _divided(_reportContent(data['original'] as Json? ?? {})),
            for (final revision in records(data['revisions'])) ...[
              const Divider(height: _Space.xxxl, color: _Brand.lineStrong),
              _divided(_reportRevision(revision)),
            ],
          ],
        ),
      ]),
      if (widget.api is AdminRestBackend)
        OutlinedButton(
          onPressed: _sending ? null : () => _revise(data, latest),
          child: const Text('보고서 수정'),
        ),
      if (_sendError.isNotEmpty) _Notice(_sendError, error: true),
    ]);
  }

  Widget _refreshControl() => _reloadButton(
    _sending
        ? null
        : () => setState(() {
            _page = 1;
            _result = _load();
          }),
  );

  Widget _dashboardStatistics(Json data) => _gapped([
    _refreshControl(),
    Text('최근 30일 작업 통계 · 한국시간', style: Theme.of(context).textTheme.titleMedium),
    if (data['metrics'] case final Json metrics) ...[
      _AutoGrid(
        children: [
          for (final entry in const {
            'totalRequests': '전체 의뢰',
            'openRequests': '진행 중',
            'completedRequests': '완료',
            'cancelledRequests': '취소',
          }.entries)
            _Stat(entry.value, text(metrics, entry.key, '-')),
        ],
      ),
      _Stat('총 작업비', _formatWon(text(metrics, 'totalCostKrw', '0'))),
    ] else
      const _EmptyState('조회 기간에 의뢰가 없습니다.'),
    if (_sendError.isNotEmpty) _Notice(_sendError, error: true),
  ]);

  Widget _list(Json data) {
    final items = records(data['items']);
    final rooms = widget.operation == 'chat/rooms';
    return _gapped([
      if (!rooms) _refreshControl(),
      if (rooms) const _Notice('새 대화는 기사 관리에서 기사를 선택해 시작할 수 있습니다.'),
      if (items.isEmpty) const _EmptyState('조회 결과가 없습니다.'),
      for (final row in items)
        switch (widget.operation) {
          'chat/rooms' => _roomCard(row),
          'driver/offers' => _offerCard(row),
          'work/reports' => _ListCard(
            title: text(row, 'workId'),
            lines: [
              _MetaLine(Icons.schedule_rounded, _dateTime(row['submittedAt'])),
            ],
            onTap: () => widget.onOpen?.call(text(row, 'reportId')),
          ),
          'driver/works' || 'driver/history' => _workCard(row),
          _ => _requestCard(row),
        },
      if (_page > 1 || data['hasNext'] == true)
        _pager(
          previous: TextButton(
            onPressed: _page > 1
                ? () => setState(() {
                    _page--;
                    _result = _load();
                  })
                : null,
            child: const Text('이전'),
          ),
          label: '$_page',
          next: TextButton(
            onPressed: data['hasNext'] == true
                ? () => setState(() {
                    _page++;
                    _result = _load();
                  })
                : null,
            child: const Text('다음'),
          ),
        ),
      if (_sendError.isNotEmpty) _Notice(_sendError, error: true),
    ]);
  }

  Widget _roomCard(Json row) {
    final driver = row['driver'] as Json;
    final unread = int.tryParse(text(row, 'unreadCount')) ?? 0;
    return _ListCard(
      leading: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: _Brand.danger,
        label: Text('$unread'),
        child: _Avatar(text(driver, 'name')),
      ),
      title: text(driver, 'name'),
      lines: [
        Text(
          text(row['lastMessage'] as Json, 'body'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      onTap: () => widget.onThread!(text(driver, 'driverId')),
    );
  }

  Widget _offerCard(Json row) {
    final type = Theme.of(context).textTheme;
    return _Panel(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(text(row, 'addressArea'), style: type.titleMedium),
            ),
            TextButton(
              onPressed: () => widget.onOpen?.call(text(row, 'offerId')),
              child: const Text('제안 상세'),
            ),
          ],
        ),
        Text(text(row, 'symptoms')),
        _MetaLine(Icons.event_rounded, _visitWindow(row)),
        if (row['canRespond'] == true)
          _responseButtons(row)
        else
          _statusLine(_offerStatus(row)),
      ],
    );
  }

  Widget _workCard(Json row) => _ListCard(
    status: _StatusPill(_workStatus(text(row, 'workStatus'))),
    title: text(row, 'address'),
    lines: [
      Text(text(row, 'symptoms')),
      _MetaLine(Icons.event_rounded, '방문 ${_visitWindow(row)}'),
    ],
    onTap: widget.onOpen == null
        ? null
        : () => widget.onOpen!(text(row, 'workId')),
  );

  Widget _requestCard(Json row) {
    final status = row['requestStatus'] != null
        ? _requestStatus(text(row, 'requestStatus'))
        : _workStatus(text(row, 'workStatus'));
    return _ListCard(
      status: status.isEmpty ? null : _StatusPill(status),
      title: text(row, 'address'),
      lines: [
        Text(
          row['cancellation'] is Json
              ? text(row['cancellation'] as Json, 'reasonDetail')
              : text(row, 'symptoms'),
        ),
      ],
      onTap: widget.onOpen == null
          ? null
          : () => widget.onOpen!(text(row, 'requestId')),
    );
  }

  static const _expandedPadding = EdgeInsets.fromLTRB(
    _Space.xl,
    _Space.xs,
    _Space.xl,
    _Space.xl,
  );

  Widget _statusLine(String status) =>
      Align(alignment: Alignment.centerLeft, child: _StatusPill(status));

  /// A labelled status that stays readable at large text sizes.
  Widget _statusRow(String label, String status) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: _Space.sm),
      _StatusPill(status),
    ],
  );

  /// Position on the check rail; a cancelled work has no rail.
  static int? _workStage(String status) => switch (status) {
    'NOT_STARTED' => 0,
    'EN_ROUTE' => 1,
    'ARRIVED' => 2,
    'IN_PROGRESS' || 'REVISIT_REQUIRED' => 3,
    'WORK_DONE' => _workSteps.length,
    _ => null,
  };

  Widget _progress(Json work, String label) {
    final status = text(work, 'workStatus');
    return _gapped(gap: _Space.lg, [
      _statusRow(label, _workStatus(status)),
      if (_workStage(status) case final stage?)
        _CheckRail(
          steps: _workSteps,
          current: stage,
          attention: status == 'REVISIT_REQUIRED',
        ),
    ]);
  }

  static const _workStatuses = {
    'NOT_STARTED': '출발 전',
    'EN_ROUTE': '이동 중',
    'ARRIVED': '현장 도착',
    'IN_PROGRESS': '작업 중',
    'REVISIT_REQUIRED': '재방문 필요',
    'WORK_DONE': '작업 완료',
    'CANCELLED': '작업 취소',
  };
  static const _requestStatuses = {
    'OPEN': '미배정',
    'ACCEPTED': '배정됨',
    'FOLLOW_UP_REQUIRED': '후속 조치 필요',
    'COMPLETED': '완료',
    'CANCELLED': '취소',
  };
  static const _dispatchStatuses = {
    'SEARCHING': '후보 검색 중',
    'OFFERING': '응답 대기',
    'ASSIGNED': '배정 완료',
    'NO_CANDIDATES': '조건에 맞는 기사가 없어요',
    'SEARCH_FAILED': '기사 후보 검색에 실패했어요',
    'DELIVERY_FAILED': '배차 요청을 전달하지 못했어요',
    'NO_ACCEPT': '배차를 수락한 기사가 없어요',
    'ROUND_CLOSED': '응답 기한이 종료됐어요',
    'WORK_CANCELLED': '기사가 배정을 취소했어요',
  };
  static const _offerStatuses = {
    'PENDING': '응답 대기',
    'ACCEPTED': '수락',
    'REJECTED': '거절',
    'EXPIRED': '응답 기한 종료',
    'RESPONSE_CLOSED': '응답 마감',
  };
  static const _workTypes = {
    'BLOCKAGE': '막힘',
    'EXTERIOR_LEAK': '외벽 누수',
    'INTERIOR_LEAK': '내벽 누수',
    'BOILER': '보일러',
    'WATERPROOFING': '방수',
  };

  static String _workStatus(String value) => _workStatuses[value] ?? value;
  static String _requestStatus(String value) =>
      _requestStatuses[value] ?? value;
  static String _offerStatus(Json offer) {
    final status = text(offer, 'offerStatus', text(offer, 'status'));
    if (status == 'PENDING' && offer['deliveryStatus'] == 'FAILED') {
      return '전달 실패';
    }
    return _offerStatuses[status] ?? '상태 확인 필요';
  }

  static String _dateTime(Object? value, {bool inSeoul = false}) {
    final timestamp = DateTime.tryParse('${value ?? ''}');
    if (timestamp == null) return '-';
    final parsed = inSeoul
        ? timestamp.toUtc().add(const Duration(hours: 9))
        : timestamp.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${parsed.year}-${two(parsed.month)}-${two(parsed.day)} '
        '${two(parsed.hour)}:${two(parsed.minute)}';
  }

  static String _visitWindow(Json row) {
    final from = _dateTime(row['desiredVisitFrom']);
    final to = _dateTime(row['desiredVisitTo']);
    // Same-day windows only repeat the time on the right-hand side.
    return from.length == 16 &&
            to.length == 16 &&
            from.substring(0, 10) == to.substring(0, 10)
        ? '$from ~ ${to.substring(11)}'
        : '$from ~ $to';
  }

  Widget _row(String label, String value) =>
      _InfoRow(label, value.isEmpty ? '-' : value, selectable: true);

  static const _reportFields = {
    'workDescription': '작업 내용',
    'diagnosis': '진단 결과',
    'totalCost': '작업 비용(원)',
  };

  List<Widget> _reportContent(Json data) => [
    for (final field in _reportFields.entries)
      _row(field.value, text(data, field.key)),
  ];

  List<Widget> _reportRevision(Json revision) {
    final before = revision['before'] as Json? ?? {};
    final after = revision['after'] as Json? ?? {};
    return [
      _row('수정 버전', text(revision, 'version')),
      _row('수정자 ID', text(revision, 'adminId')),
      _row('수정 시각(한국시간)', _dateTime(revision['revisedAt'], inSeoul: true)),
      _row('수정 사유', text(revision, 'reason')),
      for (final field in _reportFields.entries)
        if (text(before, field.key) != text(after, field.key))
          _row(
            field.value,
            '수정 전 ${text(before, field.key, '-')}\n'
            '수정 후 ${text(after, field.key, '-')}',
          ),
    ];
  }

  Future<void> _photo(Json report, String id) async {
    try {
      final grant = await widget.api.call('work/photo-access', {
        'workId': report['workId'],
        'photoId': id,
      });
      final uri = Uri.parse(grant['downloadUrl'] as String);
      if (uri.scheme != 'https' || uri.host.isEmpty || grant['method'] != 'GET')
        throw const FormatException();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          content: Image.network(
            uri.toString(),
            errorBuilder: (_, __, ___) => const Text('사진을 다시 열어 주세요.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _sendError = '사진을 열지 못했습니다.');
    }
  }

  Future<void> _revise(Json report, Json latest) async {
    final changes = <String, dynamic>{};
    String reason = '';
    final body = await showDialog<Json>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('보고서 수정'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final e in _reportFields.entries)
                  TextFormField(
                    initialValue: text(latest, e.key),
                    decoration: InputDecoration(labelText: e.value),
                    onChanged: (v) => refresh(() {
                      if (v.trim() == text(latest, e.key)) {
                        changes.remove(e.key);
                      } else {
                        changes[e.key] = e.key == 'totalCost'
                            ? int.tryParse(v.trim())
                            : v.trim();
                      }
                    }),
                  ),
                TextField(
                  decoration: const InputDecoration(labelText: '수정 사유'),
                  onChanged: (v) => refresh(() => reason = v.trim()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('닫기'),
            ),
            FilledButton(
              onPressed:
                  reason.isEmpty ||
                      changes.isEmpty ||
                      changes.values.any(
                        (v) => v == null || v == '' || v is int && v < 0,
                      )
                  ? null
                  : () => Navigator.pop(context, {
                      'expectedVersion': report['version'],
                      'changes': changes,
                      'reason': reason,
                    }),
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    );
    if (body == null || !mounted) return;
    setState(() {
      _sending = true;
      _sendError = '';
    });
    try {
      await widget.api.call('work/revise', {
        'reportId': report['reportId'],
        'body': body,
        'requestId': _offerKeys.putIfAbsent(jsonEncode(body), uid),
      });
      if (mounted) _reload();
    } catch (e) {
      if (mounted)
        setState(
          () =>
              _sendError = e is ServiceFailure ? e.message : '보고서를 수정하지 못했습니다.',
        );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _requestDetail(Json history) {
    final request = history['request'];
    if (request is! Json) {
      return OutlinedButton(onPressed: _reload, child: const Text('의뢰 다시 조회'));
    }
    final rounds = records(history['rounds']);
    final currentWork = rounds
        .where((round) => round['work'] is Json)
        .map((round) => round['work'] as Json)
        .where(
          (work) =>
              work['workId'] == request['currentWorkId'] &&
              work['workStatus'] != 'CANCELLED',
        )
        .firstOrNull;
    return _gapped(gap: _Space.lg, [
      _Panel(
        gap: _Space.lg,
        children: [
          _statusRow('의뢰 상태', _requestStatus(text(request, 'requestStatus'))),
          Text(
            text(request, 'address'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ],
      ),
      if (currentWork != null)
        _Panel(
          gap: _Space.lg,
          children: [
            _progress(currentWork, '작업 진행 상태'),
            const Divider(),
            _divided([
              _row('담당 기사 번호', text(currentWork, 'driverId')),
              ..._revisitInfo(currentWork),
            ]),
          ],
        ),
      _Panel(
        children: [
          _divided([
            _row('증상', text(request, 'symptoms')),
            _row('방문 일정', _visitWindow(request)),
            _row('고객 연락처', text(request, 'contactPhone')),
            _row('특이사항', text(request, 'notes')),
          ]),
        ],
      ),
      if (request['followUpTarget'] is Json)
        _Panel(
          children: [
            _row(
              '후속 조치 사유',
              _dispatchStatuses[request['followUpReason']] ?? '상세 확인 필요',
            ),
            _decision(
              secondary: OutlinedButton(
                onPressed: _sending
                    ? null
                    : () => _followUp(request, 'CANCEL_REQUEST', '의뢰 취소'),
                child: const Text('의뢰 취소'),
              ),
              primary: FilledButton(
                onPressed: _sending
                    ? null
                    : () => _followUp(request, 'REDISPATCH', '재배차'),
                child: const Text('재배차'),
              ),
            ),
          ],
        ),
      if (_sendError.isNotEmpty) _Notice(_sendError, error: true),
      if (rounds.isNotEmpty)
        _Group([
          ExpansionTile(
            key: ValueKey('dispatch-history/${request['requestId']}'),
            title: const Text('배차 이력'),
            childrenPadding: _expandedPadding,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, round) in rounds.indexed) ...[
                if (index > 0)
                  const Divider(height: _Space.xxxl, color: _Brand.lineStrong),
                _divided([
                  _row(
                    '${index + 1}차 배차',
                    _dispatchStatuses[round['status']] ?? '상태 확인 필요',
                  ),
                  _row('검색 반경', '${text(round, 'radiusKm')} km'),
                  _row('배차 시작', _dateTime(round['createdAt'])),
                  if (round['work'] case final Json work) ...[
                    _row('기사 번호', text(work, 'driverId')),
                    _row('작업 상태', _workStatus(text(work, 'workStatus'))),
                    if (work['cancellation'] case final Json cancellation)
                      _row('취소 사유', text(cancellation, 'reasonDetail')),
                  ],
                  for (final offer in records(round['offers'])) ...[
                    _row(
                      '기사 ${text(offer, 'driverId')} 제안',
                      _offerStatus(offer),
                    ),
                    _row('푸시 전달', switch (offer['deliveryStatus']) {
                      'PENDING' => '전송 대기',
                      'PROVIDER_ACCEPTED' => '푸시 서비스 접수',
                      'FAILED' => '전송 실패',
                      _ => '상태 확인 필요',
                    }),
                    _row(
                      '기기 수신',
                      offer['receivedAt'] == null
                          ? '미확인'
                          : _dateTime(offer['receivedAt']),
                    ),
                    _row(
                      '제안 열람',
                      offer['viewedAt'] == null
                          ? '미확인'
                          : _dateTime(offer['viewedAt']),
                    ),
                  ],
                ]),
              ],
              for (final decision in records(history['followUpDecisions'])) ...[
                const Divider(height: _Space.xxxl, color: _Brand.lineStrong),
                _row(
                  decision['decision'] == 'REDISPATCH' ? '재배차 결정' : '의뢰 취소 결정',
                  _dateTime(decision['decidedAt']),
                ),
              ],
            ],
          ),
        ]),
    ]);
  }

  Iterable<Widget> _revisitInfo(Json work) sync* {
    if (work['workStatus'] != 'REVISIT_REQUIRED') return;
    final event = records(work['events']).lastOrNull;
    if (event == null) return;
    yield _row('재방문 사유', text(event, 'reason'));
    yield _row(
      '재방문 예정',
      event['plannedRevisitAt'] == null
          ? '미정'
          : _dateTime(event['plannedRevisitAt']),
    );
  }

  Widget _workDetail(Json work) {
    final phone = work['contactPhone'] as String?;
    final photoDraft = widget.workPhotoDraft;
    final type = Theme.of(context).textTheme;
    final revisit = _revisitInfo(work).toList();
    return _gapped(gap: _Space.lg, [
      _reloadButton(_reload),
      _Panel(
        gap: _Space.lg,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _StatusPill.tag(
              _workTypes[text(work, 'workType')] ??
                  text(work, 'workType', '작업'),
            ),
          ),
          SelectableText(text(work, 'address', '-'), style: type.titleLarge),
          _progress(work, '진행 상태'),
        ],
      ),
      if (revisit.isNotEmpty) _Panel(children: [_divided(revisit)]),
      _Panel(
        children: [
          _divided([
            _row('방문 일정', _visitWindow(work)),
            _InfoRow(
              '고객 연락처',
              phone ?? '완료·취소된 작업은 연락처를 표시하지 않습니다.',
              selectable: true,
              trailing: phone == null
                  ? null
                  : IconButton.filledTonal(
                      tooltip: '연락처 복사',
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: phone));
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('연락처를 복사했습니다.')),
                          );
                        }
                      },
                    ),
            ),
            _row('증상', text(work, 'symptoms')),
            _row('특이사항', text(work, 'notes')),
            _row('배정 시각', _dateTime(work['assignedAt'])),
          ]),
        ],
      ),
      if (work['reportId'] is String)
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 62),
            padding: _tilePadding,
          ),
          onPressed: () => widget.onOpen?.call(text(work, 'reportId')),
          child: const _TileLabel(Icons.description_outlined, '작업 보고서'),
        ),
      if (photoDraft != null &&
          (work['canTransition'] == true || work['canSubmitReport'] == true))
        _WorkActions(
          key: ValueKey(widget.threadId),
          work: work,
          api: widget.api,
          photoDraft: photoDraft,
          onChanged: _reload,
        ),
    ]);
  }
}

class _ChatMessageBubble extends StatelessWidget {
  const _ChatMessageBubble({
    required this.body,
    required this.sentAt,
    required this.outgoing,
    this.status = '',
    this.retryButton,
  });

  final String body;
  final String sentAt;
  final bool outgoing;
  final String status;
  final Widget? retryButton;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final time = DateTime.tryParse(
      sentAt,
    )?.toUtc().add(const Duration(hours: 9));
    final timestamp = time == null
        ? ''
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    const round = Radius.circular(_Corner.panel);
    const tail = Radius.circular(6);
    return Semantics(
      label: outgoing ? '내가 보낸 메시지' : '받은 메시지',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: _Space.xs),
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: outgoing ? Alignment.centerRight : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.8),
              child: Column(
                crossAxisAlignment: outgoing
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: outgoing ? colors.primary : _Brand.surface,
                      border: outgoing ? null : Border.all(color: _Brand.line),
                      borderRadius: BorderRadius.only(
                        topLeft: round,
                        topRight: round,
                        bottomLeft: outgoing ? round : tail,
                        bottomRight: outgoing ? tail : round,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      child: Text(
                        body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: outgoing ? colors.onPrimary : _Brand.ink,
                        ),
                      ),
                    ),
                  ),
                  if (timestamp.isNotEmpty)
                    Text(timestamp, style: theme.textTheme.labelSmall),
                  if (status.isNotEmpty)
                    Text(status, style: theme.textTheme.labelSmall),
                  if (retryButton != null) retryButton!,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
