<%@ page contentType="text/html; charset=UTF-8" pageEncoding="UTF-8" %>
<%@ taglib prefix="c" uri="http://java.sun.com/jsp/jstl/core" %>
<!doctype html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>RALLY · 홈</title>
<style>body{margin:0;background:#f5f6ef;color:#183e31;font:18px/1.55 system-ui,sans-serif}header{background:#163c30;color:#d5ef77;padding:18px 6%;font-size:30px;font-weight:bold;font-style:italic}main{max-width:640px;margin:42px auto;padding:0 6%}section{background:white;padding:24px;border-radius:16px}h2{margin-top:0}ul{padding-left:24px}</style></head>
<body><header>RALLY</header><main><h1>배드민턴 홈</h1><section><h2>파트너 모집</h2>
<c:choose><c:when test="${empty groups}"><p>아직 등록된 모집 글이 없습니다.</p></c:when>
<c:otherwise><ul><c:forEach var="group" items="${groups}"><li><c:out value="${group.title}"/></li></c:forEach></ul></c:otherwise></c:choose>
</section></main></body></html>
