import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/group_client.dart';
import '../services/recruitment_talk_api.dart';
import 'group_widgets.dart';

class RecruitmentTalkScreen extends StatefulWidget {
  const RecruitmentTalkScreen({
    super.key,
    required this.api,
    required this.title,
  });
  final RecruitmentTalkApi api;
  final String title;

  @override
  State<RecruitmentTalkScreen> createState() => _RecruitmentTalkScreenState();
}

class _RecruitmentTalkScreenState extends State<RecruitmentTalkScreen> {
  final _input = TextEditingController();
  late Future<RecruitmentTalk> _first = _load();
  late final Timer _refresh;
  RecruitmentTalk? _talk;
  List<TalkMessage> _messages = [];
  bool _hasEarlier = false;
  bool _busy = false;
  bool _polling = false;
  int _version = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(seconds: 10), (_) => _poll());
  }

  @override
  void dispose() {
    _refresh.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<RecruitmentTalk> _load() async {
    final talk = await widget.api.view();
    if (mounted) setState(() => _show(talk));
    return talk;
  }

  /// 최신 묶음을 반영하되, 이미 불러온 이전 대화는 유지합니다.
  void _show(RecruitmentTalk talk) {
    _version++;
    final latest = talk.messages;
    final full = latest.length >= RecruitmentTalk.pageSize;
    final earlier = full
        ? _messages.where((message) => message.id < latest.first.id).toList()
        : const <TalkMessage>[];
    if (earlier.isEmpty) _hasEarlier = full;
    _talk = talk;
    _messages = [...earlier, ...latest];
  }

  Future<void> _poll() async {
    final state = WidgetsBinding.instance.lifecycleState;
    if (_busy ||
        _polling ||
        _talk == null ||
        (state != null && state != AppLifecycleState.resumed)) {
      return;
    }
    _polling = true;
    final version = _version;
    try {
      final talk = await widget.api.view();
      // 기다리는 동안 보내거나 지운 결과를 이전 응답으로 덮지 않습니다.
      if (mounted && !_busy && version == _version) {
        setState(() => _show(talk));
      }
    } on GroupRequestException catch (error) {
      // 일시적인 연결 오류는 다음 확인에서 회복되므로 권한 상실만 알립니다.
      if (mounted && error.isAuthorizationFailure) {
        setState(() {
          _talk = null;
          _messages = [];
          _first = Future<RecruitmentTalk>.error(error)..ignore();
        });
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on GroupRequestException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (body.isEmpty) return;
    await _change(() async {
      final talk = await widget.api.write(body);
      if (!mounted) return;
      _input.clear();
      setState(() => _show(talk));
    });
  }

  Future<void> _remove(TalkMessage message) async {
    final confirmed = await confirmGroupAction(
      context,
      '메시지를 삭제할까요?',
      '삭제',
      detail: '모든 참가자에게서 사라집니다.',
    );
    if (!mounted || !confirmed) return;
    await _change(() async {
      final talk = await widget.api.remove(message.id);
      if (!mounted) return;
      setState(() {
        _messages.removeWhere((item) => item.id == message.id);
        _show(talk);
      });
    });
  }

  Future<void> _earlier() => _change(() async {
    final page = await widget.api.view(before: _messages.first.id);
    if (!mounted) return;
    setState(() {
      _hasEarlier = page.messages.length >= RecruitmentTalk.pageSize;
      _messages = [...page.messages, ..._messages];
    });
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: SafeArea(
      child: GroupLoad(
        future: _first,
        retry: () => setState(() {
          _first = _load()..ignore();
        }),
        builder: (_) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text('참가자 · ${_talk?.participants.join(', ') ?? ''}'),
            ),
            Expanded(child: _conversation()),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_talk?.canWrite ?? false)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _input,
                        maxLength: 500,
                        minLines: 1,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: '메시지',
                          counterText: '',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _busy ? null : _send,
                      tooltip: '보내기',
                      icon: const Icon(Icons.send_outlined),
                    ),
                  ],
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('종료된 모집이라 새 메시지를 보낼 수 없습니다.'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _conversation() {
    if (_messages.isEmpty) {
      return const SingleChildScrollView(
        child: GroupEmpty('아직 대화가 없습니다. 만날 장소나 준비물을 나눠 보세요.'),
      );
    }
    // 뒤집힌 목록은 새 메시지가 와도 가장 아래에 머뭅니다.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: _messages.length + (_hasEarlier ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _messages.length) {
          return TextButton(
            onPressed: _busy ? null : _earlier,
            child: const Text('이전 대화 더 보기'),
          );
        }
        final message = _messages[_messages.length - 1 - index];
        return ListTile(
          key: ValueKey(message.id),
          contentPadding: EdgeInsets.zero,
          title: Text(message.body),
          subtitle: Text(
            '${message.mine ? '나' : message.author} · ${groupDate(context, message.createdAt)}',
          ),
          trailing: message.mine
              ? IconButton(
                  tooltip: '메시지 삭제',
                  onPressed: _busy ? null : () => _remove(message),
                  icon: const Icon(Icons.delete_outline),
                )
              : null,
        );
      },
    );
  }
}
