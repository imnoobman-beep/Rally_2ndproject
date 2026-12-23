import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

import 'proximity/ble_service.dart';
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
  final _tracker = ProximityTracker();

  Timer? _expiryTimer;

  StreamSubscription<DiscoveredDevice>? _subscription;

  String status = '대기 중';

  Future<void> start() async {
    final granted = await _bleService.requestPermissions();

    if (!granted) {
      setState(() => status = '권한이 필요합니다.');
      return;
    }

    try {
      await _bleService.startAdvertising();

      _subscription = _bleService.scan().listen(
        (device) {
          final state = _tracker.observe(device.id, device.rssi);

          if (state == ProximityState.candidate) {
            debugPrint('근접 후보: ${device.id}');
          }

          if (state == ProximityState.confirmed) {
            debugPrint('근접 확인: ${device.id}');
          }
        },
        onError: (Object error) {
          debugPrint('탐색 오류: $error');
        },
      );
      _expiryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final expired = _tracker.removeExpired();

        for (final id in expired) {
          debugPrint('근접 종료: $id');
        }
      });

      if (mounted) {
        setState(() => status = 'BLE 송수신 시작');
      }
    } catch (error) {
      await _bleService.stopAdvertising();
      if (mounted) {
        setState(() => status = '오류: $error');
      }
    }
  }

  Future<void> stop() async {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _tracker.clear();

    await _subscription?.cancel();
    _subscription = null;

    await _bleService.stopAdvertising();

    if (mounted) {
      setState(() => status = '종료');
    }
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _tracker.clear();
    _subscription?.cancel();
    _bleService.stopAdvertising();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BLE 실습')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(status),
            ElevatedButton(
              onPressed: () async {
                if (_subscription == null) await start();
              },
              child: const Text('송수신 시작'),
            ),
            ElevatedButton(onPressed: stop, child: const Text('종료')),
          ],
        ),
      ),
    );
  }
}
