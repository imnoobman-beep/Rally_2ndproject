import json
import cv2
import math
import numpy as np
from analysis_config import get_config
from itertools import groupby

# 공통 설정 불러오기
config = get_config()

# 영상 정보
video_name = config["video_name"]
result_dir = config["tracking_dir"]

# 셔틀콕 데이터 경로
shuttle_path = result_dir / "shuttle.json"

# 셔틀콕 데이터 불러오기
with open(shuttle_path, "r", encoding="utf-8") as f:

    shuttle_data = json.load(f)

fps = shuttle_data["fps"]
frames = shuttle_data["frames"]

print("FPS :", fps)
print("전체 프레임 :", len(frames))
# 셔틀콕 좌표 비교 함수
def point_key(point):
    if point["visible"]:
        return(point["x"],point["y"])
    return None
# 반복 좌표 판단 기준
min_repeat = max(5, round(fps * 0.2))

# 제거된 좌표 개수
removed_count = 0

# 연속된 동일 좌표 그룹화
for xy, group in groupby(frames, key=point_key):

    run = list(group)

    # 미인식 좌표 및 짧은 반복 제외
    if xy is None or len(run) < min_repeat:
        continue

    print(
        "이상 좌표 발견 :",
        xy,
        "시작 프레임 :", run[0]["frameIndex"],
        "종료 프레임 :", run[-1]["frameIndex"],
        "반복 횟수 :", len(run)
    )

    # 이상 좌표를 미인식 상태로 변경
    for point in run:

        point["visible"] = False
        point["x"] = None
        point["y"] = None

        removed_count += 1

print("제거된 이상 좌표 :", removed_count)
# 선수 관절 데이터 경로
tracking_path = result_dir / "tracking.json"
# 선수 데이터 불러오기
with open(tracking_path, "r", encoding="utf-8") as f:

    tracking_data = json.load(f)

player_frames = tracking_data["frames"]
doubles = config["mode"] == "doubles"
if doubles:
    from racket_contact import RacketContact
    contact = RacketContact(result_dir, tracking_data, shuttle_data)
    unsupported = []

# 타격 후보 저장
hit_candidates = []

# 앞뒤 검사 범위
radius = 3

# 최소 방향 전환 각도
angle_threshold = 40

# 중복 타격 방지 프레임
min_gap = 7
if doubles:
    from flight_hits import detect_turns
    hit_candidates = detect_turns(frames, contact, fps, shuttle_data["width"], unsupported)

else:
    for i in range(radius, len(frames) - radius):

        window = frames[i - radius:i + radius + 1]

        # 셔틀콕 누락 구간 제외
        if not all(point["visible"] for point in window):
            continue

        # 이전, 현재, 이후 좌표
        a = np.array([
            window[0]["x"],
            window[0]["y"]
        ])

        b = np.array([
            window[radius]["x"],
            window[radius]["y"]
        ])

        c = np.array([
            window[-1]["x"],
            window[-1]["y"]
        ])

        # 이동 벡터 계산
        u = b - a
        v = c - b

        # 미세한 좌표 흔들림 제외
        if min(np.linalg.norm(u), np.linalg.norm(v)) < 10:
            continue
            # 외적 크기
        cross = abs(u[0] * v[1] - u[1] * v[0])

        # 내적
        dot = np.dot(u, v)

        # 방향 전환 각도 계산
        angle = round(math.degrees(math.atan2(cross, dot)))

        # 각도가 작은 경우 제외
        if angle < angle_threshold:
            continue
        # 가장 가까운 손목 거리
        min_distance = float("inf")
            # 선수별 손목 최소 거리
        player_distances = {
            "near": float("inf"),
            "far": float("inf")
        }

        # 현재 프레임 선수 검사
        for player in player_frames[i]["players"]:

            box_height = max(player["boxHeight"], 1)

            # 양쪽 손목 검사
            for key in ["leftWrist", "rightWrist"]:

                wrist = player["joints"][key]

                # 인식 신뢰도가 낮으면 제외
                if wrist["confidence"] < 0.35:
                    continue

                wrist_position = [
                    wrist["x"],
                    wrist["y"]
                ]

                # 손목과 셔틀콕 거리
                distance = math.dist(b, wrist_position)

                # 선수 크기 기준으로 거리 보정
                ratio = distance / box_height

                min_distance = min(min_distance, ratio)
                            # 선수 위치 구분
                side = player["side"]

                # 선수별 최소 손목 거리 저장
                player_distances[side] = min(
                    player_distances[side],
                    ratio
                )

        # 선수와 너무 멀리 떨어진 경우 제외
        if min_distance > 1.0:
            continue
            # 선수별 거리 가져오기
        near_distance = player_distances["near"]
        far_distance = player_distances["far"]

        # 타격 선수 판별
        hitter = "unknown"

        # 양쪽 선수 모두 비교 가능한 경우
        if math.isfinite(near_distance) and math.isfinite(far_distance):

            # 거리 차이가 충분한 경우
            if abs(near_distance - far_distance) >= 0.15:

                if near_distance < far_distance:
                    hitter = "near"
                else:
                    hitter = "far"
            # 타격 후보 생성
            # 타격 후보 생성
        candidate = {
            "frameIndex": i,
            "timeMs": frames[i]["timeMs"],
            "x": frames[i]["x"],
            "y": frames[i]["y"],
            "angle": angle,
            "distance": round(min_distance, 3),
            "hitter": hitter
        }


        # 중복 타격 검사
        if hit_candidates:

            previous = hit_candidates[-1]

            gap = i - previous["frameIndex"]

            if gap <= min_gap:

                # 방향 변화가 더 큰 후보 선택
                if angle > previous["angle"]:
                    hit_candidates[-1] = candidate

                continue

        hit_candidates.append(candidate)
    # 신뢰도 검사를 통과한 타격
