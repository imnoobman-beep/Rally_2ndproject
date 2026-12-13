import argparse
from pathlib import Path

# Python 서버 기본 경로
BASE_DIR = Path(__file__).resolve().parent

# 결과 저장 기본 경로
RESULT_DIR = Path("C:/rally/result")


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
    args = parser.parse_args()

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

    return {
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