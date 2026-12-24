FROM mysql:8.4
COPY src/main/resources/*.sql /tmp/rally-schema/
RUN sed '/^INSERT INTO member (id, pw, nickname, name, email, role, provider)/,/;[[:space:]]*$/d' \
        /tmp/rally-schema/rally.sql > /docker-entrypoint-initdb.d/00-rally.sql \
    && cp /tmp/rally-schema/group-schema.sql /docker-entrypoint-initdb.d/01-group.sql \
    && cp /tmp/rally-schema/ble-practice-schema.sql /docker-entrypoint-initdb.d/02-ble-practice.sql \
    && cp /tmp/rally-schema/admin-module.sql /docker-entrypoint-initdb.d/03-admin.sql \
    && chmod 0644 /docker-entrypoint-initdb.d/*.sql \
    && rm -r /tmp/rally-schema
