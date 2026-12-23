import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api_endpoint.dart';
import 'proximity/ble_identity.dart';
import 'proximity/ble_service.dart';
import 'proximity/proximity_api.dart';
import 'proximity/proximity_session.dart';
import 'proximity/proximity_sync.dart';
import 'proximity/proximity_tracker.dart';

void main() {
  runApp(const MaterialApp(home: BlePractice()));
}

class BlePractice extends StatefulWidget {
  const BlePractice({super.key});

  @override
  State<BlePractice> createState() => _BlePracticeState();
}

class _BlePracticeState extends State<BlePractice> {
  final _bleService = BleService();
  final _tracker = ProximityTracker<int>();
  late final _api = ProximityApi(baseUrl: rallyApi);
  late final _sync = ProximitySync(_api);

  List<SavedProximitySession> _serverHistory = [];
  bool _loadingHistory = false;
  bool _historyLoaded = false;
  String? _historyError;

  BleIdentity? _localIdentity;
  Timer? _expiryTimer;
  StreamSubscription<BleObservation>? _subscription;
  bool _busy = false;
  int _loggedSessions = 0;

  String status = '대기 중';

  String _participantLabel(int participantId) {
    final participant = BleIdentity.fromId(participantId);
    return '${participant?.displayName ?? '참가자'} ($participantId)';
  }

  // 새롭게 종료된 활동만 콘솔에 출력하고 서버로 전송한다.
  void _logNewSessions() {
    final sessions = _tracker.sessions;
    for (final session in sessions.skip(_loggedSessions)) {
      debugPrint('근접 종료: ${_participantLabel(session.participantId)}');
      debugPrint('시작: ${session.startedAt}');
      debugPrint('종료: ${session.endedAt}');
      debugPrint('활동 시간: ${session.duration.inSeconds}초');
      // 종료된 관측을 한 번씩 자동 전송한다. BLE 처리는 응답을 기다리지 않는다.
      unawaited(_sendSession(session));
    }
    _loggedSessions = sessions.length;
  }

