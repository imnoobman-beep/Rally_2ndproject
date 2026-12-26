-- 적용 대상: Rally 개발 DB (admin-module.sql 적용 후).
-- 정리 스트레칭만 담긴 CSV이므로 독립 실행 가능한 초급 루틴으로 등록한다.
-- 단계당 1분은 현재 앱의 분 단위 표시값이다. 실제 유지 시간과 방법은 단계명에 적는다.
SET NAMES utf8mb4;

SET @routine_title = '배드민턴 정리 스트레칭';
SET @seed_actor = 'seed:practice-cooldown-csv';
SET @routine_body = '{"format":"rally-practice-v1","level":"beginner","steps":[{"title":"어깨 스트레칭 · 20~30초 — 한 팔을 가슴 앞으로 펴고 반대 팔로 당기기 (좌우)","minutes":1,"cooldown":false},{"title":"삼두근 스트레칭 · 20~30초 — 팔을 머리 뒤로 굽히고 팔꿈치를 살짝 누르기 (좌우)","minutes":1,"cooldown":false},{"title":"손목 스트레칭 · 20~30초 — 팔을 펴고 손끝을 위·아래로 부드럽게 당기기","minutes":1,"cooldown":false},{"title":"앞 허벅지 · 20~30초 — 벽을 잡고 발목을 엉덩이 쪽으로 당기기 (좌우)","minutes":1,"cooldown":false},{"title":"뒤 허벅지 · 20~30초 — 한 발을 앞에 뻗고 허리를 편 채 상체 숙이기 (좌우)","minutes":1,"cooldown":false},{"title":"종아리 · 20~30초 — 벽을 밀며 뒷다리 뒤꿈치를 바닥에 붙이기 (좌우)","minutes":1,"cooldown":false},{"title":"엉덩이 · 20~30초 — 누워서 발목을 반대쪽 무릎에 올리고 다리 당기기 (좌우)","minutes":1,"cooldown":false}]}';

INSERT INTO admin_content (kind, title, body, status, created_by, updated_by)
SELECT 'DRILL', @routine_title, @routine_body, 'PUBLISHED', @seed_actor, @seed_actor
WHERE NOT EXISTS (
  SELECT 1 FROM admin_content
  WHERE kind = 'DRILL' AND created_by = @seed_actor
);

SELECT id, title, status, JSON_LENGTH(body, '$.steps') AS step_count
FROM admin_content
WHERE kind = 'DRILL' AND created_by = @seed_actor;

