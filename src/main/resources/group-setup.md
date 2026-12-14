# 모임 탭 로컬 실행

기존 `rally` MySQL 데이터베이스를 선택하고 아래 SQL을 순서대로 실행합니다. 각 파일을 다시 실행해도 기존 행은 유지됩니다.

1. `group-recruitment.sql`
2. `group-applications.sql`
3. `group-clubs.sql`
4. `group-club-community.sql`

기존 경기 데이터가 있는 환경에선 테이블을 재생성하는 `rally.sql`을 다시 실행하지 마세요.

## Chrome에서 조회 확인

1. STS에서 RALLY가 배포된 Tomcat을 `8080`으로 시작합니다. 코드 변경을 가져온 뒤에는 Tomcat에 프로젝트를 다시 게시(Publish)하고 재시작합니다.
2. Chrome에서 `http://localhost:8080/rally-mvc/api/groups/recruitments`를 열어 목록을 확인합니다. 등록된 글이 없으면 `[]`가 반환됩니다.
3. `mobile` 폴더에서 `flutter run -d chrome`을 실행하고 모임 탭에서 파트너 모집과 동호회 목록을 확인합니다.

## 두 사용자로 확인

서버를 시작할 때 로컬 개발 환경에만 환경 변수 `RALLY_GROUP_DEMO_ENABLED=true`를 설정합니다. 운영에서는 기본값인 비활성화를 유지합니다. 이 설정은 실제 로그인 연동 전의 로컬 시연용입니다.

`mobile` 폴더에서 앱을 각각 실행합니다.

- 주최자 — `flutter run --dart-define=RALLY_GROUP_DEMO_ACTOR=host`
- 참가자 — `flutter run --dart-define=RALLY_GROUP_DEMO_ACTOR=guest`

백엔드 주소를 따로 지정하려면 `--dart-define=RALLY_API_BASE_URL=http://localhost:8080/rally-mvc/api`의 주소 부분을 실행 기기에서 접근할 수 있는 주소로 바꿉니다.

- 모집 글 등록 → 참가 신청 → 작성자가 승인 → 참가자 내 활동에서 확정 확인
- 동호회 만들기 → 이름·지역 검색 → 가입 신청·승인 → 공지·일정 확인 → 참석·취소

기존 모집 글은 계속 조회할 수 있습니다. 작성자가 기록되어 있지 않은 글에는 참가 신청을 열지 않습니다.