valid_hits = []

# 낮은 신뢰도의 타격
uncertain_hits = []

for hit in hit_candidates:

    index = hit["frameIndex"]

    # 타격 이후 약 0.33초 검사
    future = frames[index:index + 11]

    # 셔틀콕 정상 검출 개수
    visible_count = sum(
        point["visible"] for point in future
    )

    # 타격 이후 6프레임 이동 거리
    movement = None

    if index + 6 < len(frames):

        next_point = frames[index + 6]

        if next_point["visible"]:

            movement = math.dist(
                (hit["x"], hit["y"]),
                (next_point["x"], next_point["y"])
            )

    # 이동 거리와 추적 연속성이 모두 낮은 경우
    if (
        movement is not None
        and movement < 35
        and len(future) == 11
        and visible_count < 8
    ):

        uncertain_hits.append(hit)
        continue

    valid_hits.append(hit)

print("기존 타격 후보 :", len(hit_candidates))
print("신뢰도 낮은 후보 :", len(uncertain_hits))
print("유효 타격 후보 :", len(valid_hits))

# 이후 분석에는 유효 후보 사용
hit_candidates = valid_hits
    # 반대편 선수 정보
opposite = {
    "near": "far",
    "far": "near"
}

# 마지막으로 판별된 타격 위치
left = None

# UNKNOWN 타격 보정
for i, hit in enumerate(hit_candidates):

    # 추정 여부
    hit["inferred"] = False

    if hit["hitter"] == "unknown":
        continue

    # 연속 UNKNOWN이 1~2개인 경우
    if left is not None and 2 <= i - left <= 3:

        side = hit_candidates[left]["hitter"]

        # 예상 타격 순서 계산
        if (i - left) % 2 == 0:
            expected = side
        else:
            expected = opposite[side]

        # 앞뒤 타격 시간 차이
        time_gap = (
            hit["timeMs"]
            - hit_candidates[left]["timeMs"]
        )

        # 타격 순서 일치 및 3초 이내
        if hit["hitter"] == expected and time_gap <= 3000:

            for j in range(left + 1, i):

                side = opposite[side]

                hit_candidates[j]["hitter"] = side
                hit_candidates[j]["inferred"] = True

    left = i
    # 선수별 타격 횟수
# 팀 교대 검증. 연속된 세 타격의 팀을 직접 판정한 구간만 집계
rally_gap = 3000


def check_rallies(hits, gap):
    groups = []
    for hit in hits:
        if groups:
            prev = groups[-1][-1]
            delay = hit["timeMs"] - prev["timeMs"]
            if (0 < delay <= gap and prev["hitter"] in ("near", "far")
                    and hit["hitter"] in ("near", "far")
                    and hit["hitter"] != prev["hitter"]):
                groups[-1].append(hit)
                continue
        groups.append([hit])

    accepted = []
    review = []
    for group in groups:
        if doubles and len(group) == 2:
            from short_exchange import supported_pair
            if supported_pair(group, frames, shuttle_data["width"], shuttle_data["height"], fps):
                for hit in group:
                    hit["validation"] = "short_exchange"
                accepted.append(group)
                continue
        direct = 0
        for hit in group:
            direct = 0 if hit.get("inferred") else direct + 1
            if direct >= 3:
                accepted.append(group)
                break
        else:
            review.append(group)
    return accepted, review


