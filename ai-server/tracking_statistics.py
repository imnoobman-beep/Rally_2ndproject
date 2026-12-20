import json
import math
import cv2
import numpy as np
from analysis_config import get_config

# 공통 설정 불러오기
config = get_config()

# 영상 이름
video_name = config["video_name"]

# 결과 저장 폴더
result_dir = config["tracking_dir"]

# 보정된 트래킹 데이터 경로
filtered_path = result_dir / "tracking_filtered.json"

# 통계 결과 저장 경로
statistics_path = result_dir / "statistics.json"

# JSON 불러오기
with open(filtered_path, "r", encoding="utf-8") as f:

    tracking_data = json.load(f)

# 영상 정보
fps = tracking_data["fps"]
frames = tracking_data["frames"]

print("FPS :", fps)
print("전체 프레임 :", len(frames))
doubles = config["mode"] == "doubles"
if tracking_data.get("mode", "singles") != config["mode"]:
    raise ValueError("분석 모드가 다릅니다.")
if not frames or not math.isfinite(fps) or fps <= 0:
    raise ValueError("영상 정보가 올바르지 않습니다.")

# 같은 편도 서로 다른 추적 ID로 분리한다.
positions = {} if doubles else {"near": {}, "far": {}}
sides = {} if doubles else {"near": "near", "far": "far"}
filled = {}
for frame in frames:
    index = frame["frameIndex"]
    for player in frame["players"]:
        side = player["side"]
        key = player["playerId"] if doubles else side
        coords = positions.setdefault(key, {})
        if index in coords or sides.setdefault(key, side) != side:
            raise ValueError(f"중복 ID 또는 코트 방향 변경: {key}, {index}")
        coords[index] = (player["courtX"], player["courtY"])
        filled[key] = filled.get(key, 0) + int(player.get("interpolated", False))

if doubles and not positions:
    raise ValueError("추적된 복식 선수가 없습니다.")

def smooth_movement(coords, fps, seconds=0.06):
    indices = np.array(sorted(coords))
    result = dict(coords)
    if len(indices) < 3:
        return result

    # 누락 구간을 건너뛰지 않도록 연속 구간으로 분리
    cuts = np.flatnonzero(np.diff(indices) != 1) + 1
    sigma = fps * seconds
    radius = max(1, round(3 * sigma))
    weights = cv2.getGaussianKernel(2 * radius + 1, sigma).ravel()

    for group in np.split(indices, cuts):
        if len(group) < 3:
            continue

        xy = np.array([coords[i] for i in group], dtype=float)
        padded = np.pad(xy, ((radius, radius), (0, 0)),
                        mode="reflect", reflect_type="odd")

        x = np.convolve(padded[:, 0], weights, mode="valid")
        y = np.convolve(padded[:, 1], weights, mode="valid")
        result.update(zip(group, zip(x, y)))

    return result


def calculate_movement(coords, fps):

    total_distance = 0.0
    valid_count = 0

    for index in sorted(coords):

        # 이전 프레임이 존재하는 경우만 계산
        if index - 1 in coords:

            previous = coords[index - 1]
            current = coords[index]

            # 두 좌표 사이의 거리
            distance = math.dist(previous, current)

            # 이동 거리 누적
            total_distance += distance

            valid_count += 1

    # 실제 계산 가능한 시간
    valid_time = valid_count / fps

    # 평균 속도 계산
    if valid_time > 0:

        average_speed = total_distance / valid_time

    else:

        average_speed = 0.0

    # 통계 결과 반환
    return {
        "totalDistance": round(total_distance, 2),
        "validTime": round(valid_time, 2),
        "averageSpeed": round(average_speed, 2),
        "averageSpeedKmh": round(average_speed * 3.6, 2)
    }
court_width = tracking_data["court"]["width"]
court_height = tracking_data["court"]["height"]
net_y = tracking_data["court"]["netY"]

# 코트 절반 길이
half_court = court_height / 2

