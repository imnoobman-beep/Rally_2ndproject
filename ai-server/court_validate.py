import cv2
import numpy as np
import csv
import time
from ultralytics import YOLO
from pathlib import Path

#OpenDV코트 인식
def detect_cv(video_path):
    cap = cv2.VideoCapture(video_path)

    if not cap.isOpened():
        raise RuntimeError("영상을 열 수 없습니다.")

    # 프레임 저장 리스트
    frames = []
    # 20프레임 간격으로 영상 수집
    for i in range(301):

        ret, frame = cap.read()

        if not ret:
            break

        if i % 20 == 0:
            frames.append(frame)

    cap.release()

    if not frames:
        raise RuntimeError("프레임을 읽을 수 없습니다.")

    # 중앙값을 이용한 배경 생성
    court = np.median(frames, axis=0).astype(np.uint8)
    # HSV 색상 공간으로 변환
    hsv = cv2.cvtColor(court, cv2.COLOR_BGR2HSV)

    # 녹색 코트 영역 검출
    green = cv2.inRange(
        hsv,
        (30, 35, 45),
        (90, 255, 255)
    )

    # 코트 내부의 작은 빈 공간 채우기
    kernel = np.ones((21, 21), np.uint8)

    green = cv2.morphologyEx(
        green,
        cv2.MORPH_CLOSE,
        kernel
    )
    # 흰색 영역 검출
    white = cv2.inRange(
        hsv,
        (0, 0, 185),
        (179, 46, 255)
    )

    # 코트 영역 내부의 흰색만 추출
    mask = cv2.bitwise_and(white, green)

    # 윤곽선 검출
    edges = cv2.Canny(mask, 50, 150)
    # 허프 변환을 이용한 직선 검출
    lines = cv2.HoughLinesP(
        edges,
        1,
        np.pi / 180,
        32,
        minLineLength=75,
        maxLineGap=18
    )
    # 영상 크기
    height, width = court.shape[:2]

    # 가로선, 세로선 저장
    horizontal_lines = []
    vertical_lines = []

    if lines is not None:

        for x1, y1, x2, y2 in lines.reshape(-1, 4):

            dx = abs(x2 - x1)
            dy = abs(y2 - y1)

            # 가로선 분류
            if dy <= dx * 0.15:

                horizontal_lines.append(
                    (x1, y1, x2, y2)
                )

            # 화면 경계에 붙은 세로선 제외
            elif dx > 8 or min(x1, width - x1) > 15:

                vertical_lines.append(
                    (x1, y1, x2, y2)
                )
    # 병합된 가로선 저장
    merged_horizontal = []

    while horizontal_lines:

        # 가장 위쪽 가로선 찾기
        y = min(
            (line[1] + line[3]) / 2
            for line in horizontal_lines
        )

        # 비슷한 높이의 직선끼리 분류
        group = [
            line for line in horizontal_lines
            if (line[1] + line[3]) / 2 <= y + 12
        ]

        # 분류한 직선 제외
        horizontal_lines = [
            line for line in horizontal_lines
            if (line[1] + line[3]) / 2 > y + 12
        ]

        # 가장 왼쪽과 오른쪽 좌표
        left = min(line[0] for line in group)
        right = max(line[2] for line in group)

        # 짧은 광고 및 로고 제거
        if right - left > width * 0.445:

            merged_horizontal.append(
                (left, int(y + 5), right, int(y + 5))
            )
            # 가로선 표시 (빨간색)
    for x1, y1, x2, y2 in merged_horizontal:

        cv2.line(
            court,
            (x1, y1),
            (x2, y2),
            (0, 0, 255),
            2
        )

    # 사이드라인 그룹 저장
    groups = []

    if not merged_horizontal:
        raise RuntimeError("가로선을 찾지 못했습니다.")

    # 기준 가로선
    ref_y = merged_horizontal[0][1]

    for x1, y1, x2, y2 in vertical_lines:

        # 기울기 계산
        slope = (x2 - x1) / (y2 - y1)

        # 중앙선 후보 제외
        if abs(slope) < 0.2:
            continue

        # 기준 높이에서 X좌표 계산
        ref_x = x1 + slope * (ref_y - y1)

        # 가까운 직선끼리 그룹화
        for anchor, points in groups:

            if abs(ref_x - anchor) < width * 0.025:
                break

        else:
            points = []
            groups.append((ref_x, points))

        points.extend([
            (x1, y1),
            (x2, y2)
        ])
        # 병합된 사이드라인 저장
    merged_vertical = []

    for anchor, points in sorted(groups):

        xs, ys = np.array(points).T

        # 직선 방정식 계산
        a, b = np.polyfit(ys, xs, 1)

        merged_vertical.append((a, b))

    print("병합된 가로선 :", len(merged_horizontal))
    print("병합된 사이드라인 :", len(merged_vertical))
    # 사이드라인 표시
    for a, b in merged_vertical:

        start_y = min(line[1] for line in vertical_lines)
        end_y = merged_horizontal[-1][1]

        start_x = int(a * start_y + b)
        end_x = int(a * end_y + b)

        cv2.line(
            court,
            (start_x, start_y),
            (end_x, end_y),
            (255, 0, 0),
            2,
            cv2.LINE_AA
        )
        # 교차점 저장
    intersections = []

    for x1, y1, x2, y2 in merged_horizontal:

        for a, b in merged_vertical:

            # 교차점 좌표 계산
            x = round(a * y1 + b)
            y = y1

            intersections.append((x, y))

            # 화면 내부의 교차점 표시
            if 0 <= x < width and 0 <= y < height:

                cv2.circle(
                    court,
                    (x, y),
                    8,
                    (0, 255, 255),
                    -1,
                    cv2.LINE_AA
                )

            print(f"교차점 : ({x}, {y})")
    # 코트 선 개수 확인
    if len(merged_horizontal) != 4 or len(merged_vertical) != 4:
        raise RuntimeError("코트 기준선을 확인해주세요.")

    # 교차점 배열 변환
    points = np.float32(intersections).reshape(4, 4, 2)

    # 영상 속 기준점 4개
    src_points = np.float32([
        points[0][0],
        points[0][3],
        points[1][0],
        points[1][3]
    ])

    # 실제 코트 좌표 (미터 단위)
    dst_points = np.float32([
        [0, 4.72],
        [6.1, 4.72],
        [0, 8.68],
        [6.1, 8.68]
    ])

    # 원근 변환 행렬 생성
    H = cv2.getPerspectiveTransform(
        src_points,
        dst_points
    )
    return np.linalg.inv(H)
