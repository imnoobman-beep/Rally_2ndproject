package com.rally.admin;

import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.transaction.support.TransactionTemplate;

// 자동 등록/HTTP 연결하지 않는 서비스. 실제 연동 시 인증된 관리자만 호출 가능하도록 구성한다.
public final class AdminService {
    private final AdminDao dao;
    private final TransactionTemplate transaction;
    public AdminService(AdminDao dao, TransactionTemplate transaction) {
        this.dao=dao; this.transaction=transaction;
    }
    private static final Map<String,String> SAFE_ERRORS=Map.ofEntries(
        Map.entry("SERVER_ERROR","서버 내부 오류"),
        Map.entry("DB_CONNECTION_ERROR","DB 연결 실패"),
        Map.entry("SQL_ERROR","SQL 처리 오류"),
        Map.entry("SQL_UNKNOWN_COLUMN","SQL에 존재하지 않는 컬럼 사용"),
        Map.entry("SQL_MISSING_TABLE","SQL에 존재하지 않는 테이블 사용"),
        Map.entry("SQL_CONSTRAINT_ERROR","DB 제약 조건 위반"),
        Map.entry("AI_CONNECTION_ERROR","AI 서버 연결 실패"),
        Map.entry("AI_MODEL_ERROR","AI 모델 처리 오류"),
        Map.entry("ANALYSIS_ERROR","영상 분석 실패"),
        Map.entry("FILE_UPLOAD_ERROR","파일 업로드 실패"),
        Map.entry("STORAGE_ERROR","저장소 오류"),
        Map.entry("API_TIMEOUT","API 응답 시간 초과"),
        Map.entry("AUTH_ERROR","인증 또는 권한 검증 실패")
    );
    private static final Set<String> SOURCES=Set.of("SPRING","MYSQL","PYTHON","STORAGE","EXTERNAL_API");
    private static final Set<String> LEVELS=Set.of("INFO","WARN","ERROR","CRITICAL");
    private static int limit(int n) { return Math.max(1,Math.min(n,200)); }
    private static String required(String s,int max) {
        if(s==null||s.trim().isEmpty()||s.length()>max) throw new IllegalArgumentException("Invalid field");
        return s.trim();
    }
    private static String safeIdentifier(String input,int max) {
        return input!=null&&input.length()<=max&&input.matches("[A-Za-z0-9._:-]+")?input:null;
    }
    // 원본 예외 메시지는 무조건 버리고 미리 정의한 메시지/안전한 위치만 저장한다.
    public int recordError(String source,String level,String type,String method,String requestId,Long jobId) {
        if(!SOURCES.contains(source)||!LEVELS.contains(level)||!SAFE_ERRORS.containsKey(type))
            throw new IllegalArgumentException("Unsupported error category");
        return dao.addError(source,level,type,SAFE_ERRORS.get(type),safeIdentifier(method,200),safeIdentifier(requestId,100),jobId);
    }
    // SQLException의 코드만 분류한다. 실제 오류 문자열이나 사용자 값을 저장하지 않는다.
    public int recordException(String source, Throwable failure, String method, String requestId, Long jobId) {
        String type="SERVER_ERROR";
        Throwable current=failure;
        for(int depth=0;current!=null&&depth<12;depth++,current=current.getCause()) {
            if(current instanceof java.sql.SQLException) {
                java.sql.SQLException sql=(java.sql.SQLException)current;
                switch(sql.getErrorCode()) {
                    case 1054: type="SQL_UNKNOWN_COLUMN"; break;
                    case 1146: type="SQL_MISSING_TABLE"; break;
                    case 1048: case 1062: case 1451: case 1452: type="SQL_CONSTRAINT_ERROR"; break;
                    default: type=sql.getSQLState()!=null&&sql.getSQLState().startsWith("08")?"DB_CONNECTION_ERROR":"SQL_ERROR";
                }
                break;
            }
            if(current instanceof java.net.ConnectException)type="AI_CONNECTION_ERROR";
            if(current instanceof java.net.http.HttpTimeoutException||current instanceof java.net.SocketTimeoutException)type="API_TIMEOUT";
        }
        return recordError(source,"ERROR",type,method,requestId,jobId);
    }
    // 향후 기존 도메인 서비스에서 상태를 적용할 수 있도록 별도 상태 테이블에 기록한다.
    // 이 메서드는 기존 회원/게시글을 직접 수정하거나 삭제하지 않는다.
    private static final Map<String,Set<String>> MODERATION_STATES=Map.of(
        "MEMBER",Set.of("ACTIVE","SUSPENDED","WITHDRAWN"),
        "CLUB",Set.of("ACTIVE","SUSPENDED","CLOSED"),
        "RECRUITMENT",Set.of("OPEN","CLOSED","CANCELLED"),
        "MATCH",Set.of("OPEN","CLOSED","CANCELLED"),
        "COMPETITION",Set.of("OPEN","CLOSED","CANCELLED"),
        "POST",Set.of("VISIBLE","HIDDEN","REMOVED"),
        "COMMENT",Set.of("VISIBLE","HIDDEN","REMOVED"),
        "REVIEW",Set.of("VISIBLE","HIDDEN","REMOVED"));
    public int setModeration(String type,String target,String status,String verifiedActor) {
        if(!MODERATION_STATES.containsKey(type)||!MODERATION_STATES.get(type).contains(status))
            throw new IllegalArgumentException("Invalid moderation state");
        String actor=required(verifiedActor,50),id=required(target,100);
        if("MEMBER".equals(type)&&id.equals(actor)&&!"ACTIVE".equals(status))
            throw new IllegalArgumentException("Cannot restrict own account");
        return transaction.execute(s->{
            int count=dao.setModeration(type,id,status,actor);
            if(count>0)dao.addAudit(actor,"MODERATION",type,id,null,status);
            return count;
        });
    }
    public List<Map<String,Object>> moderation(String type){
        if(!MODERATION_STATES.containsKey(type))throw new IllegalArgumentException("Invalid type");
        return dao.listModeration(type);
    }
    public List<Map<String,Object>> errors(String level,boolean unresolved,int max) {
        if(level!=null&&!LEVELS.contains(level)) throw new IllegalArgumentException("Invalid level");
        return dao.listErrors(level,unresolved,limit(max));
    }
    public List<Map<String,Object>> audit(int max) { return dao.listAudit(limit(max)); }
    public boolean resolveError(long id,String verifiedActor) {
        return Boolean.TRUE.equals(transaction.execute(s->{
            String actor=required(verifiedActor,50);
            verifyActor(actor);
            if(dao.resolveError(id,actor)!=1) return false;
            dao.addAudit(actor,"RESOLVE_ERROR","ERROR_LOG",Long.toString(id),"OPEN","RESOLVED");
            return true;
        }));
    }
    private static final Map<String,Set<String>> CONTENT_STATES=Map.of(
        "NOTICE",Set.of("DRAFT","PUBLISHED","ARCHIVED"),
        "NOTIFICATION",Set.of("DRAFT","SCHEDULED","CANCELLED"),
        "VENUE",Set.of("ACTIVE","SUSPENDED","CLOSED"),
        "TACTIC",Set.of("DRAFT","PUBLISHED","ARCHIVED"),
        "DRILL",Set.of("DRAFT","PUBLISHED","ARCHIVED"));
    public List<Map<String,Object>> content(String kind,int max) {
        if(!CONTENT_STATES.containsKey(kind))throw new IllegalArgumentException("Invalid kind");
        return dao.listContent(kind,limit(max));
    }
    public int saveContent(Long id,String kind,String title,String body,String status,String verifiedActor) {
        if(!CONTENT_STATES.containsKey(kind)||!CONTENT_STATES.get(kind).contains(status))
            throw new IllegalArgumentException("Invalid kind/status");
        String actor=required(verifiedActor,50),name=required(title,200);
        if(body==null||body.length()>10000)throw new IllegalArgumentException("Invalid body");
        return transaction.execute(s->{
            verifyActor(actor);
            int count=id==null?dao.createContent(kind,name,body,status,actor):dao.updateContent(id,kind,name,body,status,actor);
            if(count>0)dao.addAudit(actor,id==null?"CREATE_CONTENT":"UPDATE_CONTENT",kind,id==null?"NEW":id.toString(),null,status);
            return count;
        });
    }
    public List<Map<String,Object>> tickets(String kind,int max) {
        if(!Set.of("REPORT","INQUIRY").contains(kind))throw new IllegalArgumentException("Invalid kind");
        return dao.listTickets(kind,limit(max));
    }
    public int createTicket(String kind,String verifiedReporter,String targetType,String targetId,String title,String body) {
        if(!Set.of("REPORT","INQUIRY").contains(kind)||body==null||body.length()>10000)throw new IllegalArgumentException("Invalid ticket");
        return dao.createTicket(kind,required(verifiedReporter,50),safeIdentifier(targetType,40),safeIdentifier(targetId,100),required(title,200),body);
    }
    public boolean handleTicket(long id,String status,String response,String verifiedActor) {
        if(!Set.of("PENDING","PROCESSING","RESOLVED").contains(status)||response==null||response.length()>10000)
            throw new IllegalArgumentException("Invalid ticket status/response");
        String actor=required(verifiedActor,50);
        return Boolean.TRUE.equals(transaction.execute(s->{
            if(dao.handleTicket(id,status,response,actor)!=1)return false;
            dao.addAudit(actor,"HANDLE_TICKET","TICKET",Long.toString(id),null,status);return true;
        }));
    }
    public List<Map<String,Object>> members(int max){return dao.listMembers(limit(max));}
    public List<Map<String,Object>> analysis(int max){return dao.listAnalysis(limit(max));}
    public List<Map<String,Object>> activities(String kind,int max){return dao.listActivities(kind,limit(max));}
    public List<Map<String,Object>> metrics(String source,int max){return dao.listMetrics(required(source,40),limit(max));}
    public List<Map<String,Object>> health(){return dao.latestHealth();}
    public synchronized void observePythonHealth(String status) {
        transaction.execute(s->{
            if(java.util.Objects.equals(dao.lastPythonStatus(),status))return null;
            dao.addHealth("PYTHON",status,null);
            if("DOWN".equals(status))recordError("PYTHON","ERROR","AI_CONNECTION_ERROR","AdminMonitor.checkPythonHealth",null,null);
            return null;
        });
    }
    private void verifyActor(String actor) {
        if(!"ADMIN".equals(dao.roleForUpdate(actor)))throw new IllegalArgumentException("Admin required");
    }
    public boolean changeMemberRole(String actor,String id,String role) {
        if(!Set.of("USER","ADMIN").contains(role)||actor.equals(id))throw new IllegalArgumentException("Invalid role change");
        return Boolean.TRUE.equals(transaction.execute(s->{
            verifyActor(actor);
            String before=dao.roleForUpdate(id);
            if(before==null)return false;
            if(before.equals(role))return true;
            if(dao.updateMemberRole(id,role)!=1)return false;
            dao.addAudit(actor,"MEMBER_ROLE","MEMBER",id,before,role);return true;
        }));
    }
    public boolean deleteMember(String actor,String id) {
        if(actor.equals(id))throw new IllegalArgumentException("Cannot delete own account");
        return Boolean.TRUE.equals(transaction.execute(s->{
            verifyActor(actor);
            String role=dao.roleForUpdate(id);
            if(role==null||"ADMIN".equals(role))return false;
            if(dao.deleteMember(id)!=1)return false;
            dao.addAudit(actor,"DELETE_MEMBER","MEMBER",id,role,"DELETED");return true;
        }));
    }
    public long createContentRecord(String kind,String title,String body,String status,String actor) {
        if(!CONTENT_STATES.containsKey(kind)||!CONTENT_STATES.get(kind).contains(status)||body==null||body.length()>10000)
            throw new IllegalArgumentException("Invalid content");
        String name=required(title,200);
        return transaction.execute(s->{
            verifyActor(actor);
            long id=dao.createContentId(kind,name,body,status,actor);
            dao.addAudit(actor,"CREATE_CONTENT",kind,Long.toString(id),null,status);
            return id;
        });
    }
    public boolean handleTicket(long id,String kind,String status,String response,String actor) {
        if(!Set.of("REPORT","INQUIRY").contains(kind)||!Set.of("PENDING","PROCESSING","RESOLVED").contains(status)||response==null||response.length()>10000)
            throw new IllegalArgumentException("Invalid ticket");
        return Boolean.TRUE.equals(transaction.execute(s->{
            verifyActor(actor);
            if(dao.handleTicket(id,kind,status,response,actor)!=1)return false;
            dao.addAudit(actor,"HANDLE_TICKET",kind,Long.toString(id),null,status);return true;
        }));
    }

}