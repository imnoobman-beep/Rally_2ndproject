import cv2
import numpy as np
import json
from analysis_config import get_config
from ultralytics import YOLO

# 공통 설정 불러오기
config = get_config()

# 원본 영상 정보
video_path = config["video_path"]
video_name = config["video_name"]

# 결과 저장 폴더
result_dir = config["result_dir"]

# AI 모델 경로
model_path = config["base_dir"] / "yolo11n-pose.pt"

# 선수 자세 인식 모델
model = YOLO(str(model_path))

# 수동 코트 보정 우선 적용
manual_path = result_dir / "court_manual.npz"

if manual_path.is_file():

    court_path = manual_path

    print("수동 보정 코트 적용")

else:

    court_path = result_dir / "court.npz"

    print("자동 인식 코트 적용")

# 선수 분석 영상 저장 경로
output_path = config["tracking_dir"] / "analysis.mp4"

# 선수 트래킹 데이터 저장 경로
tracking_path = config["tracking_dir"] / "tracking.json"

# 코트 분석 결과 존재 확인
if not court_path.exists():
    raise RuntimeError("코트 분석 결과가 없습니다.")

# 코트 분석 결과 불러오기
with np.load(court_path) as court_data:

    # 영상 좌표 → 실제 코트 좌표
    H_inverse = court_data["H_inverse"]

    # 코트 분석 당시 영상 크기
    court_width = int(court_data["width"])
    court_height = int(court_data["height"])

# 실제 배드민턴 코트 크기(m)
COURT_WIDTH = 6.10
COURT_HEIGHT = 13.40
NET_Y = 6.70

print("코트 좌표 불러오기 완료")
# 영상 좌표를 실제 코트 좌표로 변환
def convert_to_court(x, y):

    # OpenCV 좌표 형식으로 변환
    point = np.float32([[[x, y]]])

    # 원근 변환
    converted = cv2.perspectiveTransform(
        point,
        H_inverse
    )

    # 실제 코트 좌표 추출
    court_x = float(converted[0][0][0])
    court_y = float(converted[0][0][1])

    return court_x, court_y
# 선수 발 위치 계산
def get_foot_position(person, box):

    # 왼쪽 발목
    left_ankle = person[15]

    # 오른쪽 발목
    right_ankle = person[16]

    # 발목 인식 신뢰도 기준
    threshold = 0.5

    # 양쪽 발목이 모두 인식된 경우
    if (left_ankle[2] >= threshold
            and right_ankle[2] >= threshold):

        foot_x = (left_ankle[0] + right_ankle[0]) / 2
        foot_y = max(left_ankle[1], right_ankle[1])

    # 발목 인식이 불안정한 경우
    else:

        foot_x = (box[0] + box[2]) / 2
        foot_y = box[3]

    return float(foot_x), float(foot_y)
# 관절 정보 추출
def get_joint(person, index):

    x, y, confidence = person[index]

    return {
        "x": round(float(x), 2),
        "y": round(float(y), 2),
        "confidence": round(float(confidence), 3)
    }
# 코트별 선수 색상
near_color = (255, 220, 0)   # 가까운 선수
far_color = (0, 140, 255)    # 먼 선수

# 최대 보간 프레임
max_gap = 10

# 관절 연결 정보
skeleton = [
    (5, 6),
    (5, 7),
    (7, 9),
    (6, 8),
    (8, 10),
    (5, 11),
    (6, 12),
    (11, 12),
    (11, 13),
    (13, 15),
    (12, 14),
    (14, 16)
]
cap = cv2.VideoCapture(video_path)

if not cap.isOpened():
    raise RuntimeError("영상을 열 수 없습니다.")

fps = cap.get(cv2.CAP_PROP_FPS)
width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
# 코트 분석 당시 영상 크기와 비교
if width != court_width or height != court_height:

    cap.release()

    raise RuntimeError("코트 분석 영상 크기가 일치하지 않습니다.")

print("원본 FPS :", fps)
print("영상 가로 :", width)
print("영상 세로 :", height)
print("전체 프레임 :", total_frames)

# 선수별 분석 데이터 저장
player_data = {}

frame_index = 0
print("1단계 : 영상 분석 시작")

if config["start"]:
    if not cap.set(cv2.CAP_PROP_POS_FRAMES, config["start"]):
        raise RuntimeError("영상 시작 위치를 설정하지 못했습니다.")

while not config["limit"] or frame_index < config["limit"]:

    ret, frame = cap.read()

    if not ret:
        break

    results = model.track(
        frame,
        persist=True,
        tracker="bytetrack.yaml",
        device="cpu",
        imgsz=1280,
        conf=0.15,
        verbose=False
    )

    result = results[0]

    if result.keypoints is not None and result.boxes.id is not None:

        keypoints = result.keypoints.data.cpu().numpy()
        boxes = result.boxes.xyxy.cpu().numpy()
        ids = result.boxes.id.int().cpu().tolist()

        for player_id, person, box in zip(ids, keypoints, boxes):

            if player_id not in player_data:
                player_data[player_id] = {}

            player_data[player_id][frame_index] = {
                "person": person.copy(),
                "box": box.copy()
            }

    frame_index += 1

    if frame_index % 30 == 0:
        print(f"분석 진행 : {frame_index}/{total_frames}")

