USE rally;

-- 008: 모임 활동과 경기·영상 분석 연결, 모임 참가자의 구장 리뷰.
-- 경기와 영상 분석의 원본은 match_entry, analysis_job(rally.sql)이며 여기에는 연결 정보만 둡니다.
-- 원본 경기나 분석이 삭제되면 연결도 함께 삭제됩니다.
CREATE TABLE IF NOT EXISTS group_match_link (
    match_id BIGINT PRIMARY KEY,
    event_id BIGINT NULL,
    recruitment_id BIGINT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    created_here BOOLEAN NOT NULL,
    created_at DATETIME(3) NOT NULL,
    INDEX (event_id),
    INDEX (recruitment_id),
    CHECK ((event_id IS NULL) <> (recruitment_id IS NULL)),
    FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE,
    FOREIGN KEY (event_id) REFERENCES group_club_event(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- actor는 영상을 올린 회원, subject는 분석된 선수입니다. 서로 다르면 subject가 동의해야 공유됩니다.
CREATE TABLE IF NOT EXISTS group_analysis_link (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    analysis_id BIGINT NOT NULL,
    match_id BIGINT NULL,
    event_id BIGINT NULL,
    recruitment_id BIGINT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    subject VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    shared BOOLEAN NOT NULL DEFAULT FALSE,
    subject_agreed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at DATETIME(3) NOT NULL,
    UNIQUE (analysis_id),
    INDEX (match_id),
    INDEX (event_id),
    INDEX (recruitment_id),
    INDEX (actor),
    INDEX (subject),
    CHECK ((match_id IS NOT NULL) + (event_id IS NOT NULL) + (recruitment_id IS NOT NULL) = 1),
    FOREIGN KEY (analysis_id) REFERENCES analysis_job(id) ON DELETE CASCADE,
    FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE,
    FOREIGN KEY (event_id) REFERENCES group_club_event(id),
    FOREIGN KEY (recruitment_id) REFERENCES group_recruitment(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;

-- 장소는 일정(group_club_event)의 값을 사용합니다. 출석이 확인된 참가자만 일정마다 한 번 작성합니다.
CREATE TABLE IF NOT EXISTS group_venue_review (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    event_id BIGINT NOT NULL,
    actor VARCHAR(191) COLLATE utf8mb4_bin NOT NULL,
    rating TINYINT NOT NULL,
    content VARCHAR(1000) NOT NULL,
    created_at DATETIME(3) NOT NULL,
    UNIQUE (event_id, actor),
    CHECK (rating BETWEEN 1 AND 5),
    FOREIGN KEY (event_id) REFERENCES group_club_event(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4;
