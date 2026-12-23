# BLE 4차 실습: 서버와 DB 연결

## 준비 (로컬 개발 환경 전용)

1. MySQL Workbench에서 기존 로컬 rally DB에 접속하여 `src/main/resources/ble-practice-schema.sql` 전체를 실행한다.
   - 실습 테이블 `ble_practice_session`만 생성한다.
   - 반복 실행 시 기존 이력을 보존한다. `rally.sql`이나 초기화 SQL은 실행하지 않는다.
2. STS의 Tomcat 실행 설정(Servers → 서버 더블클릭 → Open launch configuration → Arguments → VM arguments)에
   `-Dspring.profiles.active=ble-practice`를 추가한다. 기존 JVM 옵션은 유지한다.
   - 다른 활성 프로필이 있다면 쉼표로 구분해 `ble-practice`를 추가한다.
   - 이 프로필을 활성화하지 않으면 실습 API는 등록되지 않는다.
   - 가상의 참가자만 사용하며 실제 회원 인증은 없으므로 외부에 공개하지 않는다.
3. 프로젝트를 재배포하고 Tomcat을 재시작한다.
4. PC 브라우저에서 아래 주소로 GET 요청을 보내 확인한다.
   - http://localhost:8080/rally-mvc/api/practice/proximity?observerId=101
   - 새 DB에서는 빈 JSON 배열 `[]`를 기대한다.

## 두 에뮬레이터 실행

```powershell
cd mobile
flutter run -d emulator-5554 -t lib/services/ble_practice.dart
```

별도 터미널:

```powershell
cd mobile
flutter run -d emulator-5556 -t lib/services/ble_practice.dart
```

Android 디버그 환경은 기존 `api_endpoint.dart`의 `10.0.2.2:8080` 설정을 사용한다.
서버 포트 등이 다르면 `--dart-define=RALLY_API_BASE_URL=...`로 변경한다.

- 5554에서 참가자 A, 5556에서 참가자 B 선택 → 양쪽 송수신 시작.
- 10초 이상 근접 확정 후 종료하면 POST가 자동 전송된다.
- 각 앱의 이번 실행 이력에 DB 저장 완료와 서버 ID가 표시되는지 확인한다.
- DB 이력 조회 버튼으로 실제 서버의 최근 100건을 조회한다.
- 앱 재실행 후 동일 참가자를 선택하여 DB 이력 조회로 영속 저장을 확인한다.
- 서버 연결을 일시적으로 끊고 저장 실패를 확인한 후 연결을 복구하여 재전송한다.
- 서버는 관측자, 상대 참가자, 시작/종료 밀리초가 모두 동일한 기록을 유니크 키로 중복 방지한다.
- A→B와 B→A는 각자의 독립 관측이다. 두 관측을 하나의 공식 활동으로 확정하는 기능은 이번 실습 범위에 포함하지 않는다.

## Workbench 확인 쿼리

```sql
SELECT id, observer_id, participant_id,
       FROM_UNIXTIME(started_at_ms / 1000) AS started_at_session_tz,
       FROM_UNIXTIME(ended_at_ms / 1000) AS ended_at_session_tz,
       (ended_at_ms - started_at_ms) / 1000 AS duration_seconds
FROM rally.ble_practice_session
ORDER BY id DESC;
```

변환 시간 표시는 MySQL 세션의 시간대에 따른다. 실제 저장값은 Unix epoch 밀리초이다.
실패한 미전송 활동은 메모리에서만 재시도 가능하므로 앱을 완전히 종료하면 사라진다.