cap.release()

print("1단계 : 영상 분석 완료")
if frame_index == 0:
    raise RuntimeError("지정한 구간에 프레임이 없습니다.")
print("감지된 추적 ID :", list(player_data.keys()))
print("2단계 : 좌표 보간 시작")

interpolation_count = 0

for player_id, frames in player_data.items():

    frame_numbers = sorted(frames.keys())

    for i in range(len(frame_numbers) - 1):

        start = frame_numbers[i]
        end = frame_numbers[i + 1]

        gap = end - start - 1

        if 0 < gap <= max_gap:

            start_data = frames[start]
            end_data = frames[end]

            for j in range(1, gap + 1):

                ratio = j / (gap + 1)

                # 선수 박스 좌표 보간
                box = (
                    start_data["box"] * (1 - ratio)
                    + end_data["box"] * ratio
                )

                # 관절 좌표 보간
                person = (
                    start_data["person"] * (1 - ratio)
                    + end_data["person"] * ratio
                )

                # 양쪽 프레임에서 확인된 관절만 사용
                person[:, 2] = np.minimum(
                    start_data["person"][:, 2],
                    end_data["person"][:, 2]
                )

                frames[start + j] = {
                    "person": person,
                    "box": box,
                    "poseInterpolated": True
                }

                interpolation_count += 1

print("보간된 데이터 수 :", interpolation_count)
print("2단계 : 좌표 보간 완료")
# 선수별 실제 코트 좌표 계산
print("선수 코트 좌표 변환 시작")

for player_id, frames in player_data.items():

    for frame_number, data in frames.items():

        person = data["person"]
        box = data["box"]

        # 영상 속 발 위치
        foot_x, foot_y = get_foot_position(person, box)

        # 실제 코트 좌표로 변환
        court_x, court_y = convert_to_court(
            foot_x,
            foot_y
        )

        # 영상 좌표 저장
        data["foot_x"] = foot_x
        data["foot_y"] = foot_y

        # 실제 코트 좌표 저장
        data["court_x"] = court_x
        data["court_y"] = court_y

print("선수 코트 좌표 변환 완료")
# 선수별 코트 위치 저장
player_side = {}

for player_id, frames in player_data.items():

    court_positions = []

    for data in frames.values():

        court_positions.append(data["court_y"])

    # 선수의 전체 Y좌표 중앙값
    median_y = np.median(court_positions)

    # 실제 네트 위치 기준으로 선수 구분
    if median_y > NET_Y:
        player_side[player_id] = "near"
    else:
        player_side[player_id] = "far"

    print(
        f"ID {player_id} : "
        f"{player_side[player_id]} "
        f"Y좌표 : {median_y:.2f}m"
    )
    # FPS 유효성 확인
if not np.isfinite(fps) or fps <= 0:
    raise RuntimeError("영상 FPS가 올바르지 않습니다.")

if config["mode"] == "doubles":
    from doubles_ids import assign_slots
    player_data = assign_slots(player_data, player_side, fps)
<<<<<<< HEAD
    from far_recovery import recover
    recovered = recover(player_data, config, H_inverse, width, height, fps,
                        frame_index, get_foot_position, convert_to_court, model_path)
    print("상대편 확대 검출 추가 :", recovered)
=======
>>>>>>> branch 'main' of https://github.com/imnoobman-beep/Rally_2dproject.git
    player_side = {1: "near", 2: "near", 3: "far", 4: "far"}

# 선수 트래킹 데이터
tracking_data = {
    "videoName": video_name,
    "mode": config["mode"],
    "startFrame": config["start"],
    "fps": fps,
    "width": width,
    "height": height,
    "totalFrames": 0,

    "court": {
        "width": COURT_WIDTH,
        "height": COURT_HEIGHT,
        "netY": NET_Y
    },

    "frames": []
}
print("3단계 : 결과 영상 생성 시작")

cap = cv2.VideoCapture(video_path)

if not cap.isOpened():
    raise RuntimeError("원본 영상을 다시 열 수 없습니다.")

fourcc = cv2.VideoWriter_fourcc(*"mp4v")

out = cv2.VideoWriter(
    str(output_path),
    fourcc,
    fps,
    (width, height)
)

if not out.isOpened():
    cap.release()
    raise RuntimeError("결과 영상을 생성할 수 없습니다.")

frame_index = 0

if config["start"]:
    if not cap.set(cv2.CAP_PROP_POS_FRAMES, config["start"]):
        raise RuntimeError("영상 시작 위치를 설정하지 못했습니다.")

