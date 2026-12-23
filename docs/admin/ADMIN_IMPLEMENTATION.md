# Rally 통합 관리자 모듈 — 작업 결과 / 연동 명세

## 1. 실행과 범위
기존 앱(main.dart), 기존 관리자 버튼/admin_member_screen.dart, 로그인, Spring XML, 기존 API, DB, AI api_server.py는 수정하지 않았다.
별도 실행:
```powershell
cd C:\dev\Rally\Rally_2ndproject\mobile
flutter run -d chrome -t lib/admin_preview.dart
# 단말 목록을 확인한 후 -d <device-id>를 사용해도 된다.
dart tool/admin_demo_check.dart
flutter test test/admin_preview_test.dart
```
테스트용 DemoAdminRepository의 데이터는 메모리에서만 바뀌며 다시 시작하면 초기화된다.
모니터링 그래프/상태/오류는 명시된 예시 데이터다. 실제 AI 재시도/알림 전송/회원 삭제는 수행하지 않는다.
새 Java DAO, Service, Monitor는 자동 등록 애노테이션 및 Controller가 없는 독립 코드이며 실제 서버에 노출되지 않는다.
새 Python 수집 모듈도 기존 FastAPI에 등록하지 않았다.

## 2. 최종 메뉴 (13 → 10 → 7)
| 메뉴 | 하위 항목 | 현재 구현 |
|---|---|---|
| 운영 대시보드 | 회원/모임/경기/AI/신고 현황, 분석 성공·실패 통계 | 예시 자료에서 계산, 새로고침, 메뉴 이동 |
| 회원 관리 | 목록/검색/상세/이용 제한/권한/탈퇴 상태 | 예시 자료 상태·권한 변경, 현재 관리자 자체 제한 차단 |
| 모임·경기 관리 | 클럽/모집/경기/대회 | 탭, 검색, 상태 필터, 상세, 상태 변경 |
| 서버 관리 | 성능/상태/AI 작업/오류 로그/활동 로그 | 예시 값, 수동·10초 자동 갱신, 작업 필터, 대기 취소, 실패 재시도, 로그 검색/상세/확인 처리 |
| 게시판·공지 관리 | 게시글/댓글/신고/문의/공지/알림 | 탭, 검색, 숨김/상태 변경, 문의 메모, 공지·알림 초안 등록 및 수정 |
| 체육관 관리 | 시설/후기 | 검색, 상태 필터, 시설 등록 및 수정, 후기 숨김 |
| 전술·훈련 관리 | 전술/훈련 | 검색, 등록/수정, 공개 상태 |
대시보드 통계는 현재 데이터 개수 기반이며 기간별 시계열/이용률은 아직 미구현.
클럽 운영자 변경, 경기 기록/대진표 수정, 미디어 애니메이션 관리, 실제 승인·정지 집행, 발송·분석 실행은 각 도메인 API 연동 시 구현.

## 3. 파일별 메서드
### Flutter
- mobile/lib/admin_preview.dart: main(), AdminPreviewApp — 독립 실행.
- mobile/lib/admin/admin_models.dart: AdminSection, AdminKind.statuses/canCreate, statusLabel(), AdminRecord.copyWith(), Metric, ServiceHealth, AdminLog.resolve(), MonitorSnapshot.
- mobile/lib/admin/admin_repository.dart: AdminRepository 계약 — list(), save(), create(), retryAnalysis(), monitor(), logs(), resolveLog().
- DemoAdminRepository: 위 계약 전부 구현. _record()로 테스트 작업 이력 추가. isDemo=true.
- mobile/lib/admin/admin_page.dart: RallyAdminPage (반응형 메뉴), _Dashboard (현황/통계), _RecordTabs, _RecordList (_reload, _edit; 검색/필터), _EditRecord (_save; 상세/등록/상태 전환), _ServerPage (_refresh, _toggle; 10초 갱신), _LogList (_reload, _detail; 로그 필터/처리), _Failure.
- mobile/test/admin_preview_test.dart: 저장소 단위 및 화면 위젯 테스트.
- mobile/tool/admin_demo_check.dart: Flutter SDK 실행 없이 순수 Dart 저장소 점검.
### Spring Java (src/main/java/com/rally/admin)
- AdminDao: addMetric, addHealth, listMetrics, latestHealth, addError, listErrors, resolveError, addAudit, listAudit, setModeration, listModeration, listContent, createContent, updateContent, listTickets, createTicket, handleTicket, listMembers, listAnalysis, listActivities, pingDatabase.
- AdminService: recordError, recordException, errors, audit, resolveError, setModeration, moderation, content, saveContent, tickets, createTicket, handleTicket, members, analysis, activities, metrics, health. JDBC 파라미터 바인딩, 타입/상태 검증, 트랜잭션 및 이력. recordException은 SQL 코드 1054(컬럼), 1146(테이블), 1048/1062/1451/1452(제약), 연결/시간초과 등을 분류한다. 원본 예외에 담긴 비밀번호·토큰 등은 기록하지 않는다.
- AdminMonitor: collectJvmAndHost, persistJvmAndHost, probeMysql, probePythonHealth. JVM/호스트 CPU, RAM, 디스크 수집 및 명시 호출 시 DB 저장. Python 기존 /health 엔드포인트를 운영 설정의 고정 URI로 조회 가능. DB 연결 자체가 장애이면 별도 파일 로그 등에 실패를 기록해야 한다.
- verifiedActor는 미래의 인증된 서버 세션에서 가져온 값을 전달해야 한다. 서비스 메서드 자체가 관리자 인증을 수행하는 것은 아니다.
### Python
- ai-server/admin_monitor.py: collect_ai_metrics(storage_path=None). psutil 기반 호스트 CPU/RAM, 프로세스 CPU 누적 시간/RAM, 디스크와 이미 초기화된 CUDA 메모리 조회. GPU 사용률, Intel GPU 등 미지원 지표는 None. API 등록/수집 스케줄 미연동.

