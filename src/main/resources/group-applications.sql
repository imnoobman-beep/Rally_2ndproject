USE rally;

CREATE TABLE IF NOT EXISTS group_recruitment_owner (
    recruitment_id BIGINT PRIMARY KEY,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

CREATE TABLE IF NOT EXISTS group_application (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    recruitment_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    status VARCHAR(16) NOT NULL,
    UNIQUE (recruitment_id, actor),
    INDEX (recruitment_id, status),
    INDEX (actor),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