if doubles:
<<<<<<< HEAD
    from flight_hits import resolve_overlap, frozen_returns
    resolve_overlap(hit_candidates)
    from overhead_return import overhead_returns
    hit_candidates = overhead_returns(hit_candidates, frames, contact, fps,
                                       shuttle_data["width"], shuttle_data["height"])
    hit_candidates = frozen_returns(hit_candidates, frames, contact, fps, shuttle_data["width"])
=======
    from flight_hits import resolve_overlap
    resolve_overlap(hit_candidates)
    from overhead_return import overhead_returns
    hit_candidates = overhead_returns(hit_candidates, frames, contact, fps,
                                       shuttle_data["width"], shuttle_data["height"])
>>>>>>> branch 'main' of https://github.com/imnoobman-beep/Rally_2dproject.git
candidate_count = len(hit_candidates)
rallies, review_groups = check_rallies(hit_candidates, rally_gap)
hit_candidates = [hit for group in rallies for hit in group]
print("검증 전 후보 수", candidate_count)
print("교대 검증 통과", len(hit_candidates))

if doubles:
    player_hits = {p["playerId"]: 0 for f in contact.filtered for p in f["players"]}
    unassigned = 0
    for hit in hit_candidates:
        pid = hit["playerId"]
        if pid is None:
            unassigned += 1
        else:
            player_hits[pid] += 1
    print("선수별 타격 수", player_hits, "개인 미확정", unassigned)

hit_counts = {
    "near": 0,
    "far": 0,
    "unknown": 0
}

for hit in hit_candidates:

    hitter = hit["hitter"]

    hit_counts[hitter] += 1

print("===========================")
print("가까운 선수 타격 :", hit_counts["near"])
print("먼 선수 타격 :", hit_counts["far"])
print("미판별 타격 :", hit_counts["unknown"])
# 랠리별 통계 저장
rally_results = []

for index, rally in enumerate(rallies, start=1):

    # 시작 및 종료 시간
    start_time = rally[0]["timeMs"]
    end_time = rally[-1]["timeMs"]

    # 랠리 지속 시간
    duration = (end_time - start_time) / 1000

    # 선수별 타격 횟수
    near_count = 0
    far_count = 0
    unknown_count = 0

    for hit in rally:

        if hit["hitter"] == "near":
            near_count += 1

        elif hit["hitter"] == "far":
            far_count += 1

        else:
            unknown_count += 1

    # 랠리 정보 저장
    rally_info = {
        "rallyId": index,
        "startTimeMs": start_time,
        "endTimeMs": end_time,
        "duration": round(duration, 3),
        "hitCount": len(rally),
        "nearCount": near_count,
        "farCount": far_count,
        "unknownCount": unknown_count,
        "hits": rally
    }

    rally_results.append(rally_info)
    print("===========================")
print("랠리 분석 완료")
print("전체 랠리 수 :", len(rally_results))

for rally in rally_results:

    print("---------------------------")
    print("랠리 번호 :", rally["rallyId"])
    print("시작 시간 :", rally["startTimeMs"] / 1000, "초")
    print("종료 시간 :", rally["endTimeMs"] / 1000, "초")
    print("지속 시간 :", rally["duration"], "초")
    print("전체 타격 :", rally["hitCount"])
    print("가까운 선수 :", rally["nearCount"])
    print("먼 선수 :", rally["farCount"])
    print("미판별 :", rally["unknownCount"])
print("타격 후보 분석 완료")
print("타격 후보 개수 :", len(hit_candidates))

for hit in hit_candidates:

    print(
        f"프레임 : {hit['frameIndex']} "
        f"시간 : {hit['timeMs'] / 1000:.2f}초 "
        f"좌표 : ({hit['x']}, {hit['y']})"
    )
    # 기존 통합 영상
    # 전체 랠리 개수
total_rallies = len(rally_results)

# 전체 랠리 시간
total_duration = sum(
    rally["duration"] for rally in rally_results
)

# 평균 랠리 시간
if total_rallies > 0:

    average_duration = total_duration / total_rallies

else:

    average_duration = 0
    # 가장 타격이 많은 랠리
longest_rally = max(
    rally_results,
    key=lambda rally: rally["hitCount"],
    default=None
)

# 최장 랠리 타격 횟수
max_hit_count = (
    longest_rally["hitCount"]
    if longest_rally else 0
)

