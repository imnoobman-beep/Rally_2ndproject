FROM maven:3.9-eclipse-temurin-11 AS build
WORKDIR /build
COPY pom.xml .
COPY src/main ./src/main
RUN mvn --batch-mode --no-transfer-progress package

FROM tomcat:9.0-jre11-temurin
COPY --from=build /build/target/rally-mvc.war /usr/local/tomcat/webapps/rally-mvc.war
