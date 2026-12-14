# RALLY 모임 탭 로컬 실행

## 데이터베이스와 서버

MySQL Workbench에서 `rally`를 선택하고 아래 SQL 파일을 순서대로 실행합니다. 이미 모임 테이블이 있는 환경에서는 누락된 파일만 실행하면 됩니다. 마지막 파일은 1차 모임 탭의 추가 테이블과 뷰를 만들며 기존 데이터를 보존합니다.

1. `group-recruitment.sql`
2. `group-applications.sql`
3. `group-clubs.sql`
4. `group-club-community.sql`
5. `group-phase-one.sql`

모임 외 기존 데이터나 기능이 있는 환경에서는 `rally.sql`을 다시 실행할 필요가 없습니다. 데이터베이스 계정에는 신청 및 관리 기능에 필요한 조회, 추가, 수정, 삭제 권한이 필요합니다.

Tomcat을 다시 배포한 뒤 `http://localhost:8080/rally-mvc/api/groups/clubs`와 `http://localhost:8080/rally-mvc/api/groups/recruitments`를 확인합니다. 데이터가 없으면 `[]`가 표시됩니다.

## 두 사용자로 확인하기

로컬 Tomcat 실행 환경에 `RALLY_GROUP_DEMO_ENABLED=true`를 설정합니다. `mobile`에서 두 터미널로 실행합니다.

```powershell
flutter run -d chrome --dart-define=RALLY_GROUP_DEMO_ACTOR=host
flutter run -d chrome --dart-define=RALLY_GROUP_DEMO_ACTOR=guest
```

Tomcat 주소가 다르면 두 명령에 같은 `--dart-define=RALLY_API_BASE_URL=http://localhost:8080/rally-mvc/api`를 추가하고 포트와 경로를 맞춥니다.

1. 운영자 화면의 **MY 동호회**에서 동호회를 개설합니다. 일반 사용자 화면의 **동호회 찾기**에서 가입을 신청하고 운영자 화면의 **회원**에서 승인합니다.
2. 운영자가 정원과 신청 기한이 있는 일정을 등록합니다. 회원 화면의 **일정**에서 참석을 신청·취소하고 참가자를 확인합니다.
3. 외부 게스트 흐름을 확인하려면 일반 사용자가 기존 회원인 경우 먼저 탈퇴합니다. 운영자가 **일정 → 게스트 모집**을 등록하고 일반 사용자가 **모집**에서 신청합니다. 운영자가 승인하면 일정 참가자와 정원에 반영됩니다.
4. **모임 → MY 동호회 → 내 모임 활동**에서 각 계정의 소속, 가입 신청, 참가 일정, 작성 글과 모집 신청을 확인합니다.

동호회원 모집으로 접수한 가입 신청도 동호회 **회원**과 모집 상세에서 같은 신청으로 보입니다. 게스트 모집과 회원 참가가 일정 전체 정원을 공유합니다. 수동 마감 후 기존 신청은 모집 기한과 정원 안에서 승인할 수 있습니다. 모집에 신청 내역이 생기면 제목과 설명을 수정할 수 있습니다.

## 팀 협의 항목

- 공통 로그인과 공개 프로필 연동, 동호회 공개 범위 및 운영진 역할 분담
- 대표 이미지 업로드와 저장소, 체육관 위치 데이터와 거리순
- 공통 급수·구력과 회원 구성 필터, 문의·알림 채널
- 회비 장부와 정산, 경기 기록·영상 분석 연계

로컬 개발용 사용자 기능은 기본값으로 비활성화되어 있습니다.
