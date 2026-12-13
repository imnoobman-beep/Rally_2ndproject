import cv2
import numpy as np
from pathlib import Path
from ultralytics import YOLO

# AI 모델
model = YOLO("court_yolo11n_pose.pt")

# 이미지 및 라벨 경로
image_dir = Path("C:/rally/training/raw_images")
label_dir = Path("C:/rally/training/labels")

# 라벨 폴더 생성
label_dir.mkdir(parents=True, exist_ok=True)

# 이미지 목록
images = sorted(image_dir.glob("*.jpg"))

if not images:
    raise RuntimeError("이미지가 없습니다.")

# 현재 이미지 번호
index = 0

# 선택된 기준점
selected = 0

# 드래그 상태
dragging = False

# 수정 여부
dirty = False

# 기준점 개수
point_count = 30

window_name = "Rally Court Labeler"
# 작업 기록
history = []

# 작업 완료 여부
completed = False

# 설계도 가로 크기
guide_width = 360

# 코트 기준점 번호 배치
court_layout = [
    [0, 1, 2, 3, 4],
    [9, 8, 7, 6, 5],
    [10, 11, 12, 13, 14],
    [19, 18, 17, 16, 15],
    [20, 21, 22, 23, 24],
    [29, 28, 27, 26, 25]
]
def predict_points(image):

    result = model(
        image,
        device="cpu",
        imgsz=640,
        conf=0.25,
        verbose=False
    )[0]

    points = np.zeros((point_count, 3), dtype=float)

    if len(result.boxes) > 0 and result.keypoints is not None:

        points = result.keypoints.data[0].cpu().numpy().copy()

        for i in range(point_count):

            if points[i][2] >= 0.5:
                points[i][2] = 2
            else:
                points[i] = [0, 0, 0]

    return points
def load_image():

    global image, points, original_points
    global completed
    global height, width, selected, dragging, dirty

    image_path = images[index]

    image = cv2.imread(str(image_path))

    if image is None:
        raise RuntimeError("이미지 로드 실패")

    height, width = image.shape[:2]

    original_points = predict_points(image)

    label_path = label_dir / (image_path.stem + ".txt")

    if label_path.exists():

        data = np.loadtxt(label_path).flatten()

        if len(data) != 95:
            raise ValueError("라벨 형식 오류")

        points = data[5:].reshape(point_count, 3)

        points[:, 0] *= width
        points[:, 1] *= height

        print("저장된 라벨 불러오기")

    else:
        points = np.zeros((point_count, 3), dtype=float)

        print("AI 자동 인식 완료")

    selected = 0
    dragging = False
    dirty = False

    print(f"현재 이미지 : {image_path.name}")
    history.clear()
    completed = False
    # 다음 기준점 이동
def next_point():

    global selected, completed

    if selected < point_count - 1:

        selected += 1

    else:

        completed = True

        print("30개 기준점 작업 완료")
        print("S키를 눌러 저장해주세요.")

def mouse_event(event, x, y, flags, param):

    global dirty, completed

    # 설계도 영역 클릭 방지
    if x >= width or y >= height or x < 0 or y < 0:
        return

    if completed:
        return

    if event == cv2.EVENT_LBUTTONDOWN:

        # 이전 상태 저장
        history.append(
            (selected, points.copy(), dirty)
        )

        # 현재 기준점 좌표 저장
        points[selected] = [x, y, 2]

        print(f"{selected}번 저장 : ({x}, {y})")

        dirty = True

        # 다음 번호 이동
        next_point()
def draw_guide():

    # 설계도 배경
    guide = np.full(

        (height, guide_width, 3),
        (35, 35, 35),
        dtype=np.uint8
    )

    # 코트 위치
    left = 40
    right = 320
    top = 80
    bottom = height - 130

    center = (left + right) // 2

    # 코트 바닥
    cv2.rectangle(
        guide,
        (left, top),
        (right, bottom),
        (65, 110, 45),
        -1
    )

    # 가로 좌표
    xs = [
        left,
        left + 30,
        center,
        right - 30,
        right
    ]

    # 세로 좌표
    court_height = bottom - top

    ys = [
        top,
        top + 35,
        top + int(court_height * 0.35),
        top + int(court_height * 0.65),
        bottom - 35,
        bottom
    ]

    white = (255, 255, 255)

    # 세로선
    for x in xs:

        if x == center:

            cv2.line(
                guide, (x, top),
                (x, ys[2]), white, 2
            )

            cv2.line(
                guide, (x, ys[3]),
                (x, bottom), white, 2
            )

        else:

            cv2.line(
                guide, (x, top),
                (x, bottom), white, 2
            )

    # 가로선
    for y in ys:

        cv2.line(
            guide,
            (left, y),
            (right, y),
            white,
            2
        )

    # 네트 표시
    net_y = (top + bottom) // 2

    cv2.line(
        guide,
        (left - 15, net_y),
        (right + 15, net_y),
        (0, 200, 255),
        4
    )

    # 기준점 표시
    for row in range(6):

        for col in range(5):

            number = court_layout[row][col]

            x = xs[col]
            y = ys[row]

            # 현재 선택 번호
            if number == selected and not completed:

                color = (0, 0, 255)

            # 이미 찍은 번호
            elif points[number][2] > 0:

                color = (0, 200, 0)

            # 아직 찍지 않았거나 제외한 번호
            else:

                color = (100, 100, 100)

            cv2.circle(
                guide,
                (x, y),
                13,
                color,
                -1
            )

            cv2.putText(
                guide,
                str(number),
                (x - 9, y + 5),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.42,
                white,
                1,
                cv2.LINE_AA
            )

    # 상단 제목
    cv2.putText(
        guide,
        "COURT GUIDE",
        (75, 40),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.8,
        white,
        2
    )

    # 현재 번호 안내
    if completed:
        message = "COMPLETE - PRESS S"
    else:
        message = f"NEXT POINT : {selected}"

    cv2.putText(
        guide,
        message,
        (35, height - 75),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.65,
        (0, 255, 255),
        2
    )

    cv2.putText(
        guide,
        "SPACE: Skip / Backspace: Undo",
        (15, height - 30),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.55,
        white,
        1
    )

    return guide
