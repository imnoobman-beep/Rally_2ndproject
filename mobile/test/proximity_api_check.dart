import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rally_mobile/services/proximity/proximity_api.dart';
import 'package:rally_mobile/services/proximity/proximity_session.dart';
import 'package:rally_mobile/services/proximity/proximity_sync.dart';

/// Flutter 장치나 HTTP 서버 없이 API 계약과 재전송 상태를 검증한다.
Future<void> main() async {
  int checks = 0;
  void check(bool condition, String label) {
    if (!condition) throw StateError(label);
    checks++;
  }

  final started = DateTime.utc(2026, 12, 23, 1);
  final session = ProximitySession<int>(
    participantId: 102,
    startedAt: started,
    endedAt: started.add(const Duration(seconds: 15)),
  );
  final body = {
    'observerId': 101,
    'participantId': 102,
    'startedAtMs': session.startedAt.millisecondsSinceEpoch,
    'endedAtMs': session.endedAt.millisecondsSinceEpoch,
  };
  final response = {'id': 7, ...body, 'durationMs': 15000};
  final requests = <http.Request>[];
  var fail = true;
  var wrong = false;
  Completer<http.Response>? hold;
  final requestReached = Completer<void>();

  final api = ProximityApi(
    baseUrl: 'http://localhost:8080/rally-mvc/api',
    client: MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET') {
        return http.Response(jsonEncode([response]), 200);
      }
      if (hold != null) {
        if (!requestReached.isCompleted) requestReached.complete();
        return hold.future;
      }
      if (fail) return http.Response('temporary failure', 503);
      return http.Response(
        jsonEncode(wrong ? {...response, 'observerId': 102} : response),
        200,
      );
    }),
  );
  final sync = ProximitySync(api);

  try {
    check(
      sync.stateOf(session).status == ProximityUploadStatus.pending,
      'pending',
    );
    await sync.upload(101, session);
    check(
      sync.stateOf(session).status == ProximityUploadStatus.failed,
      'failed upload',
    );
    check(requests.single.method == 'POST', 'POST method');
    check(
      requests.single.url.path == '/rally-mvc/api/practice/proximity',
      'POST path',
    );
    final sent = jsonDecode(requests.single.body) as Map<String, dynamic>;
    check(
      sent.length == body.length &&
          body.entries.every((entry) => sent[entry.key] == entry.value),
      'JSON request',
    );
    check(
      requests.single.headers['Content-Type']!.contains('application/json'),
      'JSON header',
    );

    fail = false;
    await sync.upload(101, session);
    check(
      sync.stateOf(session).status == ProximityUploadStatus.saved,
      'retry saved',
    );
    check(sync.stateOf(session).serverId == 7, 'server id');
    check(requests.length == 2, 'retry sends once');
    check(requests[0].body == requests[1].body, 'retry body unchanged');
    await sync.upload(101, session);
    check(requests.length == 2, 'already saved does not send again');

    final history = await api.history(101);
    check(
      history.single.id == 7 && history.single.session.duration.inSeconds == 15,
      'history response',
    );
    check(
      requests.last.url.queryParameters['observerId'] == '101',
      'history observer',
    );
    check(requests.last.method == 'GET', 'GET method');

    // 응답이 지연될 때 동일 기록 재전송은 차단한다.
    final anotherSync = ProximitySync(api);
    hold = Completer<http.Response>();
    final sending = anotherSync.upload(101, session);
    check(
      anotherSync.stateOf(session).status == ProximityUploadStatus.sending,
      'sending',
    );
    await requestReached.future;
    await anotherSync.upload(101, session);
    check(requests.length == 4, 'in-flight duplicate blocked');
    hold.complete(http.Response(jsonEncode(response), 200));
    await sending;
    check(
      anotherSync.stateOf(session).status == ProximityUploadStatus.saved,
      'delayed saved',
    );
    hold = null;

    // 잘못된 서버 응답은 저장 성공으로 표현하지 않는다.
    wrong = true;
    final invalidSync = ProximitySync(api);
    await invalidSync.upload(101, session);
    check(
      invalidSync.stateOf(session).status == ProximityUploadStatus.failed,
      'invalid response',
    );
  } finally {
    api.close();
  }

  stdout.writeln('PASS: $checks HTTP contract / upload state checks');
}
