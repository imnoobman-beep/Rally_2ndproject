package com.rally.admin;

import java.util.*;
import java.nio.file.Paths;
import java.net.URI;
import javax.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.dao.DataAccessException;
import org.springframework.http.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DataSourceTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/admin")
@CrossOrigin(originPatterns={"http://localhost:[*]","http://127.0.0.1:[*]"},allowCredentials="true")
public class AdminController {
    private final AdminAccess access;
    private final AdminDao dao;
    private final AdminService service;
    private final AdminMonitor monitor;
    private final URI pythonHealthUri;
    public AdminController(JdbcTemplate jdbc, AdminAccess access,
            @Value("${RALLY_AI_BASE_URL:http://127.0.0.1:8000}") String aiServerUrl) {
        this.pythonHealthUri = URI.create(aiServerUrl.replaceFirst("/+$", "") + "/health");
        this.access=access; this.dao=new AdminDao(jdbc);
        this.service=new AdminService(dao,new TransactionTemplate(new DataSourceTransactionManager(
            Objects.requireNonNull(jdbc.getDataSource()))));
        this.monitor=new AdminMonitor(dao);
    }
    private static final Set<String> CONTENT=Set.of("NOTICE","NOTIFICATION","VENUE","TACTIC","DRILL");
    private static final Set<String> TICKETS=Set.of("REPORT","INQUIRY");
    private static String str(Map<String,Object> r,String key) {
        Object val=r.get(key);return val==null?"":val.toString();
    }
    private static Map<String,Object> record(Map<String,Object> row,String title,String status,
            String owner,String detail,String role) {
        Map<String,Object> r=new LinkedHashMap<>();
        r.put("id",str(row,"id"));r.put("title",title);r.put("status",status);
        r.put("owner",owner);r.put("detail",detail);r.put("role",role);
        return r;
    }
    private List<Map<String,Object>> records(String kind) {
        List<Map<String,Object>> rows;
        if(CONTENT.contains(kind))rows=service.content(kind,200);
        else if(TICKETS.contains(kind))rows=service.tickets(kind,200);
        else rows=dao.listDomainRecords(kind,200);
        List<Map<String,Object>> result=new ArrayList<>();
        for(Map<String,Object> r:rows) {
            if(CONTENT.contains(kind))result.add(record(r,str(r,"title"),str(r,"status"),str(r,"created_by"),str(r,"body"),"USER"));
            else if(TICKETS.contains(kind)) {
                Map<String,Object> item=record(r,str(r,"title"),str(r,"status"),str(r,"reporter_id"),str(r,"response"),"USER");
                item.put("originalDetail",str(r,"body"));result.add(item);
            } else result.add(record(r,str(r,"title"),str(r,"status"),str(r,"owner"),str(r,"detail"),str(r,"role")));
        }
        return result;
    }
    @GetMapping("/records")
    public List<Map<String,Object>> list(@RequestParam("kind") String kind,HttpServletRequest request) {
        access.requireAdmin(request);return records(kind);
    }
    @GetMapping("/summary")
    public Map<String,Object> summary(HttpServletRequest request) {
        access.requireAdmin(request);
        return dao.summary();
    }
    @PostMapping(value="/records/{kind}",consumes=MediaType.APPLICATION_JSON_VALUE)
    public Map<String,Object> create(@PathVariable("kind") String kind,@RequestBody Map<String,String> body,HttpServletRequest request) {
        String actor=access.requireAdmin(request);
        if(!CONTENT.contains(kind))throw new IllegalArgumentException("등록 미연동");
        String state="VENUE".equals(kind)?"ACTIVE":"DRAFT";
        long id=service.createContentRecord(kind,body.get("title"),body.get("detail"),state,actor); if(id<1)
            throw new ResponseStatusException(HttpStatus.CONFLICT,"Save failed");
        return Map.of("success",true,"id",Long.toString(id),"status",state);
    }
    @PutMapping(value="/records/{kind}/{id}",consumes=MediaType.APPLICATION_JSON_VALUE)
    public Map<String,Object> update(@PathVariable("kind") String kind,@PathVariable("id") String id,
            @RequestBody Map<String,String> body,HttpServletRequest request) {
        String actor=access.requireAdmin(request);boolean ok;
        if(CONTENT.contains(kind)) ok=service.saveContent(Long.valueOf(id),kind,body.get("title"),body.get("detail"),body.get("status"),actor)>0;
        else if(TICKETS.contains(kind)) ok=service.handleTicket(Long.parseLong(id),kind,body.get("status"),body.get("detail"),actor);
        else if("MEMBER".equals(kind)) ok=service.changeMemberRole(actor,id,body.get("role"));
        else throw new IllegalArgumentException("수정 미연동");
        if(!ok)throw new ResponseStatusException(HttpStatus.CONFLICT,"Save failed");
        return Map.of("success",true);
    }
    @DeleteMapping("/members/{id}")
    public Map<String,Object> deleteMember(@PathVariable("id") String id,HttpServletRequest request) {
        String actor=access.requireAdmin(request);
        if(!service.deleteMember(actor,id))throw new ResponseStatusException(HttpStatus.CONFLICT,"Delete failed");
        return Map.of("success",true);
    }
    @GetMapping("/monitor")
    public Map<String,Object> monitor(HttpServletRequest request) {
        access.requireAdmin(request);
        Map<String,Double> values=monitor.collectJvmAndHost(Paths.get("."));
        List<Map<String,Object>> metrics=new ArrayList<>();
        values.forEach((key,value)->metrics.add(Map.of("name",key,"value",value,"unit",key.endsWith("_MB")?"MB":"%")));
        List<Map<String,Object>> health=new ArrayList<>();
        health.add(Map.of("name","Spring / Tomcat","status","UP","message","관리자 API 응답 정상"));
        long start=System.nanoTime();
        boolean db=dao.pingDatabase();
        health.add(Map.of("name","MySQL","status",db?"UP":"DOWN","message",((System.nanoTime()-start)/1000000)+" ms"));
        String python=monitor.checkPythonHealth(pythonHealthUri);
        health.add(Map.of("name","Python AI","status",python,"message","/health HTTP 확인"));
        try {
            // Record real state transitions only; repeated refreshes must not flood the log.
            service.observePythonHealth(python);
        } catch(DataAccessException ignored) { /* admin schema not installed */ }
        health.add(Map.of("name","AI 모델","status","UNKNOWN","message","모델 준비 상태 미연동"));
        return Map.of("metrics",metrics,"health",health,"checkedAt",java.time.Instant.now().toString());
    }
    @GetMapping("/logs")
    public List<Map<String,Object>> logs(@RequestParam(value="audit",defaultValue="false") boolean audit,HttpServletRequest request) {
        access.requireAdmin(request);return audit?service.audit(200):service.errors(null,false,200);
    }
    @PostMapping(value="/logs/{id}/resolve",consumes=MediaType.APPLICATION_JSON_VALUE)
    public Map<String,Object> resolve(@PathVariable("id") long id,HttpServletRequest request) {
        String actor=access.requireAdmin(request);
        if(!service.resolveError(id,actor))throw new ResponseStatusException(HttpStatus.CONFLICT,"Already resolved or missing");
        return Map.of("success",true);
    }
    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<Map<String,String>> invalid(IllegalArgumentException error) {
        return ResponseEntity.badRequest().body(Map.of("message","지원하지 않는 작업 또는 입력값입니다."));
    }
    @ExceptionHandler(DataAccessException.class)
    public ResponseEntity<Map<String,String>> databaseError(DataAccessException error) {
        try {service.recordException("MYSQL",error,"AdminController",null,null);} catch(RuntimeException ignored) {}
        return ResponseEntity.status(503).body(Map.of("message","DB 조회/저장 실패. 관리자 SQL 적용 및 서버 로그를 확인하세요."));
    }
}