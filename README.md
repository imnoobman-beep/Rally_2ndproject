# RALLY MVC API
JDK 11, Spring MVC 5.3, Maven WAR, Tomcat 9. Flutter 팀은 JSON API를 호출합니다. 각 기능 폴더 안의 controller → command → dao 순서로 요청을 처리하고 dto로 응답합니다.

## STS 실행
File → Import → Maven → Existing Maven Projects에서 pom.xml이 있는 폴더를 선택합니다. Maven 웹 프로젝트 지원(m2e-wtp)이 설치된 STS에서 프로젝트를 우클릭해 Run As → Run on Server → Tomcat 9를 선택합니다.
기본 컨텍스트 경로는 /rally-mvc 입니다. 루트 주소에 접속하면 API 목록이 표시됩니다.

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

201 응답 후 같은 주소를 GET하면 등록한 글이 보입니다. 초기 목록은 비어 있고 개발용 H2 메모리 DB는 앱을 재시작하면 초기화됩니다. 인증·개인 데이터 분리·영구 DB·영상 분석기 연동은 각 담당자가 추가합니다. 현재 DTO와 테이블은 연결 확인용 최소 필드입니다.

## 팀 작업
저장소 루트에 이 폴더의 내용물을 둡니다. 최신 main에서 feature/group-recruitment처럼 기능별 브랜치를 만들고 담당 패키지와 관련 SQL을 수정한 뒤 PR로 합칩니다. API 경로와 DTO 필드 변경은 Flutter 담당자와 먼저 맞춥니다.
