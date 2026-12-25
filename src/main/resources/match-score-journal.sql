-- 경기 점수판(세트 기록)과 참여자별 활동·자기 리뷰 저장소 추가.
-- 기존 데이터를 지우지 않으며 여러 번 실행해도 됩니다. 새 서버 프로그램을 올리기 전에 먼저 실행하세요.
USE rally;

DROP PROCEDURE IF EXISTS rally_upgrade_match_score;
DELIMITER $$
CREATE PROCEDURE rally_upgrade_match_score()
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'set_scores') THEN
    ALTER TABLE match_entry ADD COLUMN set_scores VARCHAR(60) NOT NULL DEFAULT '';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = DATABASE() AND table_name = 'match_entry' AND column_name = 'score_version') THEN
    ALTER TABLE match_entry ADD COLUMN score_version INT NOT NULL DEFAULT 0;
  END IF;
END$$
DELIMITER ;
CALL rally_upgrade_match_score();
DROP PROCEDURE rally_upgrade_match_score;

-- kind: ACTIVITY = 참여자끼리 보는 활동 기록, SELF = 본인만 보는 자기 리뷰
CREATE TABLE IF NOT EXISTS match_journal (
  id BIGINT AUTO_INCREMENT PRIMARY KEY,
  match_id BIGINT NOT NULL,
  member_id VARCHAR(50) NOT NULL,
  kind VARCHAR(10) NOT NULL,
  rating INT NULL,
  content TEXT NOT NULL,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  UNIQUE KEY uq_journal_match_member (match_id, member_id, kind),
  KEY ix_journal_member (member_id, kind),
  CONSTRAINT fk_journal_match FOREIGN KEY (match_id) REFERENCES match_entry(id) ON DELETE CASCADE
);
