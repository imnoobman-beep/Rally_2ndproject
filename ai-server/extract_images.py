import cv2
from pathlib import Path

# 원본 데이터셋 경로
root = Path("C:/rally/dataset")

# 학습 후보 이미지 저장 경로
output = Path("C:/rally/training/raw_images")

# 폴더 자동 생성
output.mkdir(parents=True, exist_ok=True)

# video 폴더 전체 검색
folders = sorted(root.rglob("video"))

# 추출 이미지 개수
count = 0
for folder in folders:

    # 데이터 종류
    group = folder.parent.parent.name

    # 경기 이름
    match = folder.parent.name

    # 테스트 데이터 제외
    if group == "Test":
        continue

    # 영상 파일 검색
    for video in sorted(folder.glob("*.mp4")):

        cap = cv2.VideoCapture(str(video))

        # 전체 프레임 수
        total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))

        # 영상 중간 위치
        middle = total // 2

        # 중간 프레임으로 이동
        cap.set(cv2.CAP_PROP_POS_FRAMES, middle)

        ret, frame = cap.read()

        cap.release()

        if not ret:
            continue

        # 이미지 파일명 생성
        name = f"{group}_{match}_{video.stem}_{middle}.jpg"

        # 이미지 저장
        save_path = output / name

        if not cv2.imwrite(str(save_path), frame):
            raise OSError(f"저장 실패 : {name}")

        count += 1

        print(f"저장 완료 : {name}")

        # 경기 폴더당 한 장만 추출
        break

print("--------------------")
print(f"총 추출 이미지 : {count}장")