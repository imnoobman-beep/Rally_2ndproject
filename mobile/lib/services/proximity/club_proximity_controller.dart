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

/// One foreground activity per device. The controller outlives individual routes.
class ClubProximityController extends ChangeNotifier
    with WidgetsBindingObserver {
  static final _instances = <String, ClubProximityController>{};
  static ClubProximityController? _radioOwner;
  static final activityChanges = ValueNotifier<int>(0);
  static final _confirmations = ValueNotifier<ClubProximityConfirmation?>(null);
  static ValueListenable<ClubProximityConfirmation?> get confirmations =>
      _confirmations;

  static String _key(ClubProximityApi api, String account) =>
      jsonEncode([api.transport.baseUrl, account, api.clubId]);

  static ClubProximityController acquire(
    ClubProximityApi api, {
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
        ble: ble,
        openStore: openStore,
        trackerNow: trackerNow,
      ),
    );
    value._views++;
    scheduleMicrotask(() => value._refreshHistory());
    return value;
  }

  static bool isParticipating(ClubProximityApi api) {
    final owner = _radioOwner;
    return owner != null &&
        owner._keyValue == _key(api, AuthService.currentId) &&
        (owner.active || owner.cleanupPending);
  }

  final ClubProximityApi api;
  final String _account, _keyValue;
  final BleService _ble;
  final Future<ClubOutboxStore> Function() _openStore;
  final DateTime Function()? _trackerNow;
  int _views = 0;
  ClubProximityController._(
    this.api,
    this._account,
    this._keyValue, {
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  }) : _ble = ble ?? BleService(),
       _openStore = openStore ?? HiveClubOutboxStore.open,
       _trackerNow = trackerNow {
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initialize());
  }

  bool get active => _lease != null;
  bool get busy => _busy;
  bool get cleanupPending => _radioCleanupPending;
  bool get syncing => _syncing;
  bool get ready => _outbox != null;
  bool get anotherActivity => _radioOwner != null && _radioOwner != this;
  bool get canStart =>
      ready &&
      !active &&
      !cleanupPending &&
      !busy &&
      !syncing &&
      !anotherActivity &&
      _sameAccount &&
      _foreground;
  DateTime? get expiresAt => _lease == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(_lease!.expiresAtMs);
  int get candidateCount => _tracker?.candidateCount ?? 0;
  int get confirmedCount => _tracker?.confirmedCount ?? 0;
  int get pending => _pending + _unpersisted.length;
  int get rejected => _rejected;
  String? get error => _error;
  String? get syncError => _syncError;
  String? get historyError => _historyError;
  bool get loadingHistory => _loadingHistory;
  List<ClubProximityActivity> get history =>
      _sameAccount ? List.unmodifiable(_history) : const [];
  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);
  DateTime _day = _dateOnly(DateTime.now());
  DateTime get day => _day;

  Future<void> start() => _start();
  Future<void> stop() async {
    if (active) {
      await _stop();
    } else if (cleanupPending && !_busy) {
      _update(() => _busy = true);
      await _stopRadio();
      _update(() => _busy = false);
      if (!cleanupPending) {
        _releaseRadio();
        _update(() => _error = null);
      }
      _cleanupIfIdle();
    }
  }

  Future<void> sync() => _sync();
  Future<void> refreshHistory() => _refreshHistory();
  Future<void> selectDay(DateTime value) async {
    if (_loadingHistory || _disposed) return;
    _update(() {
      _day = _dateOnly(value);
      _history = [];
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
  Timer? _timer, _retryTimer;
  bool _advertisingAttempted = false, _radioCleanupPending = false;
  Future<void>? _persisting;
  bool _busy = false,
      _disposed = false,
      _syncing = false,
      _loadingHistory = false;
  int _pending = 0, _rejected = 0;
  bool _heartbeatBusy = false;
  int _lastHeartbeat = 0;
  int _refreshTick = 0;
  String? _error, _syncError, _historyError;
  List<ClubProximityActivity> _history = [];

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
    try {
      final store = await _openStore();
      if (_disposed || !_sameAccount) return;
      final outbox = ClubProximityOutbox(
        store,
        ClubProximityOutboxTransport(api),
        account: _account,
        server: api.transport.baseUrl,
        clubId: api.clubId,
      );
      _update(() => _outbox = outbox);
      _retryTimer = Timer.periodic(const Duration(seconds: 15), (_) {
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
      _cleanupIfIdle();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _lease != null && !_busy) {
      unawaited(_stop());
    } else if (state == AppLifecycleState.resumed) {
      if (cleanupPending && !_busy) unawaited(stop());
      unawaited(_sync());
    }
  }

  Future<void> _start() async {
    if (!canStart || _disposed) return;
    _radioOwner = this;
    activityChanges.value++;
    _update(() {
      _busy = true;
      _error = null;
    });
    ClubProximityLease? issued;
    try {
      if (!await _ble.requestPermissions()) {
        throw StateError('블루투스 권한이 필요합니다.');
      }
      if (_disposed || !_foreground || !_sameAccount) return;
      issued = await api.start();
      // 기록해 두면 비정상 종료 뒤에도 방문 시 토큰 중지를 재시도한다.
      await _outbox!.rememberLease(issued.token, issued.expiresAtMs);
      if (_disposed || !_foreground || !_sameAccount) {
        await _release(issued);
        return;
      }
      _lease = issued;
      _tracker = ProximityTracker<String>(
        now: _trackerNow,
        exitRssi: -76,
        timeout: const Duration(seconds: 8),
      );
      _lastHeartbeat = 0;
      _queued.clear();
      _eligibleUntil.clear();
      _retryAfter.clear();
      _checking.clear();
      _advertisingAttempted = true;
      await _ble.startClubAdvertising(issued.token);
      if (_disposed || !_foreground || !_sameAccount) {
        _lease = null;
        await _release(issued);
        return;
      }
      final lease = issued;
      activityChanges.value++;
      _subscription = _ble
          .scanClub(lease.token)
          .listen(
            (signal) => _onSignal(lease, signal),
            onError: (Object error) {
              if (_lease == lease) {
                _update(() => _error = 'BLE 탐색 오류: $error');
                unawaited(_stop(preserveError: true));
              }
            },
            onDone: () {
              if (_lease == lease) unawaited(_stop());
            },
          );
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (_lease != lease) return;
        if (!_foreground ||
            !_sameAccount ||
            DateTime.now().millisecondsSinceEpoch >= lease.expiresAtMs) {
          unawaited(_stop());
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
          _update(() {});
        }
      });
    } catch (error) {
      if (issued != null) {
        _lease = null;
        await _release(issued);
      }
      _update(
        () => _error = error is GroupRequestException
            ? error.message
            : error.toString(),
      );
    } finally {
      _update(() => _busy = false);
      if (_lease == null) _releaseRadio();
      _cleanupIfIdle();
    }
  }

  Future<void> _heartbeat(ClubProximityLease lease) async {
    _heartbeatBusy = true;
    try {
      await api.requireActive(lease.token);
    } on GroupRequestException catch (error) {
      if (_lease == lease &&
          (error.isAuthorizationFailure ||
              error.statusCode == 409 ||
              error.statusCode == 404)) {
        _update(() => _error = error.message);
        await _stop(preserveError: true);
      }
    } catch (_) {
      // A transient connection failure does not extend the lease.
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
      // Only the candidate -> confirmed transition produces success feedback.
      // Subsequent signal packets, history refreshes and sync do not replay it.
      if (changed == ProximityState.confirmed) {
        _confirmations.value = ClubProximityConfirmation(tracker.confirmedCount);
      }
      if (changed != null || before != tracker.completedCount) {
        _queueNew(lease, tracker);
        unawaited(_sync());
        _update(() {});
      }
    } else if (_checking.length < 8 &&
        (_retryAfter[signal.token] ?? 0) <= now &&
        _checking.add(signal.token)) {
      unawaited(_checkPeer(lease, signal.token));
    }
  }

  Future<void> _checkPeer(ClubProximityLease lease, String token) async {
    try {
      final result = await api.checkPeer(lease.token, token);
      if (_disposed || _lease != lease) return;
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
      if (error is GroupRequestException &&
          (error.isAuthorizationFailure || error.statusCode == 409)) {
        _update(() => _error = error.message);
        unawaited(_stop(preserveError: true));
      }
    } finally {
      if (_lease == lease) _checking.remove(token);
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
      final queued = await outbox.pending(activeToken: _lease?.token);
      _update(() => _pending = queued);
      final report = await outbox.drain(
        activeToken: _lease?.token,
        canSend: () => !_disposed && _sameAccount && _foreground && !_busy,
      );
      _update(() {
        _pending = report.pending;
        _rejected += report.rejected;
      });
      if (report.sent > 0 && _views > 0) unawaited(_refreshHistory());
    } catch (_) {
      _update(() => _syncError = '전송 또는 로컬 기록 저장에 실패했습니다. 다시 시도해 주세요.');
    } finally {
      _update(() => _syncing = false);
      _cleanupIfIdle();
    }
  }

  Future<void> _stop({bool preserveError = false}) async {
    final lease = _lease;
    final tracker = _tracker;
    if (lease == null) return;
    _update(() {
      _lease = null;
      _busy = true;
      if (!preserveError) _error = null;
    });
    _lease = null;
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
      _update(() {
        _busy = false;
        _tracker = null;
        _eligibleUntil.clear();
        _retryAfter.clear();
        _checking.clear();
      });
    }
    _releaseRadio();
    if (!_disposed) {
      await _sync();
      if (_views > 0) unawaited(_refreshHistory());
    }
    _cleanupIfIdle();
  }

  // A failed platform stop keeps the device reserved until cleanup succeeds.
  // Stop scan and advertising independently; a scan error must not prevent stopping transmission.
  Future<void> _stopRadio() async {
    final scan = _subscription;
    var scanFailed = false;
    await Future.wait([
      () async {
        try {
          await scan?.cancel();
          _subscription = null;
        } catch (_) {
          scanFailed = true;
        }
      }(),
      () async {
        if (!_advertisingAttempted) return;
        try {
          await _ble.stopAdvertising();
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
  }

  Future<void> _refreshHistory() async {
    if (_loadingHistory || _disposed || !_sameAccount) return;
    _update(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final records = await api.history(day: _day);
      if (_sameAccount) _update(() => _history = records);
    } catch (error) {
      _update(
        () => _historyError = error is GroupRequestException
            ? error.message
            : error.toString(),
      );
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
    _releaseRadio();
    super.dispose();
  }
}
