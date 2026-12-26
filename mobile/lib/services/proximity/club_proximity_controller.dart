import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth_service.dart';
import '../group_client.dart';
import 'ble_service.dart';
import 'club_outbox_store.dart';
import 'club_proximity_api.dart';
import 'club_proximity_history.dart';
import 'club_proximity_mock.dart';
import 'club_proximity_outbox.dart';
import 'proximity_session.dart';
import 'proximity_tracker.dart';

/// A fresh local confirmation, not a server-matched activity record.
class ClubProximityConfirmation {
  final int confirmedCount;

  /// Null when the server did not say who it is.
  final ClubPeer? peer;

  /// Produced by the development-only fake radio.
  final bool mock;
  const ClubProximityConfirmation(
    this.confirmedCount, {
    this.peer,
    this.mock = false,
  });
}

/// A member confirmed nearby since recognition was turned on.
class RecognizedMember {
  final ClubPeer peer;
  final bool near;
  final DateTime firstAt, lastAt;

  /// Overlapping and repeated intervals of the same member are counted once.
  final Duration total;
  const RecognizedMember(
    this.peer, {
    required this.near,
    required this.firstAt,
    required this.lastAt,
    required this.total,
  });
}

enum ClubActivityPhase {
  initializing,
  idle,
  starting,
  active,

  /// Turned on, but waiting for the app or Bluetooth to come back.
  paused,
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

  /// Another phone of the same account took over. Only one runs at a time.
  replaced,

  /// Turned off from another phone of the same account.
  disabledElsewhere,
}

