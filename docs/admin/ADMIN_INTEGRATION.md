# Rally 관리자 실제 서버 연동

## 변경 범위
- main.dart, 일반 메인/메뉴, 기존 DB 테이블 구조, AI 분석 코드는 수정하지 않음.
- 기존 관리자 아이콘은 AdminMemberScreen을 계속 호출.
- 로그인 성공 후 ADMIN일 때만 기존 메인 위에 관리 페이지를 열도록 연결. 닫기/뒤로는 기존 메인으로 복귀.
- 실제 로그인 세션(JSESSIONID) + member.role=ADMIN 서버 검증, 테스트 데이터 미삽입.

## 수정된 파일
| 파일 | 수정 내용 |
|---|---|
| mobile/lib/screens/admin_member_screen.dart | 기존 진입 화면을 RallyAdminPage + LiveAdminRepository 연결로 변경 |
| mobile/lib/screens/login_screen.dart | 관리자 로그인 성공 시 관리 페이지 추가 진입 |
| mobile/lib/services/auth_service.dart | 기존 관리자 회원 API도 공유 세션 클라이언트 사용 |
| mobile/lib/admin/admin_live_repository.dart (신규) | 실제 /api/admin HTTP 통신, JSON 매핑 |
| mobile/lib/admin/admin_models.dart | 실제 상태 미확인, 접수 본문, 로그 ID 필드 |
| mobile/lib/admin/admin_page.dart | 실제 합계, 새로고침, 권한 변경/삭제, 조회 전용 구분, 실제 로그 |
| src/main/java/com/rally/admin/AdminAccess.java (신규) | 세션 및 DB 권한 확인 |
| src/main/java/com/rally/admin/AdminController.java (신규) | 실제 관리자 REST API |
| src/main/java/com/rally/admin/AdminDao.java | DB 조회 SQL, 집계, 회원 수정/삭제, 콘텐츠 ID, 신고·문의 처리 |
| src/main/java/com/rally/admin/AdminService.java | 트랜잭션, 권한 확인, 관리 로그, Python 상태 변경 로그 |
| src/main/java/com/rally/admin/AdminMonitor.java | 실제 Python 상태 확인, 기존 이력 저장 함수 유지 |
| src/main/java/com/rally/member/controller/MemberController.java | 기존 관리자 회원 API도 인증 및 공통 관리자 처리 사용 |

## 기능별 연동
| 메뉴 | 현재 테스트 가능 | 미연동 |
|---|---|---|
| 운영 대시보드 | 전체 회원/클럽/모집, 예정 경기, AI 완료·실패, 미처리 신고 집계 | 기간별 집계 |
| 회원 | 실제 회원 조회/검색, 권한 변경, 일반 회원 삭제 | 회원 정지·탈퇴 상태 제어 |
| 모임·경기 | 클럽/모집/경기/대회 기존 데이터 조회 | 제한·삭제·상태 변경 |
| 서버 | JVM/호스트 CPU, RAM, 디스크, Spring/MySQL/Python 상태, AI 분석 작업 조회, 관리자 오류 및 활동 로그 조회/오류 확인 처리 | GPU, 모델 준비 여부, 외부 API, AI 작업 재시도/취소, 전체 애플리케이션 오류 자동 수집, 시간별 성능 이력 |
| 게시판·공지 | 클럽 게시물/댓글 조회, 접수된 신고·문의 처리, 공지/알림 관리용 레코드 등록/수정 | 실제 게시물 숨김·삭제, 사용자 신고 접수/응답 전달, 알림 발송 |
| 체육관 | 기존 후기 조회, 시설 관리용 기록 등록/수정 | 기존 시설 화면 적용 |
| 전술·훈련 | 관리용 전술/훈련 기록 등록/수정 | 기존 사용자 전술/훈련 기능으로 공개 |

- 목록은 최근 최대 200건. 대시보드 합계는 DB COUNT, 실패한 항목은 —.
- 상태 컬럼 없는 기존 테이블은 미확인. 관리 레코드의 상태는 실제 앱 공개 의미가 아님.
- 현재 관리자 자신의 권한 변경/삭제는 불가, ADMIN 계정 직접 삭제도 불가.
- 오류 로그는 실제 관리자 DB 요청 오류 및 Python 상태가 DOWN으로 바뀌는 경우 기록. 전체 서버 로그 수집은 별도 연동 필요.
- 기존 독립 관리자 미리보기 DemoAdminRepository는 그대로 남아 있지만 실제 로그인 경로에서는 사용하지 않음.

## 실제 API
| 메서드 | 경로 |
|---|---|
| GET | /api/admin/summary |
| GET | /api/admin/records?kind=MEMBER (또는 각 AdminKind 영문 대문자) |
| POST | /api/admin/records/{kind} |
| PUT | /api/admin/records/{kind}/{id} |
| DELETE | /api/admin/members/{id} |
| GET | /api/admin/monitor |
| GET | /api/admin/logs?audit=false (활동 로그 true) |
| POST | /api/admin/logs/{id}/resolve |

## DB 준비
기존 src/main/resources/admin-module.sql에 정의된 7개 관리자 테이블만 필요. 해당 SQL은 CREATE TABLE IF NOT EXISTS만 사용하며 테스트 레코드를 넣지 않음. 필요한 경우 MySQL Workbench에서 기존 rally DB에 해당 파일을 실행. 이미 적용되어 있으면 재실행 불필요. 기존 rally.sql에는 DROP DATABASE가 포함되므로 이 작업에서 실행하지 말 것.
DB 실제 접속 및 데이터 변경, Tomcat 배포는 이 작업에서 자동 실행하지 않음.

## 테스트 방법
1. Eclipse에서 프로젝트 Refresh / Maven Update 필요 시 수행, Tomcat Clean/Publish 및 재시작.
2. PowerShell: cd C:\dev\Rally\Rally_2ndproject\mobile
3. flutter run (원하는 장치 선택), APK는 기존 서버 주소 설정으로 재빌드.
4. DB에 ADMIN 권한이 있는 기존 계정으로 로그인. 관리 페이지 자동 표시 확인.
5. 대시보드 합계와 기존 회원/경기 등을 확인. 신규 권한 변경/삭제는 실제 DB에 반영되므로 주의.
6. AI 상태 확인 시 ai-server 실행 여부에 따라 UP/DOWN 표시.
7. 일반 회원 로그인 시 기존 메인 및 관리자 아이콘 미표시 확인.
8. 서버가 최신 배포 상태인지 확인. /rally-mvc/api/admin/summary 비로그인 요청은 401이 정상. 404는 배포 확인 필요.

## 검증
- Java 변경 파일 javac (JDK 11, 기존 프로젝트 의존성) 컴파일 통과.
- Dart 관리자 관련 파일 및 로그인/인증 변경 파일 정적 분석 통과.
- 실제 MySQL/Tomcat 로그인 통합 테스트는 재배포 이후 필요.

- 기존 Flutter 위젯 테스트 명령은 출력 없이 대기해 중단. 통과로 판단하지 않음.
