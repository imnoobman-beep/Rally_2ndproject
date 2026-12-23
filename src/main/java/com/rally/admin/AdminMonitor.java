package com.rally.admin;

import java.lang.management.ManagementFactory;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.LinkedHashMap;
import java.util.Map;
import com.sun.management.OperatingSystemMXBean;

// 명시적으로 호출할 때만 수집한다. 스케줄러/서버 연결은 아직 설치하지 않는다.
public final class AdminMonitor {
    private final AdminDao dao;
    public AdminMonitor(AdminDao dao){this.dao=dao;}

    public Map<String,Double> collectJvmAndHost(Path monitoredStorage) {
        Map<String,Double> values=new LinkedHashMap<>();
        Runtime jvm=Runtime.getRuntime();
        values.put("JVM_HEAP_USED_MB",(jvm.totalMemory()-jvm.freeMemory())/1048576.0);
        values.put("JVM_HEAP_MAX_MB",jvm.maxMemory()/1048576.0);
        java.lang.management.OperatingSystemMXBean bean=ManagementFactory.getOperatingSystemMXBean();
        if(bean instanceof OperatingSystemMXBean) {
            OperatingSystemMXBean os=(OperatingSystemMXBean)bean;
            double cpu=os.getSystemCpuLoad(),process=os.getProcessCpuLoad();
            if(cpu>=0)values.put("HOST_CPU_PERCENT",cpu*100);
            if(process>=0)values.put("JVM_CPU_PERCENT",process*100);
            long total=os.getTotalPhysicalMemorySize();
            if(total>0)values.put("HOST_RAM_PERCENT",100.0*(total-os.getFreePhysicalMemorySize())/total);
        }
        if(monitoredStorage!=null) {
            try {
                java.nio.file.FileStore store=Files.getFileStore(monitoredStorage);
                long total=store.getTotalSpace();
                if(total>0)values.put("DISK_USED_PERCENT",100.0*(total-store.getUnallocatedSpace())/total);
            } catch(java.io.IOException ignored) { /* 미수집 상태: 임의의 수치를 넣지 않는다. */ }
        }
        return values;
    }
    public void persistJvmAndHost(Path storage) {
        collectJvmAndHost(storage).forEach((key,value)->dao.addMetric("SPRING_HOST",key,value,key.endsWith("_MB")?"MB":"%"));
    }
    // 운영 설정에서 받은 고정 Python 주소만 주입한다. 사용자 입력 URL을 전달하지 않는다.
    public String probePythonHealth(java.net.URI configuredHealthUri) { return probe(configuredHealthUri,true); }
    public String checkPythonHealth(java.net.URI uri) { return probe(uri,false); }
    private String probe(java.net.URI configuredHealthUri,boolean persist) {
        java.net.http.HttpClient client=java.net.http.HttpClient.newBuilder()
            .connectTimeout(java.time.Duration.ofSeconds(3)).build();
        long start=System.nanoTime();
        String status="DOWN";
        try {
            java.net.http.HttpRequest request=java.net.http.HttpRequest.newBuilder(configuredHealthUri)
                .timeout(java.time.Duration.ofSeconds(5)).GET().build();
            int code=client.send(request,java.net.http.HttpResponse.BodyHandlers.discarding()).statusCode();
            status=code>=200&&code<300?"UP":"DOWN";
        } catch(InterruptedException e) { Thread.currentThread().interrupt(); status="UNKNOWN"; }
          catch(java.io.IOException e) { status="DOWN"; }
        if(persist)dao.addHealth("PYTHON",status,(int)((System.nanoTime()-start)/1_000_000));
        return status;
    }
    public boolean probeMysql() {
        long start=System.nanoTime();
        boolean up;
        try {up=dao.pingDatabase();}catch(RuntimeException ignored){up=false;}
        // MySQL 자체 연결이 끊긴 경우 DB에 장애 기록을 쓸 수 없음. 호출자가 결과를 별도 기록해야 한다.
        if(up)dao.addHealth("MYSQL","UP",(int)((System.nanoTime()-start)/1_000_000));
        return up;
    }
}