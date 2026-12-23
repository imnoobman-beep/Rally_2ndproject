import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:flutter_ble_peripheral/flutter_ble_peripheral.dart';
import 'package:permission_handler/permission_handler.dart';

class BleService {
  static const serviceUuid = '8f32a001-4b20-4c90-8d10-123456789abc';

  final _scanner = FlutterReactiveBle();
  final _advertiser = FlutterBlePeripheral();

  // 블루투스 권한 요청
  Future<bool> requestPermissions() async {
    final permissions = await [
      Permission.bluetoothScan,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
    ].request();

    return permissions.values.every((status) => status.isGranted);
  }

  // BLE 신호 송신
  Future<void> startAdvertising() async {
    await _advertiser.start(
      advertiseData: const AdvertiseDataCore(serviceUuid: serviceUuid),
    );
  }

  // 주변 BLE 신호 탐색
  Stream<DiscoveredDevice> scan() {
    return _scanner.scanForDevices(
      withServices: [Uuid.parse(serviceUuid)],
      scanMode: ScanMode.lowLatency,
    );
  }

  // BLE 신호 송신 종료
  Future<void> stopAdvertising() async {
    await _advertiser.stop();
  }
}