def draw_points():

    display = image.copy()

    for i, point in enumerate(points):

        x, y, visibility = point

        if visibility == 0:
            continue

        x = int(x)
        y = int(y)

        # 선택된 점은 빨간색
        if i == selected:
            color = (0, 0, 255)

        else:
            color = (0, 255, 255)

        cv2.circle(
            display,
            (x, y),
            6,
            color,
            -1
        )

        cv2.putText(
            display,
            str(i),
            (x + 7, y - 7),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.5,
            color,
            2
        )

    # 상단 정보 표시
    status = "EDITED" if dirty else "READY"

    cv2.putText(
        display,
        f"Image: {index+1}/{len(images)}  Point: {selected}  {status}",
        (20, 30),
        cv2.FONT_HERSHEY_SIMPLEX,
        0.7,
        (0, 255, 0),
        2
    )

    guide = draw_guide()

    return np.hstack((display, guide))
def save_label():

    global dirty

    # 유효한 기준점 추출
    visible = points[points[:, 2] > 0, :2]

    if len(visible) < 4:

        print("기준점이 부족합니다.")
        return

    # 코트 영역 계산
    x_min, y_min = visible.min(axis=0)
    x_max, y_max = visible.max(axis=0)

    # YOLO 바운딩 박스 정규화
    center_x = (x_min + x_max) / (2 * width)
    center_y = (y_min + y_max) / (2 * height)

    box_width = (x_max - x_min) / width
    box_height = (y_max - y_min) / height

    if box_width <= 0 or box_height <= 0:
        print("코트 영역을 확인해주세요.")
        return

    # 클래스 번호 및 박스 정보
    data = [
        0,
        center_x,
        center_y,
        box_width,
        box_height
    ]

    # 기준점 좌표 정규화
    for x, y, visibility in points:

        data.extend([
            float(np.clip(x / width, 0, 1)),
            float(np.clip(y / height, 0, 1)),
            int(visibility)
        ])

    # 저장 경로
    label_path = label_dir / (images[index].stem + ".txt")

    # 임시 파일에 먼저 저장
    temp_path = label_path.with_suffix(".tmp")

    temp_path.write_text(
        " ".join(map(str, data)),
        encoding="utf-8"
    )

    temp_path.replace(label_path)

    dirty = False

    print(f"저장 완료 : {label_path.name}")
    # 창 생성
cv2.namedWindow(window_name)

# 첫 이미지 불러오기
load_image()

# 마우스 이벤트 연결
cv2.setMouseCallback(window_name, mouse_event)

while True:

    display = draw_points()

    cv2.imshow(window_name, display)

    key = cv2.waitKey(20) & 0xFF
        # Space : 기준점 건너뛰기
    if key == 32 and not completed:

        history.append(
            (selected, points.copy(), dirty)
        )

        points[selected] = [0, 0, 0]

        print(f"{selected}번 제외")

        dirty = True

        next_point()

    # Backspace : 실행 취소
    elif key == 8:

        if history:

            selected, points, dirty = history.pop()

            completed = False

            print(f"{selected}번으로 복귀")

    # 저장
    elif key == ord("s"):

        save_label()

        if not dirty:
            history.clear()

    # 다음 이미지
    elif key == ord("d"):

        if dirty:
            print("먼저 S키로 저장해주세요.")

        elif index < len(images) - 1:

            index += 1
            load_image()

    # 이전 이미지
    elif key == ord("a"):

        if dirty:
            print("먼저 S키로 저장해주세요.")

        elif index > 0:

            index -= 1
            load_image()

    elif key == ord("["):

        selected = (selected - 1) % point_count
        completed = False

    elif key == ord("]"):

        selected = (selected + 1) % point_count
        completed = False

    elif key == ord("r"):

        load_image()

        # 강제 종료
    elif key == ord("q"):
        break

cv2.destroyAllWindows()