import argparse
import os
from pathlib import Path

# Python 서버 기본 경로
BASE_DIR = Path(__file__).resolve().parent

# Java와 Python이 같은 영상·분석 결과 디렉터리를 사용한다.
MEDIA_DIR = Path(os.getenv("RALLY_MEDIA_DIR", "C:/rally")).resolve()
UPLOAD_DIR = MEDIA_DIR / "upload"
RESULT_DIR = MEDIA_DIR / "result"


# 영상 분석 설정
def get_config():

    # 실행 인자 관리
    parser = argparse.ArgumentParser()

    # 영상 경로 입력
    parser.add_argument(
        "--video_path",
        type=str,
        required=True
    )

    # 실행 인자 읽기
    parser.add_argument("--mode", choices=["singles", "doubles"], default="singles")
    parser.add_argument("--start-frame", type=int, default=0)
    parser.add_argument("--frames", type=int, default=0)
    args = parser.parse_args()
    if args.start_frame < 0 or args.frames < 0:
        parser.error("프레임 번호와 개수는 0 이상이어야 합니다.")
    if args.start_frame and not args.frames:
        parser.error("시작 프레임 지정 시 --frames도 입력하세요.")

    # 원본 영상 경로
    video_path = Path(args.video_path).resolve()

    # 영상 파일 존재 확인
    if not video_path.is_file():
        raise FileNotFoundError(
            f"영상 파일이 없습니다 : {video_path}"
        )

    # 확장자를 제외한 영상 이름
    video_name = video_path.stem

    # 영상별 결과 저장 폴더
    result_dir = RESULT_DIR / video_name

    # 폴더 자동 생성
    result_dir.mkdir(parents=True, exist_ok=True)

    tracking_dir = result_dir
    if args.mode == "doubles" or args.frames:
        folder = f"{args.mode}_{args.start_frame}_{args.frames or 'full'}"
        tracking_dir = result_dir / folder
        tracking_dir.mkdir(exist_ok=True)

    return {
        "mode": args.mode,
        "start": args.start_frame,
        "limit": args.frames,
        "tracking_dir": tracking_dir,
        "video_path": str(video_path),
        "video_name": video_name,
        "result_dir": result_dir,
        "base_dir": BASE_DIR
    }
# 단독 실행 테스트
if __name__ == "__main__":

    config = get_config()

    print("===========================")
    print("영상 분석 설정 완료")
    print("영상 경로 :", config["video_path"])
    print("영상 이름 :", config["video_name"])
    print("결과 경로 :", config["result_dir"])
    print("기본 경로 :", config["base_dir"])