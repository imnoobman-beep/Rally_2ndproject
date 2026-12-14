import cv2
import numpy as np

video_path = "C:/rally/upload/20261209_195505.mp4"

cap = cv2.VideoCapture(video_path)

frames = []

cap.set(cv2.CAP_PROP_POS_FRAMES, 300)

for i in range(301):
    ret, image = cap.read()

    if not ret:
        break

    if i % 30 == 0:
        frames.append(image)

cap.release()

if len(frames) == 0:
    raise RuntimeError("영상을 읽을 수 없습니다.")

frame = np.median(frames, axis=0).astype(np.uint8)

print("사용 프레임 수 :", len(frames))

# 흑백 변환
gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)

height, width = frame.shape[:2]

# 최초 경계선 검출
blur = cv2.GaussianBlur(gray, (5, 5), 0)
edges = cv2.Canny(blur, 30, 90)

# 주변 경계선 밀도 계산
density = cv2.blur(edges, (41, 41))

# 미세한 바닥 무늬 제거
gray = cv2.medianBlur(gray, 3)

# 경계선 재검출
blur = cv2.GaussianBlur(gray, (5, 5), 0)
edges = cv2.Canny(blur, 30, 90)

# 주변 밝기 차이 계산
kernel = np.ones((7, 7), np.uint8)

contrast = cv2.morphologyEx(
    gray,
    cv2.MORPH_GRADIENT,
    kernel
)

# 밀도가 높은 영역 제거
edges[density > 35] = 0

# 밝기 차이가 작은 영역 제거
edges[contrast < 32] = 0

# 화면 상단 제거
edges[:height // 2] = 0



# 직선 검출
lines = cv2.HoughLinesP(
    edges,
    1,
    np.pi / 720,
    threshold=80,
    minLineLength=160,
    maxLineGap=25
)

result = frame.copy()

if lines is not None:

    print("검출된 직선 수 :", len(lines))
    segments = lines.reshape(-1, 2, 2).astype(float)

    lengths = np.linalg.norm(
        segments[:, 1] - segments[:, 0],
        axis=1
    )

    kept = []

    # 긴 선부터 검사
    for i in np.argsort(-lengths):

        a, b = segments[i]

        for p, q in kept:

            # 직선 방향 계산
            u = (q - p) / np.linalg.norm(q - p)

            # 수직 방향 계산
            n = np.array([-u[1], u[0]])

            offsets = segments[i] - p

            # 직선 간 거리 검사
            if np.max(np.abs(offsets @ n)) > 5:
                continue

            # 겹치는 길이 계산
            start, end = sorted(offsets @ u)

            overlap = min(
                end, np.linalg.norm(q - p)
            ) - max(start, 0)

            # 70% 이상 겹치면 중복 처리
            if overlap >= lengths[i] * 0.7:
                break

        else:
            kept.append((a, b))

    lines = np.int32(kept)

    print("중복 제거 후 직선 수 :", len(lines))
        # 주변 평균 색상 계산
    background = cv2.blur(frame, (41, 41))

    # 원본과 주변 색상 차이 계산
    diff = cv2.absdiff(frame, background)

    diff = diff.max(axis=2)

    # 주변 픽셀까지 검사
    kernel = np.ones((5, 5), np.uint8)

    diff = cv2.dilate(diff, kernel)

    filtered_lines = []

    for a, b in lines:

        # 직선 위에서 50개 좌표 추출
        x, y = np.linspace(a, b, 50).astype(int).T

        # 색상 차이의 중앙값 계산
        score = np.median(diff[y, x])

        if score >= 60:
            filtered_lines.append((a, b))

    lines = np.int32(filtered_lines)

    print("바닥 무늬 제거 후 직선 수 :", len(lines))

    for x1, y1, x2, y2 in lines.reshape(-1, 4):

        cv2.line(
            result,
            (x1, y1),
            (x2, y2),
            (0, 0, 255),
            4
        )

else:
    print("직선을 찾지 못했습니다.")
# 교차점 검출
points = []

if lines is not None:

    for i, (a, b) in enumerate(lines):

        for c, d in lines[i + 1:]:

            u = b - a
            v = d - c

            matrix = np.column_stack((u, -v))

            # 평행하거나 각도가 비슷한 선 제외
            if abs(np.linalg.det(matrix)) < (
                0.25 * np.linalg.norm(u) * np.linalg.norm(v)
            ):
                continue

            # 두 직선의 교차점 계산
            t, s = np.linalg.solve(matrix, c - a)

            # 선분 범위에서 너무 먼 교차점 제외
            if not (-0.05 <= t <= 1.05 and
                    -0.05 <= s <= 1.05):
                continue

            p = a + t * u

            # 화면 밖 좌표 제외
            if not (0 <= p[0] < width and
                    0 <= p[1] < height):
                continue

            # 중복 교차점 제거
            if all(np.linalg.norm(p - q) > 15 for q in points):
                points.append(p)

print("교차점 수 :", len(points))

# 교차점 시각화
for i, p in enumerate(points):

    x, y = map(int, p)

    cv2.circle(
        result,
        (x, y),
        12,
        (0, 255, 255),
        -1
    )

    cv2.putText(
        result,
        str(i),
        (x + 15, y - 15),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.8,
        (255, 0, 0),
        2
    )
    # 코트 복원 테스트
court_result = frame.copy()

if len(points) == 12:

    selected = [0, 1, 2, 3, 4, 5, 8, 10]

    image_points = np.float32([
        points[i] for i in selected
    ])

    # 실제 코트 좌표 (미터 단위)
    court_points = np.float32([
        [5.64, 4.72],
        [3.05, 4.72],
        [0.46, 0.76],
        [0.46, 0],
        [3.05, 0.76],
        [3.05, 0],
        [6.1, 4.72],
        [0, 0]
    ])

    # 원근 변환 행렬 계산
    H, mask = cv2.findHomography(
        court_points,
        image_points
    )

    def draw_line(start, end, color):

        coords = np.float32([[start, end]])

        transformed = cv2.perspectiveTransform(
            coords, H
        )[0]

        p1 = tuple(np.int32(transformed[0]))
        p2 = tuple(np.int32(transformed[1]))

        cv2.line(court_result, p1, p2, color, 4)

    if H is not None:

        cyan = (255, 255, 0)
        yellow = (0, 255, 255)

        # 단식 및 복식 사이드라인
        for x in [0, 0.46, 5.64, 6.1]:
            draw_line([x, 0], [x, 13.4], cyan)

        # 엔드라인 및 서비스라인
        for y in [0, 0.76, 4.72, 8.68, 12.64, 13.4]:
            draw_line([0, y], [6.1, y], cyan)

        # 중앙선
        draw_line([3.05, 0], [3.05, 4.72], cyan)
        draw_line([3.05, 8.68], [3.05, 13.4], cyan)

        # 네트의 바닥 위치
        draw_line([0, 6.7], [6.1, 6.7], yellow)

cv2.imshow(
    "Court",
    cv2.resize(court_result, (960, 540))
)
cv2.imshow("Original", cv2.resize(frame, (960, 540)))
cv2.imshow("Edges", cv2.resize(edges, (960, 540)))
cv2.imshow("Result", cv2.resize(result, (960, 540)))
cv2.waitKey(0)
cv2.destroyAllWindows()