# 코트 선 일치도 계산
def line_score(matrix, distance_map, all_lines):

    if matrix is None or not np.isfinite(matrix).all():
        return 0.0

    height, width = distance_map.shape

    scores = []

    for start, end in all_lines:

        # 각 직선을 100개의 점으로 분할
        pts = np.linspace(
            start,
            end,
            100,
            dtype=np.float32
        )

        # 영상 좌표로 변환
        xy = cv2.perspectiveTransform(
            pts[None],
            matrix
        )[0]

        x, y = np.rint(xy).astype(int).T

        # 화면 내부 좌표 확인
        visible = (
            (x >= 0) &
            (x < width) &
            (y >= 0) &
            (y < height)
        )

        # 화면 안에 20개 이상의 점이 존재할 때 검사
        if visible.sum() >= 20:

            distances = distance_map[
                y[visible],
                x[visible]
            ]

            # 실제 흰색 선과 일치하는 비율
            scores.append(
                np.mean(distances <= 5)
            )

    return 100 * sum(scores) / len(all_lines)
# 배드민턴 코트 전용 AI 모델
model = YOLO("court_v3.pt")

# 검증 데이터셋 경로
dataset_dir = Path("C:/rally/dataset")

# 검증 결과 저장 경로
output_dir = Path("C:/rally/validation_v3")

# 성공 및 실패 폴더 생성
success_dir = output_dir / "success"
failed_dir = output_dir / "failed"

success_dir.mkdir(parents=True, exist_ok=True)
failed_dir.mkdir(parents=True, exist_ok=True)

# 전체 영상 검색
videos = sorted(dataset_dir.rglob("*.mp4"))

print("전체 영상 개수 :", len(videos))

# 검증 결과 저장 리스트
validation_results = []

