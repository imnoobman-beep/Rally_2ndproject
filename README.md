# RALLY MVC API
JDK 11, Spring MVC 5.3, Maven WAR, Tomcat 9. Flutter 팀은 JSON API를 호출합니다. 각 기능 폴더 안의 controller → command → dao 순서로 요청을 처리하고 dto로 응답합니다.

## STS 실행
File → Import → Maven → Existing Maven Projects에서 pom.xml이 있는 폴더를 선택합니다. Maven 웹 프로젝트 지원(m2e-wtp)이 설치된 STS에서 프로젝트를 우클릭해 Run As → Run on Server → Tomcat 9를 선택합니다.
기본 컨텍스트 경로는 /rally-mvc 입니다. 루트 주소에 접속하면 API 목록이 표시됩니다.

## MySQL 설정
1. 공용 `src/main/resources/rally.sql`은 새 환경에서만 실행합니다. 현재 `DROP DATABASE IF EXISTS rally`가 포함되어 기존 데이터가 삭제됩니다. 모임 탭은 [group-schema.sql](src/main/resources/group-schema.sql)을 별도로 실행해 테이블과 뷰를 준비합니다. 장소 데이터 통합 이후 기존 DB에서도 이 파일을 다시 실행해야 합니다(기존 동호회·일정·모집에 nullable venue_info JSON 열을 추가하며 이름과 데이터는 유지). 기존 DB에 rally.sql 또는 group-reset.sql을 실행하지 마세요.
   - 모임 DB 갱신은 `group-schema.sql` 전체 실행만 사용하며, 테스트 더미 데이터는 선택적으로 `group-seed.sql`, 변경 이력은 `migrations/`로 관리합니다. `group-reset.sql`은 개발 데이터 삭제 전용입니다.
2. MySQL에서 `rally`에 접근할 수 있는 개발 계정을 준비합니다. 앱의 조회·등록·수정·삭제에는 `SELECT`, `INSERT`, `UPDATE`, `DELETE` 권한이 필요합니다.
3. STS의 Servers 탭에서 Tomcat을 더블클릭하고 Open launch configuration → Environment에서 RALLY_DB_USER와 RALLY_DB_PASSWORD를 설정합니다. 기본 주소는 jdbc:mysql://127.0.0.1:3306/rally 입니다. 서버 주소가 다르면 RALLY_DB_URL도 설정합니다.
4. Tomcat을 재시작하고 `http://localhost:8080/rally-mvc/api/groups`에서 목록을 확인합니다. 비밀번호는 Git에 커밋하지 않습니다.

모임 탭 전용 스키마 설치, 데이터 초기화 및 로컬 테스트는 [모임 탭 데이터베이스 준비](src/main/resources/group-setup.md)를 참고합니다.

## 분담 예시
|담당|패키지|GET 경로|
|---|---|---|
|1|match|/api/matches|
|2|group|/api/groups|
|3|warmup, mypage|/api/warmups, /api/profiles, /api/personal-records|
|4|analysis|/api/analyses|

## 첫 통합 확인
Postman에서 POST http://localhost:8080/rally-mvc/api/groups 로 Content-Type application/json 및 아래 본문을 보냅니다.

~~~json
{"title":"토요일 복식 파트너 모집"}
~~~

201 응답 후 같은 주소를 GET하면 등록한 글이 보입니다. 초기 목록은 비어 있으며 등록한 글은 MySQL에 저장됩니다. 인증·개인 데이터 분리·영상 분석기 연동은 각 담당자가 추가합니다. 현재 DTO와 테이블은 연결 확인용 최소 필드입니다.

## 팀 작업
저장소 루트에 이 폴더의 내용물을 둡니다. 최신 main에서 feature/group-recruitment처럼 기능별 브랜치를 만들고 담당 패키지와 관련 SQL을 수정한 뒤 PR로 합칩니다. API 경로와 DTO 필드 변경은 Flutter 담당자와 먼저 맞춥니다.