while not config["limit"] or frame_index < config["limit"]:

    ret, frame = cap.read()

    if not ret:
        break

    annotated_frame = frame.copy()
    # 현재 프레임 데이터
    frame_data = {
        "frameIndex": frame_index,
        "timeMs": round(frame_index / fps * 1000),
        "players": []
    }

    for player_id, frames in player_data.items():

        if frame_index in frames:

            person = frames[frame_index]["person"]
            box = frames[frame_index]["box"]
            # 코트 위치에 따라 색상 고정
            if player_side[player_id] == "near":
                color = near_color
            else:
                color = far_color

            x1, y1, x2, y2 = map(int, box)

            # 현재 프레임 선수 데이터
            data = frames[frame_index]

            # 발목 기반 영상 좌표
            center_x = int(data["foot_x"])
            center_y = int(data["foot_y"])
            if config["mode"] == "doubles":
                cv2.putText(annotated_frame, f"ID {player_id}", (x1, max(25, y1 - 8)),
                            cv2.FONT_HERSHEY_SIMPLEX, 0.8, color, 2)

            # 실제 코트 좌표
            court_x = data["court_x"]
            court_y = data["court_y"]
                        # 정상적인 좌표만 저장
            if np.isfinite([court_x, court_y]).all():

                player_info = {
                    "playerId": int(player_id),
                    "side": player_side[player_id],
                    "courtX": round(court_x, 3),
                    "courtY": round(court_y, 3),
                    "footX": round(data["foot_x"], 2),
                    "footY": round(data["foot_y"], 2),

                    # 선수 인식 박스 높이
                    "boxHeight": float(y2 - y1),

                    # 관절 보간 여부
                    "poseInterpolated": data.get(
                        "poseInterpolated", False
                    ),

                    # 상체 관절 정보
                    "joints": {
                        "leftShoulder": get_joint(person, 5),
                        "rightShoulder": get_joint(person, 6),
                        "leftElbow": get_joint(person, 7),
                        "rightElbow": get_joint(person, 8),
                        "leftWrist": get_joint(person, 9),
                        "rightWrist": get_joint(person, 10)
                    }
                }

                if config["mode"] == "doubles":
                    player_info["trackerId"] = data["trackerId"]
<<<<<<< HEAD
                    if data.get("farCrop"):
                        player_info["farCrop"] = True
=======
>>>>>>> branch 'main' of https://github.com/imnoobman-beep/Rally_2dproject.git
                # 현재 프레임에 선수 정보 추가
                frame_data["players"].append(player_info)

            # 타원 크기
            ellipse_width = max(15, int((x2 - x1) * 0.45))
            ellipse_height = max(5, ellipse_width // 4)

            # 발밑 타원
            cv2.ellipse(
                annotated_frame,
                (center_x, center_y),
                (ellipse_width, ellipse_height),
                0, 0, 360,
                color,
                2,
                cv2.LINE_AA
            )
                        # 실제 코트 좌표 문자열
            text = f"({court_x:.2f}, {court_y:.2f})m"

            # 글자 크기 계산
            text_size = cv2.getTextSize(
                text,
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                1
            )[0]

            # 선수 발밑 중앙에 표시
            text_x = center_x - text_size[0] // 2
            text_y = center_y + ellipse_height + 22

            # 검은색 테두리
            cv2.putText(
                annotated_frame,
                text,
                (text_x, text_y),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                (0, 0, 0),
                3,
                cv2.LINE_AA
            )

            # 좌표 표시
            cv2.putText(
                annotated_frame,
                text,
                (text_x, text_y),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                color,
                1,
                cv2.LINE_AA
            )

            # 뼈대 표시
            for start, end in skeleton:

                if person[start][2] > 0.35 and person[end][2] > 0.35:

                    point1 = tuple(map(int, person[start][:2]))
                    point2 = tuple(map(int, person[end][:2]))

                    cv2.line(
                        annotated_frame,
                        point1,
                        point2,
                        color,
                        2,
                        cv2.LINE_AA
                    )

            # 관절 표시
            for x, y, confidence in person[5:]:

                if confidence > 0.35:

                    cv2.circle(
                        annotated_frame,
                        (int(x), int(y)),
                        3,
                        (255, 255, 255),
                        -1,
                        cv2.LINE_AA
                    )
    # 전체 트래킹 데이터에 현재 프레임 추가
    tracking_data["frames"].append(frame_data)

    # 결과 영상에 프레임 저장
    out.write(annotated_frame)

    frame_index += 1

    if frame_index % 30 == 0:
        print(f"저장 진행 : {frame_index}/{total_frames}")

cap.release()
out.release()

print("영상 생성 완료")
print("저장 위치 :", output_path)
# 실제 처리한 전체 프레임 수
tracking_data["totalFrames"] = len(tracking_data["frames"])

# JSON 파일 저장
with open(tracking_path, "w", encoding="utf-8") as f:

    json.dump(
        tracking_data,
        f,
        ensure_ascii=False,
        indent=4,
        allow_nan=False
    )

print("선수 트래킹 데이터 저장 완료")
print("저장 위치 :", tracking_path)
