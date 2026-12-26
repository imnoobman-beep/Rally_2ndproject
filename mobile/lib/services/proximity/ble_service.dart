import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_ble_peripheral/flutter_ble_peripheral.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble_identity.dart';
import 'club_ble_token.dart';

/// BLE 원시 신호에서 실습 참가자로 해석한 결과. 기기 주소는 보관하지 않는다.
class BleObservation {
  final BleIdentity peer;
  final int rssi;

  const BleObservation({required this.peer, required this.rssi});
}

class ClubBleObservation {
  final String token;
  final int rssi;

  const ClubBleObservation(this.token, this.rssi);
}

enum ClubBleReadiness {
  checking,
  ready,
  unsupported,
  permissionRequired,
  permissionBlocked,
  bluetoothOff,
  locationServicesOff,
  unavailable,
}

class ClubBleUnavailable implements Exception {
  final ClubBleReadiness readiness;
  const ClubBleUnavailable(this.readiness);
}

class BleService {
  static const _clubChannel = MethodChannel('rally/club_proximity');
  static const _clubPermissions = [
    Permission.bluetoothScan,
    Permission.bluetoothAdvertise,
    Permission.bluetoothConnect,
  ];
  // 기존 실습의 참가자 코드 광고와 분리된 UUID.
  static const clubServiceUuid = '8f32a002-4b20-4c90-8d10-123456789abc';
  static final _clubUuid = Uuid.parse(clubServiceUuid);
  static const serviceUuid = '8f32a001-4b20-4c90-8d10-123456789abc';
  static final _serviceDataUuid = Uuid.parse(serviceUuid);

  // Do not initialize a native BLE plugin until a supported device actually
  // needs it. This also lets a test service override the BLE operations.
  late final _scanner = FlutterReactiveBle();
  late final _advertiser = FlutterBlePeripheral();

  static ClubBleReadiness _readinessOf(BleStatus status) => switch (status) {
    BleStatus.ready => ClubBleReadiness.ready,
    BleStatus.unsupported => ClubBleReadiness.unsupported,
    BleStatus.unauthorized => ClubBleReadiness.permissionRequired,
    BleStatus.poweredOff => ClubBleReadiness.bluetoothOff,
    BleStatus.locationServicesDisabled => ClubBleReadiness.locationServicesOff,
    BleStatus.unknown => ClubBleReadiness.checking,
  };

  /// Only this feature requires Android 12+; the original practice API is unchanged.
  Future<ClubBleReadiness> clubReadiness({
    bool requestPermission = false,
  }) async {
    try {
      if (kIsWeb ||
          !Platform.isAndroid ||
          (await _clubChannel.invokeMethod<int>('androidSdk') ?? 0) < 31) {
        return ClubBleReadiness.unsupported;
      }
      final permissions = requestPermission
          ? (await _clubPermissions.request()).values.toList()
          : await Future.wait(_clubPermissions.map((p) => p.status));
      if (permissions.any((s) => s.isPermanentlyDenied || s.isRestricted)) {
        return ClubBleReadiness.permissionBlocked;
      }
      if (permissions.any((s) => !s.isGranted)) {
        return ClubBleReadiness.permissionRequired;
      }
      // The advertising capability check is independent of scan capability.
      final status = await _scanner.statusStream
          .firstWhere((s) => s != BleStatus.unknown)
          .timeout(const Duration(seconds: 5));
      final readiness = _readinessOf(status);
      if (readiness != ClubBleReadiness.ready) return readiness;
      return await _advertiser.isSupported
          ? ClubBleReadiness.ready
          : ClubBleReadiness.unsupported;
    } catch (_) {
      return ClubBleReadiness.unavailable;
    }
  }

  Stream<ClubBleReadiness> get clubReadinessChanges => _scanner.statusStream
      .where((s) => s != BleStatus.unknown)
      .map(_readinessOf)
      .distinct();

  Future<bool> openClubSettings(ClubBleReadiness readiness) async {
    if (readiness == ClubBleReadiness.bluetoothOff) {
      return await _clubChannel.invokeMethod<bool>('bluetoothSettings') ??
          false;
    }
    if (readiness == ClubBleReadiness.locationServicesOff) {
      return await _clubChannel.invokeMethod<bool>('locationSettings') ?? false;
    }
    return openAppSettings();
  }