# 구역별 길이
zone_length = half_court / 3
# 전위, 중위, 후위 점유율 계산
def calculate_zone(coords, side):

    front = 0
    middle = 0
    back = 0

    # 코트 범위 밖 좌표 개수
    excluded = 0

    for x, y in coords.values():

        # 네트로부터 거리 계산
        if side == "near":
            distance = y - net_y
        else:
            distance = net_y - y

        # 자기 코트 범위 밖 좌표 제외
        if not (0 <= x <= court_width
                and 0 <= distance <= half_court):

            excluded += 1
            continue

        # 전위
        if distance < zone_length:
            front += 1

        # 중위
        elif distance < zone_length * 2:
            middle += 1

        # 후위
        else:
            back += 1

    # 전체 유효 프레임
    total = front + middle + back

    # 점유율 반환
    return {
        "frontRate": round(front / total * 100, 2) if total else 0,
        "middleRate": round(middle / total * 100, 2) if total else 0,
        "backRate": round(back / total * 100, 2) if total else 0,
        "validFrames": total,
        "excludedFrames": excluded
    }
def calculate_horizontal(coords, side):

    left = 0
    right = 0

    center_x = court_width / 2

    for x, y in coords.values():

        # 네트로부터 거리 계산
        if side == "near":
            distance = y - net_y
        else:
            distance = net_y - y

        # 코트 범위 밖 좌표 제외
        if not (0 <= x <= court_width
                and 0 <= distance <= half_court):
            continue

        # 좌우 구분
        if x < center_x:
            left += 1
        else:
            right += 1

    total = left + right

    return {
        "leftRate": round(left / total * 100, 2) if total else 0,
        "rightRate": round(right / total * 100, 2) if total else 0
    }
# 중앙 복귀 분석
def calculate_recovery(coords, side, fps):

    # 코트 중앙 위치
    center_x = court_width / 2
    center_y = half_court / 2

    # 중앙 진입 및 이탈 기준
    enter_radius = 1.0
    exit_radius = 1.5

    # 중앙 진입 여부
    ready = False

    # 이탈 시작 프레임
    start = None

    # 복귀 시간 저장
    recovery_times = []

    for index in range(len(frames)):

        # 좌표 누락 시 초기화
        if index not in coords:

            ready = False
            start = None
            continue

        x, y = coords[index]

        if side == "near":
            depth = y - net_y
        else:
            depth = net_y - y

        # 코트 범위 밖 좌표 제외
        if not (0 <= x <= court_width
                and 0 <= depth <= half_court):

            ready = False
            start = None
            continue

        # 중앙으로부터 거리
        distance = math.dist(
            (x, depth),
            (center_x, center_y)
        )

        # 중앙 진입
        if distance <= enter_radius:

            if start is not None:

                recovery_time = (index - start) / fps

                recovery_times.append(recovery_time)

            start = None
            ready = True

        # 중앙 이탈
        elif ready and distance >= exit_radius:

            start = index
            ready = False

    # 평균 복귀 시간
    if recovery_times:

        average_time = sum(recovery_times) / len(recovery_times)

    else:

        average_time = None

    return {
        "recoveryCount": len(recovery_times),
        "averageRecoveryTime": (
            round(average_time, 2)
            if average_time is not None else None
        )
    }
scale = 50
map_width = round(court_width * scale)
map_height = round(half_court * scale)


def save_heatmap(grid, path):
    heat = cv2.GaussianBlur(grid, (0, 0), 12)
    level = np.uint8(
        255 * (heat / max(heat.max(), 1e-10))
    )

    # 히트맵 색상 적용
    heatmap_image = cv2.applyColorMap(
        level,
        cv2.COLORMAP_INFERNO
    )
    # 전체 이미지 높이
    full_height = map_height * 2

    # 코트 라인 색상
    line_color = (220, 220, 220)

    # 코트 외곽선
    cv2.rectangle(
        heatmap_image,
        (0, 0),
        (map_width - 1, full_height - 1),
        line_color,
        2
    )

    # 단식 사이드라인
    for x in [0.46, 5.64]:

        px = round(x * scale)

        cv2.line(
            heatmap_image,
            (px, 0),
            (px, full_height - 1),
            line_color,
            1
        )

    # 서비스 라인
    for y in [0.76, 4.72, 8.68, 12.64]:

        py = round(y * scale)

        cv2.line(
            heatmap_image,
            (0, py),
            (map_width - 1, py),
            line_color,
            1
        )

    # 중앙 세로선
    center_x = map_width // 2

    cv2.line(
        heatmap_image,
        (center_x, 0),
        (center_x, round(4.72 * scale)),
        line_color,
        1
    )

    cv2.line(
        heatmap_image,
        (center_x, round(8.68 * scale)),
        (center_x, full_height - 1),
        line_color,
        1
    )

    # 네트 표시
    cv2.line(
        heatmap_image,
        (0, map_height),
        (map_width - 1, map_height),
        (255, 255, 255),
        3
    )

    ok, image = cv2.imencode(".png", heatmap_image)
    if not ok:
        raise RuntimeError("히트맵 생성 실패")
    path.write_bytes(image.tobytes())


