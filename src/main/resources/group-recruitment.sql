-- rally 데이터베이스에 적용한다. 기존 경기 및 모임 테이블은 보존한다.
CREATE DATABASE IF NOT EXISTS rally CHARACTER SET utf8mb4;
USE rally;

CREATE TABLE IF NOT EXISTS group_recruitment (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(120) NOT NULL,
    recruitment_type VARCHAR(20) NOT NULL,
    starts_at_utc DATETIME(3) NOT NULL,
    location_name VARCHAR(120) NOT NULL,
    capacity INT NOT NULL,
    description VARCHAR(1000) NOT NULL DEFAULT ''
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