## 4. DB 구성
실행 파일: src/main/resources/admin-module.sql
기존 rally 데이터베이스를 전제로 하며 기존 테이블 삭제/변경/초기화 없이 CREATE TABLE IF NOT EXISTS 7개만 실행한다. 기존 rally.sql에는 DROP DATABASE가 있으므로 실행하지 않는다.
| 테이블 | 용도 |
|---|---|
| admin_metric_sample | 성능 시계열 |
| admin_health_sample | 서버 및 구성 요소 상태 |
| admin_error_log | 분류 오류와 처리 여부 |
| admin_audit_log | 관리자 작업 이력 |
| admin_moderation | 원본 데이터에 대한 관리자 상태 관리용 별도 기록 |
| admin_content | 공지·알림 초안·시설·전술·훈련 콘텐츠 |
| admin_ticket | 신고 및 문의/처리 메모 |
기존 member, group_club, group_recruitment, match_entry, group_competition, analysis_job 등은 중복 생성하지 않는다.
기존 DB 스키마에 admin_module SQL을 실행한 후 SHOW TABLES LIKE 'admin_%'; 로 확인한다.
SQL 파일은 실제 실행하지 않았다. MySQL 8.x용이며 실 DB schema 및 SELECT 컬럼 호환 여부는 연동 시 검증.

## 5. 추후 연동 계획 (아직 구현되지 않은 HTTP API 계약)
- 인증된 관리자 권한을 서버에서 검사하는 AdminController 및 Bean 등록을 추가한다.
- GET /api/admin/records?kind=MEMBER → AdminRecord 목록 형식으로 변환, 기존 Java DAO/Service 호출.
- PUT /api/admin/records/{kind}/{id} → 도메인 서비스에서 상태/권한/콘텐츠 변경, 감사 기록.
- POST /api/admin/content → 신규 관리자 콘텐츠 저장.
- POST /api/admin/analysis/{id}/retry → 실제 분석 서비스의 재시도 기능 및 중복 실행 방지 확인 후 연결.
- GET /api/admin/monitor → Metric, ServiceHealth, checkedAt.
- GET /api/admin/logs?audit=false → AdminLog 목록.
- PATCH /api/admin/logs/{id}/resolve → 오류 확인 처리.
- 위 API는 설계용이며 현재 열려 있지 않다. 실제 연결 시 AdminRepository의 HTTP 구현체를 만들어 주입하고 main.dart의 기존 관리자 버튼을 교체한다. 서버 권한 검증 및 기존 DB 상태 반영을 먼저 완료한다.
- 관리자 역할 변경/이용 정지는 기존 회원/로그인 서비스에 검증 정책을 추가한 뒤 활성화하고 마지막 관리자 및 본인 계정 보호 정책을 적용한다.
- DB 로그 자동 수집 주기, 보존기간, 오류 발생 시 외부 로그/파일 백업, Python/GPU 수집 및 실제 API 요청 시간 통계는 별도 운영 설정으로 연동한다.
- 비밀번호, API Key, 토큰, 전체 영상 경로/원본 민감정보는 로그에 저장하지 않는다.

## 6. 검증
Dart analyze: 관리자 신규 화면, 저장소 및 테스트 소스에서 No issues found.
Flutter 위젯 테스트/실제 화면 실행: D:\flutter\bin\cache\lockfile 접근 권한 문제로 실행하지 못함.
순수 Dart 저장소 실행 체크 성공: 회원 상태, 본인 관리자 보호, 공지, AI 재시도, 오류 확인 및 활동 이력, 격리 확인.
Java 11 + 현재 Spring 5.3.39 클래스패스에서 소스 컴파일 성공.
Python 수집기 문법 검사 및 독립 수집 호출 성공 (현재 환경에서 6개 필드 수집, GPU 등 미수집 항목은 None).
DB 연결/SQL 실행, 실제 AI 분석 및 실제 사용자 앱 연동은 요청 범위대로 수행하지 않음.