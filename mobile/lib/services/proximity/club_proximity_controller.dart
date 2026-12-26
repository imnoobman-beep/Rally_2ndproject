import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth_service.dart';
import '../group_client.dart';
import 'ble_service.dart';
import 'club_outbox_store.dart';
import 'club_proximity_api.dart';
import 'club_proximity_outbox.dart';
import 'proximity_session.dart';
import 'proximity_tracker.dart';

/// A fresh local confirmation, not a server-matched activity record.
/// No peer token or member identity is exposed to the UI.
class ClubProximityConfirmation {
  final int confirmedCount;
  const ClubProximityConfirmation(this.confirmedCount);
}

enum ClubActivityPhase {
  initializing,
  idle,
  starting,
  active,
  stopping,
  cleanupRequired,
}

enum ClubActivityEndReason {
  manual,
  background,
  expired,
  accountChanged,
  authorizationLost,
  bluetoothUnavailable,
  scanFailed,
  startInterrupted,
}

/// One foreground activity per device. The controller outlives individual routes.
class ClubProximityController extends ChangeNotifier
    with WidgetsBindingObserver {
  static final _instances = <String, ClubProximityController>{};
  static ClubProximityController? _radioOwner;
  static final _endNotices = <String, ClubActivityEndReason>{};
  static final activityChanges = ValueNotifier<int>(0);
  static final _confirmations = ValueNotifier<ClubProximityConfirmation?>(null);
  static ValueListenable<ClubProximityConfirmation?> get confirmations =>
      _confirmations;

  static String _key(ClubProximityApi api, String account) =>
      jsonEncode([api.transport.baseUrl, account, api.clubId]);

  static ClubProximityController acquire(
    ClubProximityApi api, {
    String? clubName,
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  }) {
    final account = AuthService.currentId;
    final key = _key(api, account);
    final value = _instances.putIfAbsent(
      key,
      () => ClubProximityController._(
        api,
        account,
        key,
        trackerNow,
        ble: ble,
        openStore: openStore,
      ),
    );
    if (clubName != null && clubName.trim().isNotEmpty) {
      value._clubName = clubName.trim();
    }
    value._views++;
    scheduleMicrotask(() {
      unawaited(value._refreshHistory());
      unawaited(value.refreshReadiness());
    });
    return value;
  }

  static bool isParticipating(ClubProximityApi api) {
    final owner = _radioOwner;
    return owner != null &&
        owner._keyValue == _key(api, AuthService.currentId) &&
        (owner.active || owner.cleanupPending);
  }

  static ClubActivityPhase phaseFor(ClubProximityApi api) =>
      ownerFor(api)?.phase ?? ClubActivityPhase.idle;

  /// Read-only UI lookup: never creates a controller or exposes another account's activity.
  static ClubProximityController? ownerForTransport(GroupClient transport) {
    final owner = _radioOwner;
    return owner != null &&
            !owner._disposed &&
            owner._sameAccount &&
            owner.api.transport.baseUrl == transport.baseUrl
        ? owner
        : null;
  }

  static ClubProximityController? ownerFor(ClubProximityApi api) {
    final owner = ownerForTransport(api.transport);
    return owner?.api.clubId == api.clubId ? owner : null;
  }

  static bool isActiveFor(ClubProximityApi api) =>
      phaseFor(api) == ClubActivityPhase.active;

  final ClubProximityApi api;
  final String _account, _keyValue;
  final BleService _ble;
  final Future<ClubOutboxStore> Function() _openStore;
  final DateTime Function()? _trackerNow;
  String? _clubName;
  String? get clubName => _clubName;
  int _views = 0;
  ClubProximityController._(
    this.api,
    this._account,
    this._keyValue,
    this._trackerNow, {
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
  }) : _ble = ble ?? BleService(),
       _openStore = openStore ?? HiveClubOutboxStore.open {
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  bool get active => _lease != null;
  bool get busy => _busy;
  bool get cleanupPending => _radioCleanupPending;
  bool get syncing => _syncing;
  bool get ready => _outbox != null;
  ClubActivityPhase get phase => cleanupPending
      ? ClubActivityPhase.cleanupRequired
      : _stopping
      ? ClubActivityPhase.stopping
      : _starting
      ? ClubActivityPhase.starting
      : active
      ? ClubActivityPhase.active
      : _initializing
      ? ClubActivityPhase.initializing
      : ClubActivityPhase.idle;
  ClubBleReadiness get readiness => _readiness;
  bool get checkingReadiness => _checkingReadiness;
  bool get accessDenied => _accessDenied;
  ClubActivityEndReason? get endReason => _endNotices[_keyValue];
  String? get connectionError => _peerCheckError ?? _heartbeatError;
  Duration get elapsed => _elapsed.elapsed;
  Duration? _lastCelebrationAt;
  final _celebratedTokens = <String>{};

  /// Full-screen feedback is shared across routes; metrics still update for every confirmation.
  bool claimCelebration() {
    if (!active || !_sameAccount || !_foreground) return false;
    final now = elapsed;
    final last = _lastCelebrationAt;
    if (last != null && now - last < const Duration(seconds: 8)) return false;
    _lastCelebrationAt = now;
    return true;
  }

  Duration? get remaining {
    final expiry = expiresAt;
    if (expiry == null) return null;
    final value = expiry.difference(DateTime.now());
    return value.isNegative ? Duration.zero : value;
  }

  bool get anotherActivity => _radioOwner != null && _radioOwner != this;
  bool get canStart =>
      ready &&
      !_initializing &&
      !active &&
      !cleanupPending &&
      !busy &&
      !syncing &&
      !anotherActivity &&
      !_accessDenied &&
      !_checkingReadiness &&
      (_readiness == ClubBleReadiness.ready ||
          _readiness == ClubBleReadiness.permissionRequired ||
          _readiness == ClubBleReadiness.unavailable) &&
      _sameAccount &&
      _foreground;
  DateTime? get expiresAt => _lease == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_lease!.expiresAtMs);
  int get candidateCount => _tracker?.candidateCount ?? 0;
  int get confirmedCount => _tracker?.confirmedCount ?? 0;
  bool get verifyingPeer => _checking.isNotEmpty;
  int get pending => pendingRecords + pendingStops;
  int get pendingRecords => _pendingRecords + _unpersisted.length;
  int get pendingStops => _pendingStops;
  int get rejected => _rejected;
  int get expired => _expired;
  int get stopRejected => _stopRejected;
  int? get matchedObservations =>
      _sameAccount && !_accessDenied ? _dayHistory?.matchedObservations : null;
  int? get unmatchedObservations => _sameAccount && !_accessDenied
      ? _dayHistory?.unmatchedObservations
      : null;
  String? get error => _error;
  String? get syncError => _syncError;
  String? get historyError => _historyError;
  bool get loadingHistory => _loadingHistory;
  List<ClubProximityActivity> get history => _sameAccount && !_accessDenied
      ? List.unmodifiable(
          _dayHistory?.records ?? const <ClubProximityActivity>[],
        )
      : const [];
  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
  DateTime _day = _dateOnly(DateTime.now());
  DateTime get day => _day;

  Future<void> start() => _start();
  Future<void> stop() async {
    if (active) {
      await _stop(ClubActivityEndReason.manual);
    } else if (cleanupPending && !_busy) {
      _update(() => _busy = true);
      await _stopRadio();
      _update(() => _busy = false);
      if (!cleanupPending) {
        _releaseRadio();
        _update(() => _error = null);
      }
      unawaited(_sync());
      _cleanupIfIdle();
    }
  }

  Future<void> sync() => _sync();
  Future<void> acknowledgeOutcomes() async {
    if (_busy || _syncing || !_sameAccount || _outbox == null) return;
    _update(() => _busy = true);
    try {
      await _outbox!.acknowledgeOutcomes();
      await _readQueue();
    } catch (_) {
      _update(() => _syncError = '실패 기록 안내를 정리하지 못했습니다. 다시 시도해 주세요.');
    } finally {
      _update(() => _busy = false);
      _cleanupIfIdle();
    }
  }

  Future<void> refreshReadiness() async {
    if (_disposed || _checkingReadiness || _busy || active) return;
    _update(() => _checkingReadiness = true);
    try {
      final result = await _ble.clubReadiness();
      _update(() => _readiness = result);
    } catch (_) {
      _update(() => _readiness = ClubBleReadiness.unavailable);
    } finally {
      _update(() => _checkingReadiness = false);
    }
  }

  Future<void> openSettings() async {
    try {
      if (!await _ble.openClubSettings(_readiness)) {
        _update(() => _error = '설정을 열 수 없습니다. 휴대전화 설정에서 직접 확인해 주세요.');
      }
    } catch (_) {
      _update(() => _error = '설정을 열 수 없습니다. 휴대전화 설정에서 직접 확인해 주세요.');
    }
  }

  Future<void> retryInitialization() => _initialize();
  Future<void> refreshHistory() => _refreshHistory();
  Future<void> selectDay(DateTime value) async {
    if (_loadingHistory || _disposed) return;
    _update(() {
      _day = _dateOnly(value);
      _dayHistory = null;
    });
    await _refreshHistory();
  }

  void releaseView() {
    if (_views > 0) _views--;
    scheduleMicrotask(_cleanupIfIdle);
  }

  void _cleanupIfIdle() {
    if (!_disposed &&
        _views == 0 &&
        !active &&
        !cleanupPending &&
        !_busy &&
        !_syncing &&
        !_initializing &&
        (!_sameAccount || pending == 0) &&
        _persisting == null &&
        _unpersisted.isEmpty) {
      _instances.remove(_keyValue);
      dispose();
    }
  }

  void _releaseRadio() {
    if (_radioOwner == this && !cleanupPending) {
      _radioOwner = null;
      activityChanges.value++;
    }
  }

  final _queued = <ProximitySession<String>>{};
  final _unpersisted = <ProximitySession<String>, String>{};
  final _eligibleUntil = <String, int>{};
  final _retryAfter = <String, int>{};
  final _checking = <String>{};
  ClubProximityOutbox? _outbox;
  ClubProximityLease? _lease;
  ProximityTracker<String>? _tracker;
  StreamSubscription<ClubBleObservation>? _subscription;
  StreamSubscription<ClubBleReadiness>? _readinessSubscription;
  Timer? _timer, _retryTimer;
  bool _advertisingAttempted = false, _radioCleanupPending = false;
  Future<void>? _persisting;
  bool _busy = false,
      _disposed = false,
      _syncing = false,
      _loadingHistory = false;
  int _pendingRecords = 0,
      _pendingStops = 0,
      _rejected = 0,
      _expired = 0,
      _stopRejected = 0;
  bool _initializing = false,
      _starting = false,
      _stopping = false,
      _checkingReadiness = false,
      _accessDenied = false,
      _startInvalidated = false,
      _startServerWork = false;
  ClubBleReadiness _readiness = ClubBleReadiness.checking;
  final _elapsed = Stopwatch();
  bool _heartbeatBusy = false;
  int _lastHeartbeat = 0;
  int _refreshTick = 0;
  String? _error, _syncError, _historyError, _peerCheckError, _heartbeatError;
  ClubProximityDayHistory? _dayHistory;
  int _historyRevision = 0;

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool get _sameAccount =>
      _account.isNotEmpty && AuthService.currentId == _account;

  void _update(VoidCallback change) {
    if (!_disposed) {
      change();
      notifyListeners();
    }
  }

  Future<void> _initialize() async {
    if (_initializing || _disposed || ready) return;
    _update(() {
      _initializing = true;
      _syncError = null;
    });
    try {
      if (!_sameAccount) {
        _denyAccess('로그인 정보를 확인할 수 없습니다. 다시 로그인해 주세요.');
        return;
      }
      final store = await _openStore();
      if (_disposed || !_sameAccount) return;
      final outbox = ClubProximityOutbox(
        store,
        ClubProximityOutboxTransport(api),
        account: _account,
        server: api.transport.baseUrl,
        clubId: api.clubId,
      );
      final initialQueue = await outbox.snapshot();
      if (_disposed || !_sameAccount) return;
      _update(() => _outbox = outbox);
      _applyQueueReport(initialQueue);
      _retryTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!_sameAccount && !active && !cleanupPending) {
          _cleanupIfIdle();
          return;
        }
        if (cleanupPending && !_busy) unawaited(stop());
        unawaited(_sync());
        if (++_refreshTick % 2 == 0 &&
            _views > 0 &&
            _foreground &&
            _day == _dateOnly(DateTime.now())) {
          unawaited(_refreshHistory());
        }
      });
      await _sync();
    } catch (_) {
      _update(
        () => _syncError = '로컬 전송 대기 저장소를 열 수 없습니다. 근접 활동 화면을 다시 열어 주세요.',
      );
    } finally {
      _update(() => _initializing = false);
      _cleanupIfIdle();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _starting && _startServerWork) {
      _startInvalidated = true;
    }
    if (state != AppLifecycleState.resumed && _lease != null && !_stopping) {
      unawaited(_stop(ClubActivityEndReason.background));
    } else if (state == AppLifecycleState.resumed) {
      if (cleanupPending && !_busy) unawaited(stop());
      unawaited(refreshReadiness());
      unawaited(_sync());
      if (_views > 0) unawaited(_refreshHistory());
    }
  }

  Future<void> _start() async {
    if (!canStart || _disposed) return;
    _radioOwner = this;
    _update(() {
      _busy = true;
      _starting = true;
      _startInvalidated = false;
      _startServerWork = false;
      _error = null;
      _peerCheckError = null;
      _heartbeatError = null;
      _endNotices.remove(_keyValue);
    });
    activityChanges.value++;
    ClubProximityLease? issued;
    try {
      final readiness = await _ble.clubReadiness(requestPermission: true);
      _update(() => _readiness = readiness);
      if (readiness != ClubBleReadiness.ready) return;
      if (!_canContinueStart) {
        _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        return;
      }
      _startServerWork = true;
      issued = await api.start();
      // 기록해 두면 비정상 종료 뒤에도 방문 시 토큰 중지를 재시도한다.
      await _outbox!.rememberLease(issued.token, issued.expiresAtMs);
      if (!_canContinueStart) {
        _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        await _release(issued);
        return;
      }
      _lastHeartbeat = 0;
      _queued.clear();
      _celebratedTokens.clear();
      _lastCelebrationAt = null;
      _eligibleUntil.clear();
      _retryAfter.clear();
      _checking.clear();
      _advertisingAttempted = true;
      await _ble.startClubAdvertising(issued.token);
      if (!_canContinueStart ||
          DateTime.now().millisecondsSinceEpoch >= issued.expiresAtMs) {
        _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        await _release(issued);
        return;
      }
      final lease = issued;
      _lease = lease;
      _tracker = ProximityTracker<String>(
        now: _trackerNow,
        exitRssi: -76,
        timeout: const Duration(seconds: 8),
      );
      _elapsed
        ..reset()
        ..start();
      _subscription = _ble
          .scanClub(lease.token)
          .listen(
            (signal) => _onSignal(lease, signal),
            onError: (Object error) {
              scheduleMicrotask(() => _scanFailed(lease));
            },
            onDone: () {
              scheduleMicrotask(() => _scanFailed(lease));
            },
          );
      _readinessSubscription = _ble.clubReadinessChanges.listen((value) {
        if (_lease != lease || value == ClubBleReadiness.ready) return;
        _update(() => _readiness = value);
        scheduleMicrotask(() {
          if (_lease == lease) {
            unawaited(_stop(ClubActivityEndReason.bluetoothUnavailable));
          }
        });
      }, onError: (Object _) => scheduleMicrotask(() => _scanFailed(lease)));
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_lease != lease) return;
        final reason = !_sameAccount
            ? ClubActivityEndReason.accountChanged
            : !_foreground
            ? ClubActivityEndReason.background
            : DateTime.now().millisecondsSinceEpoch >= lease.expiresAtMs
            ? ClubActivityEndReason.expired
            : null;
        if (reason != null) {
          unawaited(_stop(reason));
          return;
        }
        final now = DateTime.now().millisecondsSinceEpoch;
        if (!_heartbeatBusy && now - _lastHeartbeat >= 30000) {
          _lastHeartbeat = now;
          unawaited(_heartbeat(lease));
        }
        final tracker = _tracker!;
        if (tracker.removeExpired().isNotEmpty) {
          _queueNew(lease, tracker);
          unawaited(_sync());
        }
        _update(
          () {},
        ); // Elapsed time and remaining time update once per second.
      });
    } catch (error) {
      if (issued != null) {
        _lease = null;
        _elapsed.stop();
        _tracker = null;
        await _release(issued);
      }
      if (error is ClubBleUnavailable) {
        _update(() => _readiness = error.readiness);
      } else if (error is GroupRequestException && _isAccessFailure(error)) {
        _denyAccess(error.message);
      } else {
        _update(
          () => _error = error is GroupRequestException
              ? error.message
              : '활동을 시작할 수 없습니다. 블루투스와 서버 연결을 확인해 주세요.',
        );
      }
    } finally {
      _update(() {
        _busy = false;
        _starting = false;
        _startServerWork = false;
      });
      if (_lease == null) {
        _releaseRadio();
        unawaited(_sync());
      }
      activityChanges.value++;
      _cleanupIfIdle();
    }
  }

  bool get _canContinueStart =>
      !_disposed &&
      !_startInvalidated &&
      _foreground &&
      _sameAccount &&
      !_accessDenied &&
      _views > 0;

  void _scanFailed(ClubProximityLease lease) {
    if (_lease != lease) return;
    _update(() => _error = '블루투스 탐색이 중단되었습니다. 상태를 확인하고 다시 시작해 주세요.');
    unawaited(_stop(ClubActivityEndReason.scanFailed, preserveError: true));
  }

  bool _isAccessFailure(GroupRequestException error) =>
      error.isAuthorizationFailure || error.statusCode == 404;

  void _denyAccess(String message) {
    _historyRevision++;
    _update(() {
      _accessDenied = true;
      _dayHistory = null;
      _historyError = message;
      _error = message;
    });
    if (active) {
      unawaited(
        _stop(ClubActivityEndReason.authorizationLost, preserveError: true),
      );
    }
  }

  Future<void> _heartbeat(ClubProximityLease lease) async {
    _heartbeatBusy = true;
    try {
      await api.requireActive(lease.token);
      if (_lease == lease && _heartbeatError != null) {
        _update(() => _heartbeatError = null);
      }
    } on GroupRequestException catch (error) {
      if (_lease == lease) {
        if (_isAccessFailure(error)) {
          _denyAccess(error.message);
        } else if (error.statusCode == 409) {
          _update(() => _error = error.message);
          await _stop(ClubActivityEndReason.expired, preserveError: true);
        } else {
          _update(
            () => _heartbeatError = '서버에서 참여 상태를 확인할 수 없습니다. 연결을 확인해 주세요.',
          );
        }
      }
    } catch (_) {
      if (_lease == lease) _update(() => _heartbeatError = '서버 연결을 확인해 주세요.');
    } finally {
      _heartbeatBusy = false;
    }
  }

  void _onSignal(ClubProximityLease lease, ClubBleObservation signal) {
    if (_disposed || _lease != lease || !_foreground || !_sameAccount) return;
    if (!_tracker!.accepts(signal.token, signal.rssi)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now >= lease.expiresAtMs) return;
    if ((_eligibleUntil[signal.token] ?? 0) > now) {
      final tracker = _tracker!;
      final before = tracker.completedCount;
      final changed = tracker.observe(signal.token, signal.rssi);
      // Celebrate the first confirmation per participation token in this
      // activity, even if it later reconnects. Tracking and saving continue
      // normally. A token is not a persistent member identity.
      if (changed == ProximityState.confirmed &&
          _celebratedTokens.add(signal.token)) {
        _confirmations.value = ClubProximityConfirmation(
          tracker.confirmedCount,
        );
      }
      if (changed != null || before != tracker.completedCount) {
        _queueNew(lease, tracker);
        unawaited(_sync());
        _update(() {});
      }
    } else if (_checking.length < 8 &&
        (_retryAfter[signal.token] ?? 0) <= now &&
        _checking.add(signal.token)) {
      _update(() {});
      unawaited(_checkPeer(lease, signal.token));
    }
  }

  Future<void> _checkPeer(ClubProximityLease lease, String token) async {
    try {
      final result = await api.checkPeer(lease.token, token);
      if (_disposed || _lease != lease) return;
      if (_peerCheckError != null) _update(() => _peerCheckError = null);
      if (result.allowed) {
        final nextCheck = DateTime.now().millisecondsSinceEpoch + 20000;
        _eligibleUntil[token] = result.validUntilMs < nextCheck
            ? result.validUntilMs
            : nextCheck;
      } else {
        _tracker?.finishParticipant(token);
        if (_tracker != null) _queueNew(lease, _tracker!);
        _update(() {});
        _retryAfter[token] = DateTime.now().millisecondsSinceEpoch + 15000;
      }
    } catch (error) {
      if (_disposed || _lease != lease) return;
      _retryAfter[token] = DateTime.now().millisecondsSinceEpoch + 15000;
      if (error is GroupRequestException && _isAccessFailure(error)) {
        _denyAccess(error.message);
      } else if (error is GroupRequestException && error.statusCode == 409) {
        _update(() => _error = error.message);
        unawaited(_stop(ClubActivityEndReason.expired, preserveError: true));
      } else {
        _update(
          () => _peerCheckError = '주변 회원의 참여 상태를 확인하지 못했습니다. 서버 연결을 확인해 주세요.',
        );
      }
    } finally {
      if (_lease == lease) {
        _checking.remove(token);
        _update(() {});
      }
    }
  }

  void _queueNew(ClubProximityLease lease, ProximityTracker<String> tracker) {
    for (final session in tracker.sessions) {
      if (_queued.add(session)) _unpersisted[session] = lease.token;
    }
    // Persist independently of an in-progress HTTP request.
    unawaited(
      _persist().catchError((Object _) {
        _update(() => _syncError = '로컬 저장 실패: 재시도해 주세요.');
      }),
    );
  }

  Future<void> _persist() async {
    if (_persisting != null) return _persisting!;
    final outbox = _outbox;
    if (outbox == null) return;
    final future = () async {
      while (_unpersisted.isNotEmpty) {
        final entry = _unpersisted.entries.first;
        await outbox.record(entry.value, entry.key);
        _unpersisted.remove(entry.key);
      }
    }();
    _persisting = future;
    try {
      await future;
    } finally {
      _persisting = null;
    }
  }

  void _applyQueueReport(ClubOutboxReport report) => _update(() {
    _pendingRecords = report.pendingRecords;
    _pendingStops = report.pendingStops;
    _rejected = report.rejected;
    _expired = report.expired;
    _stopRejected = report.stopRejected;
  });

  Future<void> _readQueue() async {
    final outbox = _outbox;
    if (outbox == null || !_sameAccount) return;
    final report = await outbox.snapshot(activeToken: _lease?.token);
    _applyQueueReport(report);
  }

  Future<void> _sync() async {
    final outbox = _outbox;
    if (_disposed ||
        _busy ||
        _syncing ||
        outbox == null ||
        !_sameAccount ||
        !_foreground) {
      return;
    }
    _update(() {
      _syncing = true;
      _syncError = null;
    });
    try {
      await _persist();
      await _readQueue();
      final report = await outbox.drain(
        activeToken: _lease?.token,
        canSend: () => !_disposed && _sameAccount && _foreground && !_busy,
      );
      _applyQueueReport(report);
      if (report.blocked) {
        _update(() => _syncError = '서버 연결 또는 로그인 상태를 확인해 주세요. 전송을 다시 시도합니다.');
      }
      if (report.sent > 0 && _views > 0) unawaited(_refreshHistory());
    } catch (_) {
      _update(() => _syncError = '전송 또는 로컬 기록 저장에 실패했습니다. 다시 시도해 주세요.');
    } finally {
      _update(() => _syncing = false);
      _cleanupIfIdle();
    }
  }

  Future<void> _stop(
    ClubActivityEndReason reason, {
    bool preserveError = false,
  }) async {
    final lease = _lease;
    final tracker = _tracker;
    if (lease == null) return;
    _update(() {
      _lease = null;
      _busy = true;
      _stopping = true;
      _elapsed.stop();
      _endNotices[_keyValue] = reason;
      if (_endNotices.length > 32) _endNotices.remove(_endNotices.keys.first);
      if (!preserveError) _error = null;
      _peerCheckError = null;
      _heartbeatError = null;
      if (reason == ClubActivityEndReason.accountChanged) {
        _historyRevision++;
        _dayHistory = null;
      }
    });
    activityChanges.value++;
    _timer?.cancel();
    _timer = null;
    await _stopRadio();
    if (tracker != null) {
      tracker.finishAll();
      _queueNew(lease, tracker);
      try {
        await _persist();
      } catch (_) {
        _update(() => _syncError = '로컬 저장 실패: 화면을 닫기 전에 재시도해 주세요.');
      }
    }
    try {
      if (_sameAccount) {
        await api.stop(lease.token);
        await _outbox?.forgetLease(lease.token);
      }
    } catch (_) {
      _update(() => _error = '서버에 중지 요청을 전송하지 못했습니다. 재연결 시 다시 시도합니다.');
    } finally {
      if (!_syncing) {
        try {
          await _readQueue();
        } catch (_) {
          _update(() => _syncError = '저장된 기록 상태를 확인하지 못했습니다. 다시 시도해 주세요.');
        }
      }
      _update(() {
        _busy = false;
        _stopping = false;
        _tracker = null;
        _eligibleUntil.clear();
        _retryAfter.clear();
        _checking.clear();
      });
    }
    _releaseRadio();
    activityChanges.value++;
    if (!_disposed) {
      await _sync();
      if (_views > 0) unawaited(_refreshHistory());
      if (_foreground) unawaited(refreshReadiness());
    }
    _cleanupIfIdle();
  }

  // 기기가 응답하지 않아도 관측 기록 저장과 서버 종료 요청은 진행한다.
  static const _radioStopLimit = Duration(seconds: 5);

  // A failed platform stop keeps the device reserved until cleanup succeeds.
  // Stop scan and advertising independently; a scan error must not prevent stopping transmission.
  Future<void> _stopRadio() async {
    final scan = _subscription;
    final status = _readinessSubscription;
    _readinessSubscription = null;
    var scanFailed = false;
    await Future.wait([
      () async {
        try {
          await status?.cancel().timeout(_radioStopLimit);
        } catch (_) {
          /* observer only */
        }
      }(),
      () async {
        try {
          await scan?.cancel().timeout(_radioStopLimit);
          _subscription = null;
        } catch (_) {
          scanFailed = true;
        }
      }(),
      () async {
        if (!_advertisingAttempted) return;
        try {
          await _ble.stopAdvertising().timeout(_radioStopLimit);
          _advertisingAttempted = false;
        } catch (_) {
          // Retain ownership and retry until the platform confirms the stop.
        }
      }(),
    ]);
    _update(() {
      _radioCleanupPending = scanFailed || _advertisingAttempted;
      if (_radioCleanupPending) {
        _error = 'BLE 종료에 실패했습니다. 다시 종료하거나 앱을 재시작해 주세요.';
      }
    });
    activityChanges.value++;
  }

  Future<void> _release(ClubProximityLease lease) async {
    await _stopRadio();
    try {
      if (_sameAccount) {
        await api.stop(lease.token);
        await _outbox?.forgetLease(lease.token);
      }
    } catch (_) {
      // Local stop marker remains for the next visit.
    }
    try {
      await _readQueue();
    } catch (_) {
      /* retried by sync */
    }
  }

  Future<void> _refreshHistory() async {
    if (_loadingHistory || _disposed || !_sameAccount) return;
    final revision = _historyRevision;
    _update(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final result = await api.dayHistory(_day);
      if (_sameAccount && revision == _historyRevision) {
        _update(() {
          _dayHistory = result;
          if (_accessDenied && !cleanupPending) _error = null;
          _accessDenied = false;
        });
      }
    } catch (error) {
      if (_sameAccount && revision == _historyRevision) {
        if (error is GroupRequestException && _isAccessFailure(error)) {
          _denyAccess(error.message);
        } else {
          _update(
            () => _historyError = error is GroupRequestException
                ? error.message
                : '활동 기록을 불러오지 못했습니다. 다시 시도해 주세요.',
          );
        }
      }
    } finally {
      _update(() => _loadingHistory = false);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _retryTimer?.cancel();
    _elapsed.stop();
    _releaseRadio();
    super.dispose();
  }
}