# 최장 랠리 지속 시간
max_duration = max(
    (rally["duration"] for rally in rally_results),
    default=0
)
# 랠리 분석 결과
rally_data = {
    "videoName": video_name,
    "fps": fps,

    # 전체 통계
    "summary": {
        "totalRallies": total_rallies,
        "totalHits": len(hit_candidates),
        "nearHits": hit_counts["near"],
        "farHits": hit_counts["far"],
        "unknownHits": hit_counts["unknown"],
        "averageDuration": round(average_duration, 3),
        "maxDuration": max_duration,
        "maxHitCount": max_hit_count
    },

    # 랠리별 상세 정보
    "rallies": rally_results
}
rally_data["summary"]["candidateCount"] = candidate_count
rally_data["summary"]["reviewHitCount"] = candidate_count - len(hit_candidates)
rally_data["reviewGroups"] = review_groups

# 랠리 분석 결과 저장 경로
if doubles:
    rally_data["summary"]["estimatedContacts"] = sum(
        bool(hit.get("estimatedContact")) for hit in hit_candidates)
    rally_data["unsupportedTurns"] = unsupported
    rally_data["summary"]["unsupportedTurnCount"] = len(unsupported)
    rally_data["mode"] = "doubles"
    rally_data["startFrame"] = tracking_data["startFrame"]
    rally_data["summary"]["playerHits"] = player_hits
    rally_data["summary"]["unassignedHits"] = unassigned

rally_path = result_dir / "rally.json"
# JSON 저장
with open(rally_path, "w", encoding="utf-8") as f:

    json.dump(
        rally_data,
        f,
        ensure_ascii=False,
        indent=4,
        allow_nan=False
    )

print("===========================")
print("랠리 통계 JSON 저장 완료")
print("저장 위치 :", rally_path)
# 기존 통합 영상
video_path = result_dir / "final.mp4"

# 타격 검증 영상
hit_video_path = result_dir / "hit_v5.mp4"
# 영상 불러오기
cap = cv2.VideoCapture(str(video_path))

if not cap.isOpened():
    raise RuntimeError("통합 영상을 열 수 없습니다.")

width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))

# 영상 저장 설정
fourcc = cv2.VideoWriter_fourcc(*"mp4v")

out = cv2.VideoWriter(
    str(hit_video_path),
    fourcc,
    fps,
    (width, height)
)

if not out.isOpened():
    cap.release()
    raise RuntimeError("검증 영상을 생성할 수 없습니다.")
# 프레임 번호별 타격 후보 저장
hit_map = {}

for hit in hit_candidates:

    index = hit["frameIndex"]

    hit_map[index] = hit

# 현재 프레임
frame_index = 0

# 타격 후보 순번
hit_count = 0

# 정지 화면 유지 시간
pause_frames = round(fps * 0.4)
while True:

    ret, frame = cap.read()

    if not ret:
        break

    # 타격 후보 프레임 확인
    if frame_index in hit_map:

        hit = hit_map[frame_index]

        hit_count += 1

        x = hit["x"]
        y = hit["y"]

        # 타격 위치 표시
        if x is not None and y is not None:
            cv2.circle(frame, (x, y), 30, (0, 0, 255), 3, cv2.LINE_AA)

        # 타격 선수
        hitter = hit["hitter"]

        # 선수별 표시 색상
        if hitter == "near":

            hit_color = (255, 220, 0)

        elif hitter == "far":

            hit_color = (0, 140, 255)

        else:

            hit_color = (0, 255, 255)

        # 타격 선수 표시
        text = f"HIT! #{hit_count} {hitter.upper()}"
        if hit.get("estimatedContact"):
            text += " EST"
        if doubles:
            text += f" ID {hit['playerId'] or '?'}"
                # 추정된 타격 표시
        if hit.get("evidence") == "offscreenOverhead":
            text += " OFFSCREEN"
        elif hit["inferred"]:
            text += " *"

        # 검은색 테두리
        cv2.putText(
            frame,
            text,
            (30, 100),
            cv2.FONT_HERSHEY_SIMPLEX,
            1.5,
            (0, 0, 0),
            7,
            cv2.LINE_AA
        )

        # 빨간색 타격 표시
        cv2.putText(
            frame,
            text,
            (30, 100),
            cv2.FONT_HERSHEY_SIMPLEX,
            1.5,
            hit_color,
            3,
            cv2.LINE_AA
        )

        # 타격 순간 정지 화면
        for _ in range(pause_frames):

            out.write(frame)

    # 일반 영상 저장
    out.write(frame)

    frame_index += 1
cap.release()
out.release()

print("===========================")
print("타격 검증 영상 생성 완료")
print("검증 통과 타격 :", hit_count)
print("저장 위치 :", hit_video_path)
