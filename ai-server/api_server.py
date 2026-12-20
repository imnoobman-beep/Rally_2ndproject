import json
from fastapi import FastAPI, BackgroundTasks, HTTPException
from pydantic import BaseModel
from pathlib import Path
from uuid import UUID
from threading import Lock
import subprocess
import sys
from analysis_config import BASE_DIR, RESULT_DIR
# FastAPI 서버 생성
app = FastAPI(
    title="RALLY AI Server",
    description="배드민턴 경기 영상 분석 서버",
    version="1.0.0"
)
# 영상 업로드 폴더
UPLOAD_DIR = Path("C:/rally/upload")

# 분석 상태 저장
analysis_status = {}

# 분석 중복 요청 방지
status_lock = Lock()


# 분석 요청 DTO
class AnalysisRequest(BaseModel):

    video_id: UUID


# 서버 상태 확인
@app.get("/health")
def health():

    return {
        "status": "OK",
        "message": "RALLY AI 서버 정상 작동"
    }
# AI 분석 실행
def run_analysis(video_id, video_path):

    try:

        # 분석 진행 상태 변경
        with status_lock:
            analysis_status[video_id] = "PROCESSING"

        print("영상 분석 시작 :", video_id)

        # main.py 실행
        subprocess.run(
            [
                sys.executable,
                "-u",
                str(BASE_DIR / "main.py"),
                "--video_path",
                str(video_path)
            ],
            cwd=BASE_DIR,
            check=True
        )

        # 분석 완료
        with status_lock:
            analysis_status[video_id] = "COMPLETED"

        print("영상 분석 완료 :", video_id)

    except (subprocess.CalledProcessError, OSError) as e:

        # 분석 실패
        with status_lock:
            analysis_status[video_id] = "FAILED"

        print("영상 분석 실패 :", e)
    finally:
        # 분석 등록 시 획득한 잠금만 해제한다.
        (UPLOAD_DIR / f"{video_id}.lock").unlink(missing_ok=True)


@app.post("/analyze", status_code=202)
def analyze(
    request: AnalysisRequest,
    background_tasks: BackgroundTasks
):

    # 영상 UUID
    video_id = str(request.video_id)

    # UUID와 일치하는 업로드 영상 검색
    videos = [
        path for path in UPLOAD_DIR.glob(f"{video_id}.*")
        if path.is_file()
        and path.suffix.lower() in {
            ".mp4", ".mov", ".avi",
            ".mkv", ".webm", ".3gp"
        }
    ]

    # 영상 존재 확인
    if not videos:

        raise HTTPException(
            status_code=404,
            detail="영상 파일이 없습니다."
        )

    if len(videos) > 1:

        raise HTTPException(
            status_code=409,
            detail="동일한 UUID의 영상이 여러 개 존재합니다."
        )

    video_path = videos[0]

    # Spring 삭제 작업과 같은 파일을 배타적으로 생성한다.
    lock_path = UPLOAD_DIR / f"{video_id}.lock"
    try:
        lock_path.touch(exist_ok=False)
    except FileExistsError:
        raise HTTPException(status_code=409, detail="분석 또는 삭제가 진행 중입니다.")

    try:
        # 검색과 잠금 획득 사이에 삭제가 끝난 경우를 확인한다.
        if not video_path.is_file():
            raise HTTPException(status_code=404, detail="영상 파일이 없습니다.")
        with status_lock:
            background_tasks.add_task(run_analysis, video_id, video_path)
            analysis_status[video_id] = "PENDING"
    except Exception:
        lock_path.unlink(missing_ok=True)
        raise

    return {
        "videoId": video_id,
        "status": "PENDING",
        "message": "영상 분석 요청이 등록되었습니다."
    }
# 분석 상태 조회
@app.get("/status/{video_id}")
def get_status(video_id: UUID):

    video_id = str(video_id)

    with status_lock:
        status = analysis_status.get(video_id)

    if status is None:
        raise HTTPException(
            status_code=404,
            detail="분석 요청 기록이 없습니다."
        )

    # 기본 진행률
    progress = 0
    stage = "분석 대기 중"

    # 진행률 파일 경로
    progress_path = RESULT_DIR / video_id / "progress.json"

    # 분석 진행 중
    if status == "PROCESSING":

        stage = "분석 시작 중"

        if progress_path.is_file():

            with progress_path.open(
                "r", encoding="utf-8"
            ) as f:
                data = json.load(f)

            progress = min(data.get("progress", 0), 99)
            stage = data.get("stage", "분석 중")

    # 분석 완료
    elif status == "COMPLETED":

        progress = 100
        stage = "분석 완료"

    # 분석 실패
    elif status == "FAILED":

        stage = "분석 실패"

    # Spring으로 결과 반환
    return {
        "videoId": video_id,
        "status": status,
        "progress": progress,
        "stage": stage
    }
# 분석 결과 조회
@app.get("/result/{video_id}")
def get_result(video_id: UUID):

    video_id = str(video_id)

    # 분석 진행 상태 확인
    with status_lock:
        status = analysis_status.get(video_id)

    if status in ("PENDING", "PROCESSING"):

        raise HTTPException(
            status_code=409,
            detail="현재 분석 진행 중입니다."
        )

    if status == "FAILED":

        raise HTTPException(
            status_code=409,
            detail="영상 분석에 실패했습니다."
        )

    # 결과 저장 폴더
    result_dir = RESULT_DIR / video_id

    # 통계 파일
    statistics_path = result_dir / "statistics.json"

    # 결과 파일 존재 확인
    if not statistics_path.is_file():

        raise HTTPException(
            status_code=404,
            detail="분석 결과가 없습니다."
        )

    # 선수 통계 불러오기
    with open(statistics_path, "r", encoding="utf-8") as f:

        statistics = json.load(f)

    return {
        "videoId": video_id,
        "status": "COMPLETED",
        "statistics": statistics
    }
from fastapi import UploadFile
from fastapi.middleware.cors import CORSMiddleware
from uuid import uuid4
import shutil

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["GET", "POST"],
    allow_headers=["Content-Type"],
)

@app.post("/upload", status_code=202)
def upload(file: UploadFile, background_tasks: BackgroundTasks):
    suffix = Path(file.filename or "").suffix.lower()
    if suffix not in {".mp4", ".mov", ".avi", ".mkv", ".webm", ".3gp"}:
        raise HTTPException(415, "지원하지 않는 영상 형식입니다.")
    if not file.size or file.size > 2 * 1024**3:
        raise HTTPException(413, "2GB 이하의 비어 있지 않은 영상을 선택하세요.")
    video_id = uuid4()
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    path = UPLOAD_DIR / f"{video_id}{suffix}"
    try:
        with path.open("xb") as output:
            shutil.copyfileobj(file.file, output)
        return analyze(AnalysisRequest(video_id=video_id), background_tasks)
    except Exception:
        path.unlink(missing_ok=True)
        raise