def empty_grid():
    return np.zeros((map_height * 2, map_width), dtype=np.float32)


statistics = {}
teams = {"near": empty_grid(), "far": empty_grid()}

for key, coords in positions.items():
    side = sides[key]
    movement = smooth_movement(coords, fps) if doubles else coords
    result = calculate_movement(movement, fps)

    if doubles:
        result["distanceBeforeSmoothing"] = calculate_movement(coords, fps)["totalDistance"]
    result["zone"] = calculate_zone(coords, side)
    result["horizontal"] = calculate_horizontal(coords, side)
    result["recovery"] = calculate_recovery(coords, side, fps)
    grid = empty_grid()

    for x, y in coords.values():
        depth = y - net_y if side == "near" else net_y - y
        if 0 <= x <= court_width and 0 <= depth <= half_court:
            col = round(x / court_width * (map_width - 1))
            row = round(depth / half_court * (map_height - 1))
            row = map_height + row if side == "near" else map_height - 1 - row
            grid[row, col] += 1

    teams[side] += grid
    if doubles:
        path = result_dir / f"heatmap_player_{key}.png"
        save_heatmap(grid, path)
        result.update({
            "playerId": key, "side": side,
            "trackedFrames": len(coords),
            "missingFrames": len(frames) - len(coords),
            "interpolatedFrames": filled[key],
            "heatmapFile": path.name
        })

    statistics[key] = result
    print(key, side, result["totalDistance"], "m", result["averageSpeedKmh"], "km/h")

team_files = {}
for side, grid in teams.items():
    if doubles:
        path = result_dir / f"heatmap_{side}.png"
        save_heatmap(grid, path)
        team_files[side] = path.name
    grid /= max(grid.sum(), 1)

heatmap_path = result_dir / "heatmap.png"
save_heatmap(teams["near"] + teams["far"], heatmap_path)

# 전체 영상 길이 계산
duration = len(frames) / fps

# 최종 분석 결과 구성
statistics_data = {
    "videoName": video_name,
    "fps": fps,
    "totalFrames": len(frames),
    "durationSeconds": round(duration, 3),
    "heatmapFile": heatmap_path.name,
    "players": statistics
}
# Keep coaching eligibility separate from the original movement statistics.
from tracking_quality import assess
raw_path = result_dir / "tracking.json"
raw_tracking = json.loads(raw_path.read_text(encoding="utf-8-sig")) if raw_path.exists() else None
statistics_data["trackingQuality"] = assess(tracking_data, raw_tracking)

if doubles:
    statistics_data["mode"] = "doubles"
    statistics_data["startFrame"] = tracking_data.get("startFrame", 0)
    statistics_data["teamHeatmaps"] = team_files
    for side in teams:
        count = sum(value == side for value in sides.values())
        if count != 2:
            print(f"주의: {side} 추적 ID {count}개. 누락 또는 ID 변경을 확인하세요.")

# 통계 JSON 파일 저장
with open(statistics_path, "w", encoding="utf-8") as f:

    json.dump(
        statistics_data,
        f,
        ensure_ascii=False,
        indent=4,
        allow_nan=False
    )

print("===========================")
print("경기 통계 분석 완료")
print("통계 JSON 저장 완료")
print("저장 위치 :", statistics_path)