  Future<void> _sendSession(ProximitySession<int> session) async {
    final local = _localIdentity;
    if (local == null) return;
    await _sync.upload(
      local.participantId,
      session,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    final upload = _sync.stateOf(session);
    debugPrint('DB 전송: ${upload.status.name}, ID: ${upload.serverId ?? '-'}');
  }

  Future<void> _loadHistory() async {
    final local = _localIdentity;
    if (local == null || _loadingHistory) return;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final records = await _api.history(local.participantId);
      if (!mounted) return;
      setState(() {
        _serverHistory = records;
        _historyLoaded = true;
      });
    } catch (error) {
      if (mounted) setState(() => _historyError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  void _selectIdentity(BleIdentity participant) {
    setState(() {
      _localIdentity = participant;
      _serverHistory = [];
      _historyError = null;
      _historyLoaded = false;
    });
  }

  String _uploadLabel(ProximityUpload upload) => switch (upload.status) {
    ProximityUploadStatus.pending => '미전송',
    ProximityUploadStatus.sending => '서버 전송 중',
    ProximityUploadStatus.saved => 'DB 저장 완료 (#${upload.serverId})',
    ProximityUploadStatus.failed => '저장 실패: ${upload.error}',
  };

  Future<void> start() async {
    final local = _localIdentity;
    if (_busy || _subscription != null || local == null) return;
    setState(() {
      _busy = true;
      status = '시작 준비 중';
    });

    try {
      final granted = await _bleService.requestPermissions();
      if (!mounted) return;
      if (!granted) {
        setState(() {
          _busy = false;
          status = '권한이 필요합니다.';
        });
        return;
      }

      await _bleService.startAdvertising(local);
      if (!mounted) {
        await _bleService.stopAdvertising();
        return;
      }
      debugPrint('송신: ${local.displayName} (${local.participantId})');
      debugPrint('송신 데이터: ${local.encode().toList()}');

      _subscription = _bleService
          .scan(local)
          .listen(
            (observation) {
              if (!mounted || _subscription == null) return;
              final peer = observation.peer;
              final state = _tracker.observe(
                peer.participantId,
                observation.rssi,
              );

              // 상태가 변경되면 새 활동 이력을 출력하고 화면을 다시 그린다.
              if (state != null) {
                _logNewSessions();
                if (state == ProximityState.candidate) {
                  debugPrint('근접 후보: ${_participantLabel(peer.participantId)}');
                }
                if (state == ProximityState.confirmed) {
                  debugPrint('근접 확인: ${_participantLabel(peer.participantId)}');
                }
                setState(() {});
              }
            },
            onError: (Object error) {
              debugPrint('탐색 오류: $error');
              if (mounted && _subscription != null) {
                unawaited(stop(message: '탐색 오류: $error'));
              }
            },
            onDone: () {
              if (mounted && _subscription != null) {
                unawaited(stop(message: '탐색 종료'));
              }
            },
          );

      _expiryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final expired = _tracker.removeExpired();
        if (expired.isNotEmpty && mounted) {
          _logNewSessions();
          setState(() {});
        }
      });

      if (mounted) {
        setState(() {
          _busy = false;
          status = 'BLE 송수신 중';
        });
      }
    } catch (error) {
      if (mounted) {
        await stop(message: '오류: $error');
      }
    }
  }

  Future<void> stop({String message = '종료'}) async {
    if (mounted) {
      setState(() {
        _busy = true;
        status = '종료 처리 중';
      });
    }

    _expiryTimer?.cancel();
    _expiryTimer = null;

    final subscription = _subscription;
    _subscription = null;
    String? cleanupError;

    try {
      await subscription?.cancel();
    } catch (error) {
      cleanupError = '탐색 중지 오류: $error';
    }

    // 종료 버튼을 누르면 아직 감지 중인 확정 활동도 보관한다.
    _tracker.finishAll();
    _logNewSessions();

    try {
      await _bleService.stopAdvertising();
    } catch (error) {
      cleanupError = '송신 중지 오류: $error';
    }

    if (mounted) {
      setState(() {
        _busy = false;
        status = cleanupError ?? message;
      });
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    final subscription = _subscription;
    _subscription = null;
    unawaited(subscription?.cancel());
    unawaited(
      _bleService.stopAdvertising().catchError((Object error) {
        debugPrint('송신 중지 오류: $error');
      }),
    );
    _api.close();
    super.dispose();
  }

  String _formatTime(DateTime time) {
    return time.toLocal().toString().split('.').first;
  }

  @override
  Widget build(BuildContext context) {
    final sessions = _tracker.sessions;
    final identityLocked =
        _busy ||
        _subscription != null ||
        sessions.isNotEmpty ||
        _loadingHistory;
    final local = _localIdentity;

    return Scaffold(
      appBar: AppBar(title: const Text('BLE 활동 이력 DB 실습')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('내 참가자 선택', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final participant in BleIdentity.participants)
                ChoiceChip(
                  label: Text(_participantLabel(participant.participantId)),
                  selected: local?.participantId == participant.participantId,
                  onSelected: identityLocked
                      ? null
                      : (_) => _selectIdentity(participant),
                ),
            ],
          ),
          if (sessions.isNotEmpty)
            const Text('활동 이력이 있는 경우 앱 재실행 후 참가자를 변경할 수 있습니다.'),
          if (local != null) Text('송신 데이터: ${local.encode().toList()}'),
          const SizedBox(height: 16),
          Text(status, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ElevatedButton(
                onPressed: local == null || _busy || _subscription != null
                    ? null
                    : start,
                child: const Text('송수신 시작'),
              ),
              ElevatedButton(
                onPressed: _busy || _subscription == null ? null : () => stop(),
                child: const Text('종료'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('근접 후보: ${_tracker.candidateCount}명'),
          Text('근접 확정: ${_tracker.confirmedCount}명'),
          for (final entry in _tracker.activeParticipants.entries)
            ListTile(
              title: Text(_participantLabel(entry.key)),
              trailing: Text(
                entry.value == ProximityState.confirmed ? '근접 확정' : '근접 후보',
              ),
            ),
          const Divider(height: 32),
          Text(
            '이번 실행 활동 이력 (${sessions.length}건)',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (sessions.isEmpty) const Text('종료된 근접 활동이 없습니다.'),
          for (final session in sessions.reversed)
            Card(
              child: ListTile(
                title: Text(_participantLabel(session.participantId)),
                subtitle: Text(
                  '근접 시간: ${session.duration.inSeconds}초\n'
                  '시작: ${_formatTime(session.startedAt)}\n'
                  '종료: ${_formatTime(session.endedAt)}\n'
                  '${_uploadLabel(_sync.stateOf(session))}',
                ),
                trailing:
                    _sync.stateOf(session).status ==
                        ProximityUploadStatus.failed
                    ? TextButton(
                        onPressed: () => _sendSession(session),
                        child: const Text('재전송'),
                      )
                    : null,
              ),
            ),
          const Divider(height: 32),
          Text('DB 활동 이력', style: Theme.of(context).textTheme.titleLarge),
          ElevatedButton(
            onPressed: local == null || _loadingHistory ? null : _loadHistory,
            child: Text(_loadingHistory ? '조회 중' : 'DB 이력 조회 (최근 100건)'),
          ),
          if (_historyError != null) Text(_historyError!),
          if (_historyLoaded && _serverHistory.isEmpty)
            const Text('DB에 저장된 활동 이력이 없습니다.'),
          for (final record in _serverHistory)
            Card(
              child: ListTile(
                title: Text(
                  '#${record.id} · ${_participantLabel(record.session.participantId)}',
                ),
                subtitle: Text(
                  '근접 시간: ${record.session.duration.inSeconds}초\n'
                  '시작: ${_formatTime(record.session.startedAt)}\n'
                  '종료: ${_formatTime(record.session.endedAt)}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
