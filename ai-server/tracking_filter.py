import json
import numpy as np
from analysis_config import get_config

# 공통 설정 불러오기
config = get_config()

# 결과 저장 폴더
result_dir = config["result_dir"]

# 원본 트래킹 데이터 경로
tracking_path = result_dir / "tracking.json"

# 보정된 트래킹 데이터 경로
filtered_path = result_dir / "tracking_filtered.json"
# 원본 JSON 불러오기
with open(tracking_path, "r", encoding="utf-8") as f:

    tracking_data = json.load(f)

# 영상 정보
fps = tracking_data["fps"]
frames = tracking_data["frames"]
total_frames = len(frames)

print("FPS :", fps)
print("전체 프레임 :", total_frames)
# 단식 경기 선수 ID 고정
player_ids = {
    "near": 1,
    "far": 2
}

# 기존 선수 ID 기록
original_ids = {
    "near": set(),
    "far": set()
}

# 선수 ID 통합
for frame in frames:

    for player in frame["players"]:

        side = player["side"]

        # 기존 ID 기록
        original_ids[side].add(player["playerId"])

        # 원본 추적 ID 보존
        player["originalId"] = player["playerId"]

        # 선수 ID 변경
        player["playerId"] = player_ids[side]

print("선수 ID 통합 완료")
print("가까운 선수 기존 ID :", original_ids["near"])
print("먼 선수 기존 ID :", original_ids["far"])
# 선수별 좌표 배열 생성
positions = {
    "near": np.full((total_frames, 2), np.nan),
    "far": np.full((total_frames, 2), np.nan)
}

# 프레임별 좌표 저장
for frame in frames:

    index = frame["frameIndex"]

    for player in frame["players"]:

        side = player["side"]

        positions[side][index] = [
            player["courtX"],
            player["courtY"]
        ]

# 선수별 인식 현황 출력
for side, coords in positions.items():

    valid_count = np.isfinite(coords).all(axis=1).sum()

    missing_count = total_frames - valid_count

    print("-------------------------")
    print("선수 :", side)
    print("인식 프레임 :", valid_count)
    print("누락 프레임 :", missing_count)
    # 선수별 좌표 배열 생성
positions = {
    "near": np.full((total_frames, 2), np.nan),
    "far": np.full((total_frames, 2), np.nan)
}

# 프레임별 좌표 저장
for frame in frames:

    index = frame["frameIndex"]

    for player in frame["players"]:

        side = player["side"]

        positions[side][index] = [
            player["courtX"],
            player["courtY"]
        ]
        # 이상 좌표 제거 함수
def remove_outliers(coords):

    # 이전 프레임
    prev = coords[:-2]

    # 현재 프레임
    curr = coords[1:-1]

    # 다음 프레임
    nxt = coords[2:]

    # 이전 → 현재 이동 거리
    incoming = np.linalg.norm(
        curr - prev, axis=1
    )

    # 현재 → 다음 이동 거리
    outgoing = np.linalg.norm(
        nxt - curr, axis=1
    )

    # 이전 → 다음 직접 이동 거리
    direct = np.linalg.norm(
        nxt - prev, axis=1
    )

    # 이상 좌표 판단 기준
    mask = (
        (incoming > 0.5)
        & (outgoing > 0.5)
        & (direct < np.minimum(incoming, outgoing))
    )

    # 이상 좌표 프레임 번호
    indices = np.flatnonzero(mask) + 1

    # 이상 좌표 제거
    coords[indices] = np.nan

    return indices
# 선수별 이상 좌표 제거
for side, coords in positions.items():

    indices = remove_outliers(coords)

    valid_count = np.isfinite(coords).all(axis=1).sum()

    missing_count = total_frames - valid_count

    print("---------------------------")
    print("선수 :", side)
    print("제거된 프레임 :", indices)
    print("이상 좌표 개수 :", len(indices))
    print("유효 좌표 개수 :", valid_count)
    print("누락 좌표 개수 :", missing_count)
    # 최대 보간 프레임 수
max_gap = round(fps / 3)

# 누락 좌표 보간 함수
def interpolate_positions(coords, max_gap):

    # 정상 좌표의 프레임 번호
    valid = np.flatnonzero(
        np.isfinite(coords).all(axis=1)
    )

    # 보간 여부 기록
    filled = np.zeros(len(coords), dtype=bool)

    # 연속된 정상 좌표 비교
    for start, end in zip(valid[:-1], valid[1:]):

        # 누락된 프레임 개수
        gap = end - start - 1

        if 0 < gap <= max_gap:

            # 선형 보간
            coords[start + 1:end] = np.linspace(
                coords[start],
                coords[end],
                gap + 2
            )[1:-1]

            # 보간된 좌표 기록
            filled[start + 1:end] = True

    return filled
# 선수별 보간 기록
interpolated = {}

# 누락 좌표 보간 실행
for side, coords in positions.items():

    filled = interpolate_positions(coords, max_gap)

    interpolated[side] = filled

    # 보간된 좌표 개수
    filled_count = filled.sum()

    # 정상 좌표 개수
    valid_count = np.isfinite(coords).all(axis=1).sum()

    # 남은 누락 좌표 개수
    missing_count = total_frames - valid_count

    # 좌표 유지율
    rate = valid_count / total_frames * 100

    print("===========================")
    print("선수 :", side)
    print("보간된 좌표 :", filled_count)
    print("유효 좌표 :", valid_count)
    print("남은 누락 좌표 :", missing_count)
    print(f"좌표 유지율 : {rate:.2f}%")
    # 좌표 평활화 범위
smooth_radius = 1

# 평활화 결과 저장
smoothed_positions = {}

for side, coords in positions.items():

    result = coords.copy()

    for i in range(smooth_radius, len(coords) - smooth_radius):

        window = coords[i - smooth_radius:i + smooth_radius + 1]

        if np.isfinite(window).all():

            result[i] = window.mean(axis=0)

    smoothed_positions[side] = result

print("좌표 평활화 완료")
# 보정된 선수 데이터 생성
for frame in frames:

    index = frame["frameIndex"]

    # 기존 선수 정보 보관
    original = {
        p["side"]: p for p in frame["players"]
    }

    # 보정된 선수 목록
    players = []

    for side, coords in smoothed_positions.items():

        # 보정된 코트 좌표
        x, y = coords[index]

        # 복구되지 않은 좌표 제외
        if not np.isfinite([x, y]).all():
            continue

        # 기존 선수 정보 조회
        player = original.get(side, {})

        # 보정된 선수 정보
        player_info = {
            "playerId": player_ids[side],
            "originalId": player.get("originalId"),
            "side": side,
            "courtX": round(float(x), 3),
            "courtY": round(float(y), 3),
            "interpolated": bool(interpolated[side][index])
        }

        players.append(player_info)

    # 기존 선수 정보를 보정된 정보로 교체
    frame["players"] = players
    # 보정 정보 저장
tracking_data["filter"] = {
    "maxGap": max_gap,
    "smoothRadius": smooth_radius,
    "nearInterpolated": int(interpolated["near"].sum()),
    "farInterpolated": int(interpolated["far"].sum())
}

# 보정된 JSON 저장
with open(filtered_path, "w", encoding="utf-8") as f:

    json.dump(
        tracking_data,
        f,
        ensure_ascii=False,
        indent=4,
        allow_nan=False
    )

print("===========================")
print("트래킹 데이터 보정 완료")
print("저장 위치 :", filtered_path)