/// One foreground activity per device. The controller outlives individual routes:
/// once the member turns it on it keeps running on every screen. The account's
/// setting lives on the server, so it picks up again after an interruption, a
/// restart or a new login until the member turns it off.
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
      jsonEncode([api.transport.baseUrl, account]);

  /// For a screen that shows the activity and its history. Pair with [releaseView].
  static ClubProximityController acquire(
    ClubProximityApi api, {
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  }) {
    final value = _obtain(api, ble, openStore, trackerNow);
    value._views++;
    scheduleMicrotask(() {
      unawaited(value._refreshHistory());
      unawaited(value.refreshReadiness());
      if (!value._settingKnown) unawaited(value.restore());
    });
    return value;
  }

  /// Keeps the account's setting in effect without loading any history, for the
  /// app header. Pair with [detach].
  static ClubProximityController attach(
    ClubProximityApi api, {
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  }) {
    final value = _obtain(api, ble, openStore, trackerNow);
    value._holds++;
    scheduleMicrotask(() => unawaited(value.restore()));
    return value;
  }

  static ClubProximityController _obtain(
    ClubProximityApi api,
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  ) {
    if (clubProximityMock && ble == null) {
      api = MockClubApi(api);
      ble = MockClubBle();
      openStore = MemoryClubOutboxStore.open;
    }
    final account = AuthService.currentId;
    final key = _key(api, account);
    return _instances.putIfAbsent(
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
  }

  /// Turns recognition on from any screen. The screen that asked may close at once.
  static Future<ClubProximityController> enable(
    ClubProximityApi api, {
    BleService? ble,
    Future<ClubOutboxStore> Function()? openStore,
    DateTime Function()? trackerNow,
  }) async {
    final value = acquire(
      api,
      ble: ble,
      openStore: openStore,
      trackerNow: trackerNow,
    );
    try {
      await value.refreshReadiness();
      await value._settled();
      await value.start();
    } finally {
      value.releaseView();
    }
    return value;
  }

  static bool isParticipating(ClubProximityApi api) {
    final owner = _radioOwner;
    return owner != null &&
        owner._keyValue == _key(api, AuthService.currentId) &&
        (owner.active || owner.enabled || owner.cleanupPending);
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

  static ClubProximityController? ownerFor(ClubProximityApi api) =>
      ownerForTransport(api.transport);

  static bool isActiveFor(ClubProximityApi api) =>
      phaseFor(api) == ClubActivityPhase.active;

  final ClubProximityApi api;
  final String _account, _keyValue;
  final BleService _ble;
  final Future<ClubOutboxStore> Function() _openStore;
  final DateTime Function()? _trackerNow;
  int _views = 0, _holds = 0;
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
  bool get mock => api is MockClubApi;

  /// The account's setting as far as this phone knows. Only the member changes it;
  /// interruptions merely pause the recognition.
  bool _enabled = false;
  bool get enabled => _enabled;
  bool get busy => _busy || _changing;

  /// The setting itself is being switched. Turning it off is possible any other time.
  bool get changing => _changing;
  bool get cleanupPending => _radioCleanupPending;
  bool get syncing => _syncing;
  bool get ready => _outbox != null;
  ClubActivityPhase get phase => cleanupPending
      ? ClubActivityPhase.cleanupRequired
      : _stopping || (_changing && !_turningOn)
      ? ClubActivityPhase.stopping
      : _starting || _turningOn
      ? ClubActivityPhase.starting
      : active
      ? ClubActivityPhase.active
      : enabled
      ? ClubActivityPhase.paused
      : _initializing
      ? ClubActivityPhase.initializing
      : ClubActivityPhase.idle;
  ClubBleReadiness get readiness => _readiness;
  bool get checkingReadiness => _checkingReadiness;
  bool get accessDenied => _accessDenied;
  ClubActivityEndReason? get endReason => _endNotices[_keyValue];
  String? get connectionError => _peerCheckError ?? _heartbeatError;
  Duration get elapsed => _elapsed.elapsed;

  /// When each announced member was last near. A new token of the same phone or a
  /// reconnection must not announce the same person again; a new meeting may.
  final _announced = <String, DateTime>{};
  static const _newMeeting = Duration(hours: 2);

  DateTime _clock() => (_trackerNow ?? DateTime.now)();

  /// The setting can stay on for weeks, so the list and the elapsed time are today's.
  DateTime? _listDay;
  void _startNewDay() {
    final today = _dateOnly(_clock());
    if (_listDay == today) return;
    if (_listDay != null) {
      _finished.removeWhere((item) => item.end <= today.millisecondsSinceEpoch);
      final kept = {for (final item in _finished) item.peerKey};
      _peers.removeWhere(
        (token, peer) =>
            !kept.contains(peer.key) &&
            !(_tracker?.activeParticipants.containsKey(token) ?? false),
      );
      _elapsed.reset();
    }
    _listDay = today;
  }

  /// Who a participation token belongs to, as the server told this member.
  final _peers = <String, ClubPeer>{};
  final _finished = <ClubActivityInterval>[];

  ClubPeer _peerOf(String token) =>
      _peers[token] ?? ClubPeer(token, 'RALLY 회원');

  /// Everyone confirmed today since recognition was turned on, those nearby first.
  List<RecognizedMember> get recognized {
    if (!_sameAccount) return const [];
    final near = {
      for (final token in _tracker?.confirmed.keys ?? const <String>[])
        _peerOf(token).key,
    };
    final intervals = [
      ..._finished,
      for (final entry in (_tracker?.confirmed ?? const {}).entries)
        ClubActivityInterval(
          '',
          entry.value.firstSeen.millisecondsSinceEpoch,
          // A zero-length interval would be dropped from the summary.
          entry.value.lastSeen.millisecondsSinceEpoch + 1,
          peerKey: _peerOf(entry.key).key,
        ),
    ];
    final peers = {for (final peer in _peers.values) peer.key: peer};
    final today = (_listDay ?? _dateOnly(_clock())).millisecondsSinceEpoch;
    final result = [
      for (final summary in summarizeClubActivity(intervals, today, 1 << 52))
        if (intervals.where((item) => item.peerKey == summary.peerKey)
            case final own)
          RecognizedMember(
            peers[summary.peerKey] ?? _peerOf(summary.peerKey),
            near: near.contains(summary.peerKey),
            firstAt: DateTime.fromMillisecondsSinceEpoch(
              math.max(today, own.map((item) => item.start).reduce(math.min)),
            ),
            lastAt: DateTime.fromMillisecondsSinceEpoch(
              own.map((item) => item.end).reduce(math.max),
            ),
            total: Duration(milliseconds: summary.durationMs),
          ),
    ];
    return [
      ...result.where((member) => member.near),
      ...result.where((member) => !member.near),
    ];
  }

  /// The previous account of this phone has not released the radio yet.
  bool get anotherActivity {
    final owner = _radioOwner;
    return owner != null &&
        owner != this &&
        (owner.active || owner.busy || owner.cleanupPending);
  }

  void _claimRadio() {
    if (_radioOwner == this || anotherActivity) return;
    _radioOwner = this;
    activityChanges.value++;
  }

  /// Bluetooth may be off: the setting is saved and recognition waits for it.
  static const _canEnable = [
    ClubBleReadiness.ready,
    ClubBleReadiness.bluetoothOff,
    ClubBleReadiness.locationServicesOff,
  ];

  bool get canStart =>
      !enabled &&
      _available &&
      (_canEnable.contains(_readiness) ||
          _readiness == ClubBleReadiness.permissionRequired ||
          _readiness == ClubBleReadiness.unavailable);

  bool get _available =>
      ready &&
      !_initializing &&
      !active &&
      !cleanupPending &&
      !busy &&
      !syncing &&
      !anotherActivity &&
      !_accessDenied &&
      !_checkingReadiness &&
      _sameAccount &&
      _foreground;

  Set<String> _members(ProximityState state) => {
    for (final entry in (_tracker?.activeParticipants ?? const {}).entries)
      if (entry.value == state) _peerOf(entry.key).key,
  };

  /// Seen briefly, or still being checked. Not shown by name until confirmed.
  int get candidateCount =>
      _members(ProximityState.candidate)
          .difference(_members(ProximityState.confirmed))
          .length;

  /// Members, not signals: a phone that restarted is still one person.
  int get confirmedCount => _members(ProximityState.confirmed).length;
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

  /// The member turns recognition on for this account. Stays on until [stop].
  Future<void> start() async {
    if (_disposed || !canStart) return;
    _settingRevision++;
    _update(() {
      _changing = true;
      _turningOn = true;
      _error = null;
      _endNotices.remove(_keyValue);
    });
    try {
      final readiness = await _ble.clubReadiness(requestPermission: true);
      _update(() => _readiness = readiness);
      if (_disposed || !_canEnable.contains(readiness) || !_sameAccount) return;
      await api.setEnabled(true);
      await _outbox!.forgetOff();
      if (_disposed || !_sameAccount) return;
      _update(() {
        _offPending = false;
        _settingKnown = true;
        _enabled = true;
        _replaced = false;
        _scanFailures = 0;
        _listDay = null;
        _announced.clear();
        _peers.clear();
        _finished.clear();
        _elapsed.reset();
      });
      _claimRadio();
    } catch (error) {
      if (error is GroupRequestException && _isAccessFailure(error)) {
        _denyAccess(error.message);
      } else {
        _update(
          () => _error = error is GroupRequestException
              ? error.message
              : '함께 운동하기를 켤 수 없습니다. 블루투스와 서버 연결을 확인해 주세요.',
        );
      }
    } finally {
      _update(() {
        _changing = false;
        _turningOn = false;
      });
      activityChanges.value++;
      _cleanupIfIdle();
    }
    await _resume();
  }

  /// The member turns recognition off, also while it is waiting to continue.
  Future<void> stop() async {
    if (_disposed || _changing) return;
    if (!enabled) return _retryCleanup();
    _settingRevision++;
    _update(() {
      _changing = true;
      _enabled = false;
      _offPending = true;
    });
    try {
      try {
        await _outbox!.rememberOff();
      } catch (_) {
        // Still sent below; only a restart before that could forget it.
      }
      if (active) {
        await _stop(ClubActivityEndReason.manual);
      } else if (cleanupPending) {
        await _retryCleanup();
      } else if (!_busy) {
        _endWaiting(ClubActivityEndReason.manual);
      }
      await _sendOff();
      if (!_disposed) _endNotices[_keyValue] = ClubActivityEndReason.manual;
    } finally {
      _update(() => _changing = false);
      _releaseRadio();
      activityChanges.value++;
      _cleanupIfIdle();
    }
  }

  Future<bool> _sendOff() async {
    if (!_sameAccount) return false;
    try {
      await api.setEnabled(false);
      await _outbox?.forgetOff();
      _update(() {
        _offPending = false;
        _settingKnown = true;
        if (_error == _offError) _error = null;
      });
      return true;
    } catch (_) {
      _update(() => _error = _offError);
      return false;
    }
  }

  static const _offError = '이 휴대전화의 인식은 껐지만 서버에 전하지 못했습니다. 연결되면 자동으로 다시 전합니다.';

  /// Applies the account's saved setting. Never asks for a permission.
  Future<void> restore() async {
    if (_disposed || _restoring || busy || !ready || !_sameAccount) return;
    _restoring = true;
    final revision = _settingRevision;
    try {
      if (_offPending) {
        _update(() => _changing = true);
        try {
          await _sendOff();
        } finally {
          _update(() => _changing = false);
        }
        return;
      }
      if (enabled) return;
      final on = await api.enabled();
      if (_disposed || !_sameAccount || revision != _settingRevision) return;
      _update(() {
        _settingKnown = true;
        if (_accessDenied) {
          _accessDenied = false;
          if (!cleanupPending) _error = null;
        }
        if (on) {
          _enabled = true;
          _replaced = false;
          _endNotices.remove(_keyValue);
        }
      });
      if (on) _claimRadio();
    } catch (_) {
      // Unknown is not off: tried again by the timer or when the app returns.
    } finally {
      _restoring = false;
      _update(() {});
      _cleanupIfIdle();
    }
    await _resume();
  }

  /// Continues on this phone after a missing permission or another phone took over.
  Future<void> continueHere() async {
    if (_disposed || !enabled || active || busy) return;
    _replaced = false;
    try {
      final readiness = await _ble.clubReadiness(requestPermission: true);
      _update(() => _readiness = readiness);
    } catch (_) {
      _update(() => _readiness = ClubBleReadiness.unavailable);
    }
    await _resume();
  }

  void _endWaiting(ClubActivityEndReason reason) {
    _update(() {
      _enabled = false;
      _endNotices[_keyValue] = reason;
      _error = null;
    });
    _releaseRadio();
    _cleanupIfIdle();
  }

  /// Continues after the app or Bluetooth comes back. Never asks for a permission.
  Future<void> _resume() async {
    if (_resuming || !enabled || active || busy || _disposed) return;
    if (!_sameAccount) return _endWaiting(ClubActivityEndReason.accountChanged);
    if (_replaced || cleanupPending || !_foreground) return;
    _claimRadio();
    _resuming = true;
    try {
      await refreshReadiness();
      await _settled();
      if (enabled && _readiness == ClubBleReadiness.ready) {
        await _start();
      }
    } finally {
      _resuming = false;
    }
  }

  /// Waits for work that briefly prevents a start, such as opening the local store.
  Future<void> _settled() async {
    bool idle() =>
        _disposed ||
        !(_initializing ||
            _checkingReadiness ||
            _syncing ||
            _restoring ||
            busy);
    if (idle()) return;
    final done = Completer<void>();
    void check() {
      if (idle() && !done.isCompleted) done.complete();
    }

    addListener(check);
    try {
      await done.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      // canStart decides.
    } finally {
      if (!_disposed) removeListener(check);
    }
  }

  Future<void> _retryCleanup() async {
    if (cleanupPending && !_busy) {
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

  void detach() {
    if (_holds > 0) _holds--;
    scheduleMicrotask(_cleanupIfIdle);
  }

  void _cleanupIfIdle() {
    if (!_disposed &&
        _views == 0 &&
        _holds == 0 &&
        !active &&
        !enabled &&
        !cleanupPending &&
        !busy &&
        !_syncing &&
        !_restoring &&
        !_initializing &&
        (!_sameAccount || pending == 0) &&
        _persisting == null &&
        _unpersisted.isEmpty) {
      _instances.remove(_keyValue);
      dispose();
    }
  }

  void _releaseRadio() {
    if (_radioOwner == this && !cleanupPending && !enabled) {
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
  int _scanFailures = 0, _settingRevision = 0;
  bool _changing = false,
      _turningOn = false,
      _restoring = false,
      _settingKnown = false,
      _offPending = false,
      _replaced = false;
  bool _busy = false,
      _resuming = false,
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

  /// Inactive still shows the app, for example under the notification shade.
  static bool _visible(AppLifecycleState? state) =>
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
  bool get _foreground => _visible(WidgetsBinding.instance.lifecycleState);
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
      );
      final initialQueue = await outbox.snapshot();
      _offPending = await outbox.offPending();
      if (_disposed || !_sameAccount) return;
      _update(() => _outbox = outbox);
      _applyQueueReport(initialQueue);
      _retryTimer = Timer.periodic(const Duration(seconds: 15), (_) {
        if (!_sameAccount && !active && !cleanupPending) {
          if (enabled) _endWaiting(ClubActivityEndReason.accountChanged);
          _cleanupIfIdle();
          return;
        }
        _refreshTick++;
        if (cleanupPending && !_busy) unawaited(_retryCleanup());
        // Repeated failures are tried less often, but never give up.
        final slowly = _refreshTick % 4 == 0;
        if (enabled && !active && (_scanFailures < 4 || slowly)) {
          unawaited(_resume());
        }
        if (_offPending || (!_settingKnown && slowly)) unawaited(restore());
        unawaited(_sync());
        if (_refreshTick % 2 == 0 &&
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
    await restore();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_visible(state) && _starting && _startServerWork) {
      _startInvalidated = true;
    }
    if (!_visible(state) && _lease != null && !_stopping) {
      unawaited(_stop(ClubActivityEndReason.background));
    } else if (state == AppLifecycleState.resumed) {
      _replaced = false;
      if (!ready) unawaited(_initialize());
      if (cleanupPending && !_busy) unawaited(_retryCleanup());
      if (enabled && !active) {
        unawaited(_settled().then((_) => _resume()));
      } else if (!active) {
        if (_views > 0) unawaited(refreshReadiness());
        unawaited(restore());
      }
      unawaited(_sync());
      if (_views > 0) unawaited(_refreshHistory());
    }
  }

  /// Connects this phone while the setting is on.
  Future<void> _start() async {
    if (!enabled || !_available || _disposed) return;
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
      if (!_canContinueStart) {
        if (enabled) {
          _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        }
        return;
      }
      _startServerWork = true;
      issued = await api.start();
      // 기록해 두면 비정상 종료 뒤에도 방문 시 토큰 중지를 재시도한다.
      await _outbox!.rememberLease(issued.token, issued.expiresAtMs);
      if (!_canContinueStart) {
        if (enabled) {
          _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        }
        await _release(issued);
        return;
      }
      _lastHeartbeat = 0;
      _queued.clear();
      _eligibleUntil.clear();
      _retryAfter.clear();
      _checking.clear();
      _advertisingAttempted = true;
      await _ble.startClubAdvertising(issued.token);
      if (!_canContinueStart ||
          DateTime.now().millisecondsSinceEpoch >= issued.expiresAtMs) {
        if (enabled) {
          _endNotices[_keyValue] = ClubActivityEndReason.startInterrupted;
        }
        await _release(issued);
        return;
      }
      final lease = issued;
      _lease = lease;
      _startNewDay();
      _tracker = ProximityTracker<String>(
        now: _trackerNow,
        exitRssi: -76,
        timeout: const Duration(seconds: 8),
      );
      final held = Stopwatch()..start();
      _elapsed.start();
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
            : DateTime.now().millisecondsSinceEpoch >=
                  lease.expiresAtMs - _renewBeforeMs
            ? ClubActivityEndReason.expired
            : null;
        if (reason != null) {
          unawaited(
            _stop(reason).then((_) {
              // Only the token is over, not the setting. A wrong phone clock must
              // not turn this into a tight loop; the timer tries again later.
              if (reason == ClubActivityEndReason.expired &&
                  held.elapsed >= const Duration(minutes: 1)) {
                return _resume();
              }
            }),
          );
          return;
        }
        _startNewDay();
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
        _update(() {}); // Elapsed time updates once per second.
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
      } else if (error is GroupRequestException && error.statusCode == 409) {
        // The server only refuses to start when the account turned it off.
        if (enabled) _endWaiting(ClubActivityEndReason.disabledElsewhere);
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

  static const _renewBeforeMs = 60 * 1000;

  bool get _canContinueStart =>
      !_disposed &&
      enabled &&
      !_startInvalidated &&
      _foreground &&
      _sameAccount &&
      !_accessDenied;

  void _scanFailed(ClubProximityLease lease) {
    if (_lease != lease) return;
    _update(() => _error = '블루투스 탐색이 중단되었습니다. 자동으로 다시 시도합니다.');
    unawaited(_stop(ClubActivityEndReason.scanFailed, preserveError: true));
  }

  bool _isAccessFailure(GroupRequestException error) =>
      error.isAuthorizationFailure;

  void _denyAccess(String message) {
    _historyRevision++;
    _update(() {
      _settingKnown = false;
      _accessDenied = true;
      _dayHistory = null;
      _historyError = message;
      _error = message;
    });
    if (active) {
      unawaited(
        _stop(ClubActivityEndReason.authorizationLost, preserveError: true),
      );
    } else if (enabled && !_stopping) {
      _enabled = false;
      _releaseRadio();
    }
  }

  /// Asks the server now instead of waiting for the next status check.
  @visibleForTesting
  Future<void> checkToken() async {
    if (_lease case final lease?) await _heartbeat(lease);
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
          await _tokenRefused(lease);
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

  /// The token ended early: another phone started, or the setting was turned off.
  Future<void> _tokenRefused(ClubProximityLease lease) async {
    if (DateTime.now().millisecondsSinceEpoch >=
        lease.expiresAtMs - 5 * _renewBeforeMs) {
      await _stop(ClubActivityEndReason.expired);
      return _resume();
    }
    final bool on;
    try {
      on = await api.enabled();
    } catch (_) {
      return; // Asked again with the next status check.
    }
    if (_lease != lease) return;
    await _stop(
      on
          ? ClubActivityEndReason.replaced
          : ClubActivityEndReason.disabledElsewhere,
    );
  }

  void _onSignal(ClubProximityLease lease, ClubBleObservation signal) {
    if (_disposed || _lease != lease || !_foreground || !_sameAccount) return;
    _scanFailures = 0;
    if (!_tracker!.accepts(signal.token, signal.rssi)) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now >= lease.expiresAtMs) return;
    if ((_eligibleUntil[signal.token] ?? 0) > now) {
      final tracker = _tracker!;
      final before = tracker.completedCount;
      final changed = tracker.observe(signal.token, signal.rssi);
      // Announce each member once, even if they reconnect or return with a new
      // token. Tracking and saving continue normally.
      final met = _announced[_peerOf(signal.token).key];
      if (tracker.activeParticipants[signal.token] ==
          ProximityState.confirmed) {
        _announced[_peerOf(signal.token).key] = _clock();
      }
      if (changed == ProximityState.confirmed &&
          (met == null || _clock().difference(met) >= _newMeeting)) {
        _confirmations.value = ClubProximityConfirmation(
          confirmedCount,
          peer: _peers[signal.token],
          mock: mock,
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
        if (result.peer case final peer?) {
          // Keep what was recorded before today's activity, not a moving count.
          _peers.putIfAbsent(token, () => peer);
        }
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
        unawaited(_tokenRefused(lease));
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
      if (_queued.add(session)) {
        _unpersisted[session] = lease.token;
        _finished.add(
          ClubActivityInterval(
            '',
            session.startedAt.millisecondsSinceEpoch,
            session.endedAt.millisecondsSinceEpoch,
            peerKey: _peerOf(session.participantId).key,
          ),
        );
      }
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
    if (reason == ClubActivityEndReason.scanFailed) _scanFailures++;
    if (reason == ClubActivityEndReason.replaced) _replaced = true;
    _update(() {
      _lease = null;
      // Every other reason only pauses: the account's setting stays on.
      if (const [
        ClubActivityEndReason.accountChanged,
        ClubActivityEndReason.authorizationLost,
        ClubActivityEndReason.disabledElsewhere,
      ].contains(reason)) {
        _enabled = false;
      }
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
    // Returned to the app before the stop had finished.
    if (reason == ClubActivityEndReason.background && _foreground) {
      unawaited(_resume());
    }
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
