import cv2
import numpy as np

from analysis_config import get_config


# 영상 설정
config = get_config()

video_path = config["video_path"]

cap = cv2.VideoCapture(video_path)

# 영상 프레임 읽기
cap.set(cv2.CAP_PROP_POS_FRAMES, 300)

ret, frame = cap.read()

if not ret:
    cap.set(cv2.CAP_PROP_POS_FRAMES, 0)
    ret, frame = cap.read()

cap.release()

if not ret:
    raise RuntimeError("영상을 읽을 수 없습니다.")


# 원본 영상 크기
height, width = frame.shape[:2]

# 화면 크기 조절
scale = min(1000 / width, 600 / height)

display_width = int(width * scale)
display_height = int(height * scale)

frame = cv2.resize(
    frame,
    (display_width, display_height)
)

# 화면 밖 영역 확보
margin = 100

background = cv2.copyMakeBorder(
    frame,
    margin,
    margin,
    margin,
    margin,
    cv2.BORDER_CONSTANT,
    value=(35, 35, 35)
)


# 실제 코트 기준점
# 단식 사이드라인과 숏서비스라인 교차점
court_points = np.float32([
    [0.46, 4.72],
    [5.64, 4.72],
    [5.64, 8.68],
    [0.46, 8.68]
])

# 사용자가 클릭한 좌표
points = []

# 하늘색 선 편집
corners = np.float32([[0, 0], [6.1, 0], [6.1, 13.4], [0, 13.4]])
lines = [((x, 0), (x, 13.4)) for x in (0, .46, 5.64, 6.1)]
lines += [((0, y), (6.1, y)) for y in (0, .76, 4.72, 8.68, 12.64, 13.4)]
lines += [((3.05, 0), (3.05, 4.72)), ((3.05, 8.68), (3.05, 13.4))]

H = None
drag = None
history = []
message = ""


def project(matrix, pts):
    return cv2.perspectiveTransform(np.float32([pts]), matrix)[0]


def valid(matrix):
    if not np.isfinite(matrix).all() or abs(matrix[2, 2]) < 1e-8:
        return False
    matrix = matrix / matrix[2, 2]
    depth = corners @ matrix[2, :2] + 1
    if min(depth) < 0.01:
        return False
    box = project(matrix, corners)
    return (np.max(np.abs(box)) < 20000 and cv2.isContourConvex(box)
            and cv2.contourArea(box, oriented=True) > 500)


# 모서리 또는 가장 가까운 선 찾기
def pick(pos):
    box = project(H, corners)
    distances = np.linalg.norm(box - pos, axis=1)
    if min(distances) <= 9:
        return ("corner", np.argmin(distances))

    best = 8
    hit = None
    for i, line in enumerate(lines):
        a, b = project(H, line)
        v = b - a
        t = np.clip((pos - a) @ v / (v @ v), 0, 1)
        foot = a + t * v
        distance = np.linalg.norm(pos - foot)
        if distance < best:
            best = distance
            hit = ("line", i, foot)
    return hit


def move(pos):
    global H
    old, start, hit = drag
    delta = pos - start
    i = hit[1]

    if hit[0] == "corner":
        box = project(old, corners)
        box[i] += delta
        candidate = cv2.getPerspectiveTransform(corners, box)
    else:
        # 잡은 선을 움직이면서 반대편 외곽선은 고정
        a, b = lines[i]
        axis = 0 if a[0] == b[0] else 1
        size = (6.1, 13.4)[axis]
        value = a[axis]
        target = project(np.linalg.inv(old), [hit[2] + delta])[0, axis]
        transform = np.eye(3)
        if value == 3.05:
            transform[axis, 2] = target - value
        else:
            anchor = size if value < size / 2 else 0
            ratio = (target - anchor) / (value - anchor)
            if not 0.25 < ratio < 4:
                return
            transform[axis, axis] = ratio
            transform[axis, 2] = anchor * (1 - ratio)
        candidate = old @ transform

    if valid(candidate):
        H = candidate / candidate[2, 2]


def undo():
    global H, drag, message
    drag = None
    message = ""
    if history:
        H = history.pop()
    elif points:
        H = None
        points.pop()


def mouse_event(event, x, y, flags, param):
    global H, drag, message
    pos = np.float32([x, y])

    if event == cv2.EVENT_RBUTTONDOWN:
        undo()
    elif event == cv2.EVENT_LBUTTONDOWN:
        message = ""
        if H is not None:
            hit = pick(pos)
            if hit is not None:
                history.append(H.copy())
                drag = (H.copy(), pos, hit)
        elif (margin <= x < margin + display_width and
              margin <= y < margin + display_height):
            points.append((x, y))
            if len(points) == 4:
                candidate = cv2.getPerspectiveTransform(court_points, np.float32(points))
                if valid(candidate):
                    H = candidate
                else:
                    points.pop()
                    message = "Invalid shape - retry point 4 or undo"
    elif drag is not None:
        if event == cv2.EVENT_MOUSEMOVE and flags & cv2.EVENT_FLAG_LBUTTON:
            move(pos)
        elif event == cv2.EVENT_LBUTTONUP:
            move(pos)
            drag = None


def save_manual():
    # 여백과 축소 비율을 제거해 원본 영상 좌표로 저장
    sx = width / display_width
    sy = height / display_height
    restore = np.array([[sx, 0, -margin * sx],
                        [0, sy, -margin * sy], [0, 0, 1]])
    original = restore @ H
    path = config["result_dir"] / "court_manual.npz"
    np.savez(path, H=original, H_inverse=np.linalg.inv(original),
             width=width, height=height, video_path=video_path, method="manual")
    print("보정 저장 완료", path)


name = "Court Manual"
cv2.namedWindow(name)
cv2.setMouseCallback(name, mouse_event)
labels = ["1 Far left", "2 Far right", "3 Near right", "4 Near left"]

while True:
    result = background.copy()
    if H is None:
        title = labels[len(points)] + "  |  Singles x Short service"
        for i, p in enumerate(points):
            cv2.circle(result, p, 6, (0, 255, 0), -1)
            cv2.putText(result, str(i + 1), (p[0]+8, p[1]-8), 0, .6, (0,255,0), 2)
    else:
        title = "Drag lines or corners | S: Save"
        for i, line in enumerate(lines):
            active = drag and drag[2][:2] == ("line", i)
            color = (0, 120, 255) if active else (255, 255, 0)
            a, b = np.rint(project(H, line)).astype(int)
            cv2.line(result, a, b, color, 3 if active else 2, cv2.LINE_AA)
        a, b = np.rint(project(H, [(0, 6.7), (6.1, 6.7)])).astype(int)
        cv2.line(result, a, b, (0, 255, 255), 2)
        for p in np.rint(project(H, corners)).astype(int):
            cv2.circle(result, p, 6, (0, 165, 255), -1)

    cv2.putText(result, message or title, (10, 32), 0, .58, (0,255,255), 1)
    cv2.putText(result, "Right click: Undo | R: Reset | Q: Quit", (10, 65), 0, .52, (255,255,255), 1)
    cv2.imshow(name, result)
    key = cv2.waitKey(20) & 0xFF
    if key in (27, ord("q")) or cv2.getWindowProperty(name, cv2.WND_PROP_VISIBLE) < 1:
        break
    if key == ord("r"):
        points.clear()
        history.clear()
        H = drag = None
        message = ""
    if key == ord("s") and H is not None and drag is None:
        save_manual()
        message = "Saved court_manual.npz"

cv2.destroyAllWindows()
