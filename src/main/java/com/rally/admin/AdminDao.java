package com.rally.admin;

import java.util.List;
import java.util.Map;
import org.springframework.jdbc.core.JdbcTemplate;

// 독립 관리자 저장소. @Repository를 붙이지 않아 기존 Spring 앱에 자동 등록되지 않는다.
public final class AdminDao {
    private final JdbcTemplate jdbc;
    public AdminDao(JdbcTemplate jdbc) { this.jdbc = jdbc; }

    public int addMetric(String source, String key, double value, String unit) {
        return jdbc.update("INSERT INTO admin_metric_sample(source,metric_key,metric_value,unit) VALUES(?,?,?,?)", source,key,value,unit);
    }
    public int addHealth(String key, String status, Integer latencyMs) {
        return jdbc.update("INSERT INTO admin_health_sample(service_key,status,latency_ms) VALUES(?,?,?)",key,status,latencyMs);
    }
    public List<Map<String,Object>> listMetrics(String source, int limit) {
        return jdbc.queryForList("SELECT * FROM admin_metric_sample WHERE source=? ORDER BY sampled_at DESC,id DESC LIMIT ?",source,limit);
    }
    public List<Map<String,Object>> latestHealth() {
        return jdbc.queryForList("SELECT h.* FROM admin_health_sample h JOIN (SELECT service_key,MAX(id) id FROM admin_health_sample GROUP BY service_key) x ON h.id=x.id");
    }
    public int addError(String source,String level,String type,String safeMessage,String method,String requestId,Long jobId) {
        return jdbc.update("INSERT INTO admin_error_log(source,log_level,error_type,error_message,source_method,request_id,analysis_job_id) VALUES(?,?,?,?,?,?,?)",
            source,level,type,safeMessage,method,requestId,jobId);
    }
    public List<Map<String,Object>> listErrors(String level,boolean unresolved,int limit) {
        return jdbc.queryForList("SELECT * FROM admin_error_log WHERE (? IS NULL OR log_level=?) AND (?=FALSE OR resolved=FALSE) ORDER BY created_at DESC,id DESC LIMIT ?",level,level,unresolved,limit);
    }
    public int resolveError(long id,String actor) {
        return jdbc.update("UPDATE admin_error_log SET resolved=TRUE,resolved_by=?,resolved_at=CURRENT_TIMESTAMP(3) WHERE id=? AND resolved=FALSE",actor,id);
    }
    public int addAudit(String actor,String action,String type,String target,String before,String after) {
        return jdbc.update("INSERT INTO admin_audit_log(actor_id,action_type,target_type,target_id,before_status,after_status) VALUES(?,?,?,?,?,?)",
            actor,action,type,target,before,after);
    }
    public List<Map<String,Object>> listAudit(int limit) {
        return jdbc.queryForList("SELECT * FROM admin_audit_log ORDER BY created_at DESC,id DESC LIMIT ?",limit);
    }
    public int setModeration(String type,String id,String status,String actor) {
        return jdbc.update("INSERT INTO admin_moderation(target_type,target_id,status,updated_by) VALUES(?,?,?,?) ON DUPLICATE KEY UPDATE status=?,updated_by=?",
            type,id,status,actor,status,actor);
    }
    public List<Map<String,Object>> listModeration(String type) {
        return jdbc.queryForList("SELECT * FROM admin_moderation WHERE target_type=? ORDER BY updated_at DESC",type);
    }
    public List<Map<String,Object>> listContent(String kind,int limit) {
        return jdbc.queryForList("SELECT * FROM admin_content WHERE kind=? ORDER BY updated_at DESC,id DESC LIMIT ?",kind,limit);
    }
    public List<Map<String,Object>> publishedPracticeTraining() {
        return jdbc.queryForList(
            "SELECT id, kind, title, body AS detail FROM admin_content "
            + "WHERE kind IN ('TACTIC','DRILL') AND status = 'PUBLISHED' "
            + "AND JSON_UNQUOTE(JSON_EXTRACT(IF(JSON_VALID(body), body, '{}'), '$.format')) = ? "
            + "ORDER BY id LIMIT 200",
            "rally-practice-v1");
    }
    public int createContent(String kind,String title,String body,String status,String actor) {
        return jdbc.update("INSERT INTO admin_content(kind,title,body,status,created_by,updated_by) VALUES(?,?,?,?,?,?)",kind,title,body,status,actor,actor);
    }
    public int updateContent(long id,String kind,String title,String body,String status,String actor) {
        return jdbc.update("UPDATE admin_content SET title=?,body=?,status=?,updated_by=? WHERE id=? AND kind=?",title,body,status,actor,id,kind);
    }
    public List<Map<String,Object>> listTickets(String kind,int limit) {
        return jdbc.queryForList("SELECT * FROM admin_ticket WHERE kind=? ORDER BY updated_at DESC,id DESC LIMIT ?",kind,limit);
    }
    public int createTicket(String kind,String reporter,String targetType,String targetId,String title,String body) {
        return jdbc.update("INSERT INTO admin_ticket(kind,reporter_id,target_type,target_id,title,body) VALUES(?,?,?,?,?,?)",kind,reporter,targetType,targetId,title,body);
    }
    public int handleTicket(long id,String status,String response,String actor) {
        return jdbc.update("UPDATE admin_ticket SET status=?,response=?,handled_by=? WHERE id=?",status,response,actor,id);
    }
    // 기존 데이터는 조회만. 비밀번호, 이메일, 영상 원본 경로 등의 민감 정보 제외.
    public List<Map<String,Object>> listMembers(int limit) {
        return jdbc.queryForList("SELECT id,name,role,provider,join_date FROM member ORDER BY join_date DESC LIMIT ?",limit);
    }
    public List<Map<String,Object>> listAnalysis(int limit) {
        return jdbc.queryForList("SELECT id,title,status,created_at,completed_at FROM analysis_job ORDER BY id DESC LIMIT ?",limit);
    }
    public List<Map<String,Object>> listActivities(String kind,int limit) {
        String sql;
        switch(kind) {
            case "CLUB": sql="SELECT id,name AS title,owner,region FROM group_club ORDER BY id DESC LIMIT ?"; break;
            case "RECRUITMENT": sql="SELECT id,title,recruitment_type,starts_at_utc,capacity FROM group_recruitment ORDER BY id DESC LIMIT ?"; break;
            case "MATCH": sql="SELECT id,title,match_date,status FROM match_entry ORDER BY id DESC LIMIT ?"; break;
            case "COMPETITION": sql="SELECT id,title FROM group_competition ORDER BY id DESC LIMIT ?"; break;
            default: throw new IllegalArgumentException("Unsupported activity kind");
        }
        return jdbc.queryForList(sql,limit);
    }
    public String lastPythonStatus() {
        List<String> values=jdbc.queryForList("SELECT status FROM admin_health_sample WHERE service_key='PYTHON' ORDER BY id DESC LIMIT 1",String.class);
        return values.isEmpty()?null:values.get(0);
    }
    public boolean pingDatabase() { return Integer.valueOf(1).equals(jdbc.queryForObject("SELECT 1",Integer.class)); }
    public List<Map<String,Object>> listDomainRecords(String kind,int limit) {
        String sql;
        switch(kind) {
            case "MEMBER": sql="SELECT id,name title,'UNKNOWN' status,id owner,CONCAT_WS(' | ',provider,join_date) detail,role FROM member ORDER BY join_date DESC"; break;
            case "CLUB": sql="SELECT id,name title,'UNKNOWN' status,owner,CONCAT_WS(' | ',region,venue) detail FROM group_club ORDER BY id DESC"; break;
            case "RECRUITMENT": sql="SELECT id,title,'UNKNOWN' status,CONCAT_WS(' | ',recruitment_type,starts_at_utc,capacity) detail FROM group_recruitment ORDER BY id DESC"; break;
            case "MATCH": sql="SELECT id,title,status,CONCAT_WS(' | ',match_date,location_name) detail FROM match_entry ORDER BY id DESC"; break;
            case "COMPETITION": sql="SELECT id,title,state status,venue detail FROM group_competition ORDER BY id DESC"; break;
            case "POST": sql="SELECT id,title,'UNKNOWN' status,actor owner,body detail FROM group_club_post ORDER BY id DESC"; break;
            case "COMMENT": sql="SELECT id,CONCAT('Comment #',id) title,'UNKNOWN' status,actor owner,body detail FROM group_club_comment ORDER BY id DESC"; break;
            case "REVIEW": sql="SELECT id,location_name title,'UNKNOWN' status,member_id owner,CONCAT_WS(' | ',rating,content) detail FROM venue_review ORDER BY id DESC"; break;
            case "ANALYSIS": sql="SELECT id,title,status,CONCAT_WS(' | ',created_at,completed_at) detail FROM analysis_job ORDER BY id DESC"; break;
            default: throw new IllegalArgumentException("Unknown kind");
        }
        return jdbc.queryForList(sql+" LIMIT ?",limit);
    }
    public Map<String,Object> summary() {
        Map<String,Object> result=new java.util.LinkedHashMap<>();
        String[][] queries={{"members","member"},{"clubs","group_club"},{"recruitments","group_recruitment"},{"matches","match_entry WHERE status='SCHEDULED'"},{"failed","analysis_job WHERE status='FAILED'"},{"reports","admin_ticket WHERE kind='REPORT' AND status<>'RESOLVED'"},{"completed","analysis_job WHERE status='COMPLETED'"}};
        for(String[] q:queries) {
            try {result.put(q[0],jdbc.queryForObject("SELECT COUNT(*) FROM "+q[1],Long.class));}
            catch(org.springframework.dao.DataAccessException e){result.put(q[0],null);}
        }
        return result;
    }
    public String roleForUpdate(String id) {
        List<String> rows=jdbc.queryForList("SELECT role FROM member WHERE id=? FOR UPDATE",String.class,id);
        return rows.isEmpty()?null:rows.get(0);
    }
    public int updateMemberRole(String id,String role) { return jdbc.update("UPDATE member SET role=? WHERE id=?",role,id); }
    public int deleteMember(String id) { return jdbc.update("DELETE FROM member WHERE id=?",id); }
    public int handleTicket(long id,String kind,String status,String response,String actor) {
        return jdbc.update("UPDATE admin_ticket SET status=?,response=?,handled_by=? WHERE id=? AND kind=?",status,response,actor,id,kind);
    }
    public long createContentId(String kind,String title,String body,String status,String actor) {
        org.springframework.jdbc.support.KeyHolder key=new org.springframework.jdbc.support.GeneratedKeyHolder();
        jdbc.update(con->{
            java.sql.PreparedStatement ps=con.prepareStatement("INSERT INTO admin_content(kind,title,body,status,created_by,updated_by) VALUES(?,?,?,?,?,?)",java.sql.Statement.RETURN_GENERATED_KEYS);
            String[] fields={kind,title,body,status,actor,actor};
            for(int i=0;i<fields.length;i++)ps.setString(i+1,fields[i]);
            return ps;
        },key);
        return java.util.Objects.requireNonNull(key.getKey()).longValue();
    }

}