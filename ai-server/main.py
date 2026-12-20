import csv
import os
import json
import subprocess
import sys
import time

from pathlib import Path
from analysis_config import get_config
# 분석 진행률 저장
def save_progress(result_dir, progress, stage):

    data = {
        "progress": progress,
        "stage": stage
    }

    temp_path = result_dir / "progress.tmp"
    progress_path = result_dir / "progress.json"

    with temp_path.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False)

    temp_path.replace(progress_path)
# 기존 셔틀콕 분석 결과 검증
def valid_csv(path, total):

    # 파일 존재 확인
    if not path.is_file():
        return False

    count = 0

    try:

        with path.open(encoding="utf-8-sig", newline="") as f:

            for row in csv.DictReader(f):

                # 프레임 번호 연속성 확인
                if int(row["Frame"]) != count:
                    return False

                # 셔틀콕 인식 여부 확인
                if row["Visibility"] not in ("0", "1"):
                    return False

                # 좌표가 숫자인지 확인
                int(row["X"])
                int(row["Y"])

                count += 1

    except (ValueError, KeyError, TypeError, csv.Error):

        return False

       # 마지막에 빈 좌표 한 줄이 추가된 경우
    if count == total + 1 and total > 0:

        return (
            row["Visibility"] == "0"
            and int(row["X"]) == 0
            and int(row["Y"]) == 0
        )

    return 0 < count <= total and total - count <= 7
# 전체 분석 실행
def main():

    # 공통 설정
    config = get_config()

    # 기본 경로
    base = config["base_dir"]

    # 결과 저장 경로
    result = config["result_dir"]

    # 원본 영상 경로
    video = Path(config["video_path"])

    # 셔틀콕 분석 CSV 경로
    ball = result / f"{video.stem}_ball.csv"
        # 분석 실행 순서
    steps = [
        ("코트 인식", "court_auto.py"),
        ("선수 분석", "video_analysis.py"),
        ("좌표 보정", "tracking_filter.py"),
        ("경기 통계", "tracking_statistics.py"),
        ("셔틀콕 추적", "tracknet/predict.py"),
        ("통합 영상", "shuttle_analysis.py"),
    ]
        # 수동 코트 보정 결과 확인
    manual_path = result / "court_manual.npz"

    if manual_path.is_file():

        print("수동 코트 보정 데이터 발견", flush=True)
        print("자동 코트 인식 생략", flush=True)

        steps = [
            step for step in steps
            if step[1] != "court_auto.py"
        ]
        # 전체 분석 반복 실행
    # Optional movement-only run. Keep the full pipeline as default.
    movement_only = os.getenv("RALLY_MOVEMENT_ONLY") == "1"
    preview = movement_only or config["mode"] == "doubles" or config["limit"] > 0
    if preview:
        steps = steps[:steps.index(("경기 통계", "tracking_statistics.py")) + 1]
        print("경기 통계까지만 실행합니다.")

    for i, (name, script) in enumerate(steps, 1):
         # 현재 분석 단계 저장
        progress = (i - 1) * 100 // len(steps)

        save_progress(result, progress, name)

        print(
            f"[{i}/{len(steps)}] {name} 시작",
            flush=True
        )

        # Python 실행 명령어
        cmd = [
            sys.executable,
            "-u",
            str(base / script)
        ]
                # 셔틀콕 분석
        if script == "tracknet/predict.py":

            # 실제 전체 프레임 수 조회
            with (result / "tracking.json").open(
                encoding="utf-8"
            ) as f:

                total = json.load(f)["totalFrames"]

            # 기존 분석 결과 재사용
            if valid_csv(ball, total):

                print(
                    "기존 TrackNet CSV 재사용",
                    flush=True
                )

            else:

                # TrackNet 실행 옵션
                cmd += [
                    "--video_file", video.as_posix(),
                    "--tracknet_file", "tracknet/ckpts/TrackNet_best.pt",
                    "--inpaintnet_file", "tracknet/ckpts/InpaintNet_best.pt",
                    "--batch_size", "1",
                    "--large_video",
                    "--max_sample_num", "100",
                    "--save_dir", str(result)
                ]

                # 셔틀콕 분석 실행
                subprocess.run(
                    cmd,
                    cwd=base,
                    check=True
                )

                # 생성된 CSV 검증
                if not valid_csv(ball, total):
                    raise RuntimeError("TrackNet CSV 검증 실패")
                        # 일반 Python 분석 파일 실행
        else:

            cmd += [
                "--video_path",
                str(video)
            ]

            if script in ("video_analysis.py", "tracking_filter.py", "tracking_statistics.py"):
                cmd += ["--mode", config["mode"], "--start-frame", str(config["start"]),
                        "--frames", str(config["limit"])]

            subprocess.run(
                cmd,
                cwd=base,
                check=True
            )

        # 진행률 계산
        progress = i * 100 // len(steps)

        # 진행률 저장
        save_progress(result, progress, f"{name} 완료")

        print(
            f"{name} 완료 ({progress}%)",
            flush=True
)

    print("===========================")
    print("경기 통계 완료" if preview else "전체 분석 완료")
    print("결과 저장 경로 :", config["tracking_dir"])
    # 프로그램 시작
if __name__ == "__main__":

    # 분석 시작 시간
    start = time.perf_counter()

    try:

        main()

    except (
        OSError,
        RuntimeError,
        subprocess.CalledProcessError
    ) as e:

        sys.exit(f"분석 실패 : {e}")

    finally:

        elapsed = time.perf_counter() - start

        print("===========================")
        print(f"전체 소요 시간 : {elapsed:.1f}초")