import json
import csv
import cv2
from collections import deque
from analysis_config import get_config

# 공통 설정 불러오기
config = get_config()

# 영상 정보
video_name = config["video_name"]
result_dir = config["tracking_dir"]

# 선수 트래킹 데이터
tracking_path = result_dir / "tracking_filtered.json"

# TrackNet 분석 결과
csv_dir = result_dir / "gap3_raw_v1" if config["mode"] == "doubles" else result_dir
csv_path = csv_dir / f"{video_name}_ball.csv"

# 셔틀콕 JSON 저장 경로
shuttle_path = result_dir / "shuttle.json"
# 선수 트래킹 데이터 불러오기
with open(tracking_path, "r", encoding="utf-8") as f:

    tracking_data = json.load(f)

fps = tracking_data["fps"]
width = tracking_data["width"]
height = tracking_data["height"]
total_frames = tracking_data["totalFrames"]

print("FPS :", fps)
print("전체 프레임 :", total_frames)
# 셔틀콕 좌표 저장
shuttle_positions = {}

with open(csv_path, "r", encoding="utf-8-sig") as f:

    reader = csv.DictReader(f)

    for row in reader:

        index = int(row["Frame"])

        if int(row["Visibility"]) == 1:

            shuttle_positions[index] = {
                "x": int(row["X"]),
                "y": int(row["Y"])
            }

print("셔틀콕 좌표 개수 :", len(shuttle_positions))
raw_positions = shuttle_positions
if config["mode"] == "doubles" and height > width:
    from portrait_motion import refine
    shuttle_positions = refine(raw_positions, config, tracking_data)
# 셔틀콕 분석 결과
shuttle_data = {
    "videoName": video_name,
    "fps": fps,
    "width": width,
    "height": height,
    "totalFrames": total_frames,
    "frames": []
}

# 선수 영상 기준으로 프레임 동기화
for frame in tracking_data["frames"]:

    index = frame["frameIndex"]

    position = shuttle_positions.get(index)

    frame_data = {
        "frameIndex": index,
        "timeMs": frame["timeMs"],
        "visible": position is not None,
        "x": position["x"] if position else None,
        "y": position["y"] if position else None
    }

    if position and "source" in position:
        frame_data["source"] = position["source"]
    if index in raw_positions and (not position or position.get("source") == "motion"):
        frame_data["rawX"] = raw_positions[index]["x"]
        frame_data["rawY"] = raw_positions[index]["y"]
        frame_data["rejection"] = "static_or_unsupported"
    shuttle_data["frames"].append(frame_data)
if height > width and config["mode"] == "doubles":
    shuttle_data["motionRecovered"] = sum(p.get("source") == "motion" for p in shuttle_positions.values())
    # 셔틀콕 JSON 저장
if config["mode"] == "doubles":
    from court_shuttle_filter import filter_court
    with (result_dir / "tracking.json").open(encoding="utf-8") as source:
        poses = json.load(source)
    shuttle_data["courtFilter"] = filter_court(shuttle_data, poses, config["result_dir"])
    print(shuttle_data["courtFilter"])
    if shuttle_data["courtFilter"]["status"] == "filtered":
        from shuttle_motion import recover
        shuttle_data["motionRecovered"] = recover(
            shuttle_data, config["video_path"], config["start"])
        print("Motion recovered",shuttle_data["motionRecovered"])

with open(shuttle_path, "w", encoding="utf-8") as f:

    json.dump(
        shuttle_data,
        f,
        ensure_ascii=False,
        indent=4,
        allow_nan=False
    )

print("===========================")
print("셔틀콕 분석 데이터 저장 완료")
print("저장 위치 :", shuttle_path)
# 기존 선수 분석 영상
analysis_path = result_dir / "analysis.mp4"

# 최종 통합 영상
final_path = result_dir / "final.mp4"

# 기존 분석 영상 불러오기
cap = cv2.VideoCapture(str(analysis_path))

if not cap.isOpened():
    raise RuntimeError("분석 영상을 열 수 없습니다.")

# 영상 저장 설정
fourcc = cv2.VideoWriter_fourcc(*"mp4v")

out = cv2.VideoWriter(
    str(final_path),
    fourcc,
    fps,
    (width, height)
)

if not out.isOpened():
    cap.release()
    raise RuntimeError("통합 영상을 생성할 수 없습니다.")

# 최근 셔틀콕 좌표 10개 저장
trajectory = deque(maxlen=10)

frame_index = 0

print("통합 영상 생성 시작")
while True:

    ret, frame = cap.read()

    if not ret:
        break

    if frame_index >= len(shuttle_data["frames"]):
        break

    # 현재 프레임 셔틀콕 정보
    shuttle = shuttle_data["frames"][frame_index]

    if shuttle["visible"]:

        x = shuttle["x"]
        y = shuttle["y"]

        # 현재 위치 추가
        trajectory.append((x, y))

        # 이동 궤적 표시
        for i, point in enumerate(trajectory):

            radius = 1 + i // 3

            brightness = 80 + i * 19

            cv2.circle(
                frame,
                point,
                radius,
                (0, brightness, 255),
                -1,
                cv2.LINE_AA
            )

        # 현재 셔틀콕 위치 표시
        cv2.circle(
            frame,
            (x, y),
            12,
            (255, 255, 0) if shuttle.get("source") == "motion" else (0, 255, 255),
            2,
            cv2.LINE_AA
        )

    else:

        # 셔틀콕 미인식 시 궤적 초기화
        trajectory.clear()

    # 영상 저장
    out.write(frame)

    frame_index += 1

    if frame_index % 30 == 0:
        print(f"통합 진행 : {frame_index}/{total_frames}")
cap.release()
out.release()

if frame_index != total_frames:
    raise RuntimeError("통합 영상 프레임 수가 일치하지 않습니다.")

print("===========================")
print("통합 영상 생성 완료")
print("저장 위치 :", final_path)
