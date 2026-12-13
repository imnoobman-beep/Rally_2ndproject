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
result_dir = config["result_dir"]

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
# 선수별 좌표 저장
positions = {
    "near": {},
    "far": {}
}

for frame in frames:

    index = frame["frameIndex"]

    for player in frame["players"]:

        side = player["side"]

        positions[side][index] = (
            player["courtX"],
            player["courtY"]
        )
        # 선수 이동 통계 계산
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
# 선수별 통계 저장
statistics = {}

for side, coords in positions.items():

    result = calculate_movement(coords, fps)

    statistics[side] = result

    print("===========================")
    print("선수 :", side)
    print("이동 거리 :", result["totalDistance"], "m")
    print("분석 시간 :", result["validTime"], "초")
    print("평균 속도 :", result["averageSpeed"], "m/s")
    print("평균 시속 :", result["averageSpeedKmh"], "km/h")
    # 실제 코트 정보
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
# 선수별 코트 점유율 계산
for side, coords in positions.items():

    zone = calculate_zone(coords, side)

    # 기존 통계에 점유율 추가
    statistics[side]["zone"] = zone

    print("===========================")
    print("선수 :", side)
    print("전위 점유율 :", zone["frontRate"], "%")
    print("중위 점유율 :", zone["middleRate"], "%")
    print("후위 점유율 :", zone["backRate"], "%")
    print("유효 프레임 :", zone["validFrames"])
    print("제외 프레임 :", zone["excludedFrames"])
    # 좌우 점유율 계산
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
# 선수별 추가 통계 계산
for side, coords in positions.items():

    horizontal = calculate_horizontal(coords, side)

    recovery = calculate_recovery(coords, side, fps)

    # 기존 통계에 추가
    statistics[side]["horizontal"] = horizontal
    statistics[side]["recovery"] = recovery

    print("===========================")
    print("선수 :", side)
    print("좌측 점유율 :", horizontal["leftRate"], "%")
    print("우측 점유율 :", horizontal["rightRate"], "%")
    print("중앙 복귀 횟수 :", recovery["recoveryCount"])
    print("평균 복귀 시간 :", recovery["averageRecoveryTime"], "초")
    # 히트맵 저장 경로
heatmap_path = result_dir / "heatmap.png"
# 실제 1m당 픽셀 크기
scale = 50

# 히트맵 가로 및 코트 절반 높이
map_width = round(court_width * scale)
map_height = round(half_court * scale)

# 선수별 히트맵 저장
heatmaps = {}
# 선수별 히트맵 생성
for side, coords in positions.items():

    # 빈 히트맵 생성
    grid = np.zeros(
        (map_height, map_width),
        dtype=np.float32
    )

    for x, y in coords.values():

        # 네트로부터 거리
        if side == "near":
            depth = y - net_y
        else:
            depth = net_y - y

        # 코트 범위 밖 좌표 제외
        if not (0 <= x <= court_width
                and 0 <= depth <= half_court):
            continue

        # 실제 좌표를 이미지 좌표로 변환
        col = round(x / court_width * (map_width - 1))

        row = round(depth / half_court * (map_height - 1))

        # 해당 위치 방문 횟수 누적
        grid[row, col] += 1

    print(side, "누적 좌표 수 :", grid.sum())

    # 선수별 유효 프레임 수 차이 보정
    grid /= max(grid.sum(), 1)

    # 주변 영역으로 부드럽게 확산
    heatmaps[side] = cv2.GaussianBlur(
        grid,
        (0, 0),
        12
    )
    # 상대편 코트 상하 반전
far_map = heatmaps["far"][::-1]

# 가까운 선수 코트
near_map = heatmaps["near"]

# 전체 코트 결합
heat = np.vstack((far_map, near_map))

# 0~255 범위로 변환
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
# 히트맵 이미지 저장
if not cv2.imwrite(str(heatmap_path), heatmap_image):
    raise RuntimeError("히트맵 저장 실패")

print("===========================")
print("히트맵 생성 완료")
print("저장 위치 :", heatmap_path)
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