# 전체 검증 시작 시간
start_time = time.time()
def validate_video(video_path):
    cap = cv2.VideoCapture(video_path)

    ret, frame = cap.read()

    cap.release()

    if not ret:
        raise RuntimeError("영상을 읽을 수 없습니다.")

    # AI 코트 인식
    results = model(
        frame,
        device="cpu",
        imgsz=640,
        conf=0.25,
        verbose=False
    )

    result = results[0]
    # HSV 색상 변환
    # 흑백 이미지 변환
    gray = cv2.cvtColor(
        frame,
        cv2.COLOR_BGR2GRAY
    )

    # 주변 밝기 비교용 커널
    kernel = np.ones((13, 13), np.uint8)

    # Top Hat 변환
    tophat = cv2.morphologyEx(
        gray,
        cv2.MORPH_TOPHAT,
        kernel
    )

    # 주변보다 밝은 영역 추출
    white_mask = cv2.inRange(
        tophat,
        23,
        255
    )

    # 가장 가까운 흰색 픽셀까지 거리 계산
    distance_map = cv2.distanceTransform(
        255 - white_mask,
        cv2.DIST_L2,
        5
    )

    # 허용 거리
    max_distance = 5

    # 영상 크기
    height, width = frame.shape[:2]

    # 화면 경계 범위
    margin_x = width * 0.05
    margin_y = height * 0.05

    # 유효 기준점 저장
    valid_points = {}

    # 코트 검출 확인
    if len(result.boxes) > 0 and result.keypoints is not None:

        keypoints = result.keypoints.data[0].cpu().numpy()

        for index, (x, y, confidence) in enumerate(keypoints):

            # 신뢰도 검사
            if confidence < 0.5:
                continue

            # 화면 경계 검사
            if not (margin_x < x < width - margin_x):
                continue

            if not (margin_y < y < height - margin_y):
                continue

            x = round(float(x))
            y = round(float(y))

            # 흰색 선까지 거리 확인
            distance = distance_map[y, x]

            if distance <= max_distance:

                # 유효 기준점
                valid_points[index] = (x, y)

                color = (0, 255, 0)

            else:

                # 의심 기준점
                color = (0, 0, 255)

            # 기준점 표시
            cv2.circle(
                frame,
                (x, y),
                6,
                color,
                -1
            )

            # 번호 표시
            cv2.putText(
                frame,
                str(index),
                (x + 5, y - 5),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.5,
                color,
                2
            )

            print(f"{index}번 : {distance:.1f}px")

    else:
        print("코트를 인식하지 못했습니다.")

    print("유효 기준점 수 :", len(valid_points))
    print("유효 기준점 번호 :", list(valid_points.keys()))
    # V3 코트 실제 좌표
    court_points = {

        # 상대편 끝선
        0: (0, 0),
        1: (0.46, 0),
        2: (3.05, 0),
        3: (5.64, 0),
        4: (6.10, 0),

        # 상대편 복식 롱서비스라인
        5: (6.10, 0.76),
        6: (5.64, 0.76),
        7: (3.05, 0.76),
        8: (0.46, 0.76),
        9: (0, 0.76),

        # 상대편 숏서비스라인
        10: (0, 4.72),
        11: (0.46, 4.72),
        12: (3.05, 4.72),
        13: (5.64, 4.72),
        14: (6.10, 4.72),

        # 우리편 숏서비스라인
        15: (6.10, 8.68),
        16: (5.64, 8.68),
        17: (3.05, 8.68),
        18: (0.46, 8.68),
        19: (0, 8.68),

        # 우리편 복식 롱서비스라인
        20: (0, 12.64),
        21: (0.46, 12.64),
        22: (3.05, 12.64),
        23: (5.64, 12.64),
        24: (6.10, 12.64),

        # 우리편 끝선
        25: (6.10, 13.40),
        26: (5.64, 13.40),
        27: (3.05, 13.40),
        28: (0.46, 13.40),
        29: (0, 13.40)
    }
    # 영상 좌표
    image_points = []

    # 실제 코트 좌표
    real_points = []

    # 사용된 기준점 번호
    point_ids = []

    for index, point in valid_points.items():

        if index in court_points:

            image_points.append(point)

            real_points.append(court_points[index])

            point_ids.append(index)

    # NumPy 배열 변환
    image_points = np.float32(image_points)
    real_points = np.float32(real_points)

    print("변환에 사용할 기준점 :", point_ids)
    H = None

    if len(real_points) >= 4:

        H, mask = cv2.findHomography(
            real_points,
            image_points,
            cv2.RANSAC,
            12.0
        )

        if H is not None:

            print("원근 변환 성공")

            valid_count = int(mask.sum())

            print("RANSAC 통과 개수 :", valid_count)

            for i, index in enumerate(point_ids):

                x, y = valid_points[index]

                if mask[i][0] == 1:

                    color = (0, 255, 0)

                    print(f"{index}번 : 정상 후보")

                else:

                    color = (0, 0, 255)

                    print(f"{index}번 : 이상치")

                cv2.circle(
                    frame,
                    (x, y),
                    10,
                    color,
                    2
                )

        else:
            print("원근 변환 실패")

    else:
        print("기준점 부족")
    # AI 변환 행렬 저장
    H_ai = H
    # OpenCV 코트 인식 실행
    try:

        H_cv = detect_cv(video_path)

        print("OpenCV 코트 검출 성공")

    except (RuntimeError, cv2.error, np.linalg.LinAlgError) as e:

        print("OpenCV 코트 검출 실패 :", e)

        H_cv = None
        # 코트 외곽선
    corners = np.float32([
        [0, 0],
        [6.1, 0],
        [6.1, 13.4],
        [0, 13.4]
    ]).reshape(-1, 1, 2)

    # 코트 내부 선
    court_lines = [
        [(0.46, 0), (0.46, 13.4)],
        [(5.64, 0), (5.64, 13.4)],

        [(0, 0.76), (6.1, 0.76)],
        [(0, 12.64), (6.1, 12.64)],

        [(0, 4.72), (6.1, 4.72)],
        [(0, 8.68), (6.1, 8.68)],

        [(3.05, 0), (3.05, 4.72)],
        [(3.05, 8.68), (3.05, 13.4)]
    ]

    # 외곽선과 내부 선 통합
    outer = corners.reshape(4, 2)

    all_lines = court_lines + list(
        zip(outer, np.roll(outer, -1, axis=0))
    )
    # 각각의 코트 일치도 계산
    ai_score = line_score(
        H_ai, distance_map, all_lines
    )

    cv_score = line_score(
        H_cv, distance_map, all_lines
    )

    print("------------------------")
    print(f"AI 점수 : {ai_score:.2f}")
    print(f"OpenCV 점수 : {cv_score:.2f}")
    print("------------------------")

    # 최소 허용 점수
    min_score = 60

    # 최적의 변환 행렬 선택
    if max(ai_score, cv_score) < min_score:

        H = None
        method = "FAILED"

    elif ai_score >= cv_score:

        H = H_ai
        method = "AI"

    else:

        H = H_cv
        method = "OpenCV"

    print("최종 선택 :", method)
    # 최종 코트 표시
    if H is not None:

        for start, end in all_lines:

            points = np.float32([
                start, end
            ]).reshape(-1, 1, 2)

            converted = cv2.perspectiveTransform(
                points,
                H
            )

            pt1 = tuple(np.int32(converted[0][0]))
            pt2 = tuple(np.int32(converted[1][0]))

            cv2.line(
                frame,
                pt1,
                pt2,
                (255, 255, 0),
                3,
                cv2.LINE_AA
            )

    else:
        print("코트 인식 신뢰도 부족")

    # 선택 결과 화면 표시
    cv2.putText(
        frame,
        f"METHOD : {method}",
        (20, 50),
        cv2.FONT_HERSHEY_SIMPLEX,
        1,
        (0, 255, 0),
        2
    )
    # 검증 결과 반환
    return frame, ai_score, cv_score, method

