import json
import subprocess
import sys
import cv2
from analysis_config import get_config
from main import valid_csv


def make_clip(video, clip, start, total, data):
    cap = cv2.VideoCapture(video)
    size = (data["width"], data["height"])
    writer = None
    try:
        if not cap.isOpened() or not cap.set(cv2.CAP_PROP_POS_FRAMES, start):
            raise RuntimeError("원본 영상 시작 위치를 확인하세요.")
        writer = cv2.VideoWriter(str(clip), cv2.VideoWriter_fourcc(*"mp4v"),
                                 data["fps"], size)
        if not writer.isOpened():
            raise RuntimeError("구간 영상 생성 실패")
        for _ in range(total):
            ok, frame = cap.read()
            if not ok or frame.shape[1::-1] != size:
                raise RuntimeError("원본 구간 또는 영상 크기 불일치")
            writer.write(frame)
    finally:
        cap.release()
        if writer is not None:
            writer.release()


def run():
    config = get_config()
    if config["mode"] != "doubles" or not config["limit"]:
        raise ValueError("--mode doubles와 --frames를 지정하세요.")

    base = config["base_dir"]
    folder = config["tracking_dir"]
    name = config["video_name"]
    for file in ("analysis.mp4", "tracking.json", "tracking_filtered.json"):
        if not (folder / file).is_file():
            raise FileNotFoundError(folder / file)

    for file in ("tracking.json", "tracking_filtered.json"):
        with (folder / file).open(encoding="utf-8") as f:
            data = json.load(f)
        total = len(data["frames"])
        if (data.get("mode") != "doubles" or data["videoName"] != name
                or data["startFrame"] != config["start"]
                or total != config["limit"] or total != data["totalFrames"]
                or any(frame["frameIndex"] != i for i, frame in enumerate(data["frames"]))):
            raise ValueError(f"{file}의 구간과 실행 옵션이 다릅니다.")

    clip = folder / f"{name}.mp4"
    cache = folder / "gap3_raw_v1"
    cache.mkdir(exist_ok=True)
    csv = cache / f"{name}_ball.csv"
    if not valid_csv(csv, total):
        make_clip(config["video_path"], clip, config["start"], total, data)
        subprocess.run([
            sys.executable, "-u", "tracknet/predict.py",
            "--video_file", clip.as_posix(),
            "--tracknet_file", "tracknet/ckpts/TrackNet_best.pt",
            "--inpaintnet_file", "tracknet/ckpts/InpaintNet_best.pt",
            "--batch_size", "1", "--large_video", "--max_sample_num", "100",
            "--save_dir", str(cache)
        ], cwd=base, check=True)
        if not valid_csv(csv, total):
            raise RuntimeError("TrackNet CSV 검증 실패")

    for script in ("shuttle_analysis.py", "racket_analysis.py", "hit_analysis.py"):
        subprocess.run([sys.executable, "-u", script, *sys.argv[1:]],
                       cwd=base, check=True)


if __name__ == "__main__":
    run()