  // 블루투스 권한 요청
  Future<bool> requestPermissions() async {
    if (!Platform.isAndroid) return false;
    final permissions = await [
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
    ].request();

    return permissions.values.every((status) => status.isGranted);
  }

  // Android 광고 패킷에 서비스 UUID와 참가자 식별 데이터를 함께 담는다.
  Future<void> startAdvertising(BleIdentity local) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('이번 BLE 사용자 식별 실습은 Android 전용입니다.');
    }

    final state = await _advertiser.start(
      advertiseData: AndroidAdvertiseData(
        serviceDataUuid: serviceUuid,
        serviceData: local.encode(),
      ),
    );
    if (state != PeripheralBluetoothState.ready) {
      throw StateError('BLE 송신 준비 실패: ${state.name}');
    }
  }

  // 우리 서비스 데이터에 해당하며, 해석 가능한 다른 참가자의 신호만 반환.
  static BleObservation? parseObservation(
    DiscoveredDevice device, {
    required BleIdentity local,
  }) {
    final payload = device.serviceData[_serviceDataUuid];
    final peer = BleIdentity.decodePeer(payload, local: local);
    if (peer == null) return null;

    return BleObservation(peer: peer, rssi: device.rssi);
  }

  Stream<BleObservation> scan(BleIdentity local) async* {
    // 서비스 UUID 목록과 서비스 데이터의 UUID는 광고의 서로 다른 필드다.
    // 서비스 데이터를 읽기 위해 탐색 후 앱에서 UUID를 검사한다.
    // 두 필드에 128비트 UUID를 중복 송신하면 기존 광고 크기에 담을 수 없다.
    await for (final device in _scanner.scanForDevices(
      withServices: [],
      scanMode: ScanMode.lowLatency,
    )) {
      final observation = parseObservation(device, local: local);
      if (observation != null) yield observation;
    }
  }

  Future<void> startClubAdvertising(String token) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('동호회 BLE 실습은 Android 전용입니다.');
    }

    final state = await _advertiser.start(
      advertiseData: AndroidAdvertiseData(
        serviceDataUuid: clubServiceUuid,
        serviceData: ClubBleToken.encode(token),
      ),
    );
    if (state != PeripheralBluetoothState.ready) {
      throw ClubBleUnavailable(switch (state) {
        PeripheralBluetoothState.turnedOff => ClubBleReadiness.bluetoothOff,
        PeripheralBluetoothState.unsupported => ClubBleReadiness.unsupported,
        PeripheralBluetoothState.denied => ClubBleReadiness.permissionRequired,
        PeripheralBluetoothState.permanentlyDenied ||
        PeripheralBluetoothState.restricted =>
          ClubBleReadiness.permissionBlocked,
        _ => ClubBleReadiness.unavailable,
      });
    }
  }

  static ClubBleObservation? parseClubObservation(
    DiscoveredDevice device,
    String ownToken,
  ) {
    final token = ClubBleToken.decode(device.serviceData[_clubUuid]);
    if (token == null || token == ownToken) return null;
    return ClubBleObservation(token, device.rssi);
  }

  Stream<ClubBleObservation> scanClub(String ownToken) => clubObservations(
    _scanner.scanForDevices(withServices: [], scanMode: ScanMode.lowLatency),
    ownToken,
  );

  // async*의 await for로 만들면 다음 회원 신호가 올 때까지 구독 취소가 끝나지 않는다.
  // 상대가 먼저 종료하면 신호가 더 오지 않으므로 변환만 하여 취소를 바로 전달한다.
  static Stream<ClubBleObservation> clubObservations(
    Stream<DiscoveredDevice> devices,
    String ownToken,
  ) => devices.expand((device) {
    final observation = parseClubObservation(device, ownToken);
    return [?observation];
  });

  // BLE 신호 송신 종료
  Future<void> stopAdvertising() async {
    final state = await _advertiser.stop();
    if (await _advertiser.isAdvertising) {
      throw StateError('BLE advertising is still active: ${state.name}');
    }
  }
}