# 전체 영상 반복 검증
for index, video in enumerate(videos, start=1):

    print("------------------------------")
    print(f"진행 상황 : {index}/{len(videos)}")
    print("현재 영상 :", video.name)

    try:
        # 코트 인식 실행
        frame, ai_score, cv_score, method = validate_video(
            str(video)
        )

        # 저장 파일명 생성
        file_name = f"{index:03d}_{video.stem}.jpg"

        # 성공 및 실패 분류
        if method == "FAILED":
            save_path = failed_dir / file_name
        else:
            save_path = success_dir / file_name

        # 결과 이미지 저장
        if not cv2.imwrite(str(save_path), frame):
            raise RuntimeError("이미지 저장 실패")

        # 검증 결과 기록
        validation_results.append([
            index,
            str(video.relative_to(dataset_dir)),
            round(ai_score, 2),
            round(cv_score, 2),
            method,
            ""
        ])

    except Exception as e:

        print("처리 오류 :", e)

        validation_results.append([
            index,
            str(video.relative_to(dataset_dir)),
            "",
            "",
            "ERROR",
            str(e)
        ])
        # CSV 저장 경로
csv_path = output_dir / "validation_result.csv"

# 검증 결과 CSV 저장
with open(csv_path, "w", newline="", encoding="utf-8-sig") as f:

    writer = csv.writer(f)

    # 열 제목
    writer.writerow([
        "번호",
        "영상 경로",
        "AI 점수",
        "OpenCV 점수",
        "선택 방식",
        "오류 내용"
    ])

    # 전체 검증 결과 저장
    writer.writerows(validation_results)
    # 전체 영상 개수
total = len(validation_results)

# 방식별 개수 계산
ai_count = 0
cv_count = 0
failed_count = 0
error_count = 0

for row in validation_results:

    method = row[4]

    if method == "AI":
        ai_count += 1

    elif method == "OpenCV":
        cv_count += 1

    elif method == "FAILED":
        failed_count += 1

    elif method == "ERROR":
        error_count += 1

# 성공 개수
success_count = ai_count + cv_count

# 성공률 계산
success_rate = success_count / total * 100 if total else 0

# 전체 소요 시간
elapsed_time = time.time() - start_time

# 최종 결과 출력
print("================================")
print("전체 코트 검증 완료")
print("================================")
print("전체 영상 :", total)
print("AI 선택 :", ai_count)
print("OpenCV 선택 :", cv_count)
print("인식 성공 :", success_count)
print("인식 실패 :", failed_count)
print("처리 오류 :", error_count)
print(f"성공률 : {success_rate:.2f}%")
print(f"소요 시간 : {elapsed_time / 60:.2f}분")
print("CSV 저장 위치 :", csv_path)
print("================================")

   