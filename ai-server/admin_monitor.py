"""관리자용 Python 성능 수집 함수. api_server.py에 연결하지 않는다.
상태를 알 수 없는 항목은 None 반환. GPU 미지원 환경에서는 임의 수치를 만들지 않는다.
향후 인증된 내부 모니터링 API에서만 호출한다.
"""
import os
import time
from pathlib import Path


def collect_ai_metrics(storage_path=None):
    """현재 Python 프로세스와 호스트의 자원 정보를 한 번 수집."""
    result = {
        "checked_at_epoch_ms": int(time.time() * 1000),
        "process_id": os.getpid(),
        "host_cpu_percent": None,
        "process_cpu_seconds": None,
        "host_ram_percent": None,
        "process_ram_mb": None,
        "disk_used_percent": None,
        "cuda_allocated_mb": None,
        "cuda_reserved_mb": None,
        "gpu_utilization_percent": None,
    }
    try:
        import psutil
        process = psutil.Process()
        times = process.cpu_times()
        result["host_cpu_percent"] = psutil.cpu_percent(interval=0.1)
        result["process_cpu_seconds"] = times.user + times.system
        result["host_ram_percent"] = psutil.virtual_memory().percent
        result["process_ram_mb"] = process.memory_info().rss / 1048576
        if storage_path is not None and Path(storage_path).exists():
            result["disk_used_percent"] = psutil.disk_usage(str(storage_path)).percent
    except (ImportError, OSError):
        pass
    # 사용 중인 분석 프로세스에서 이미 초기화한 CUDA만 조회한다.
    # 수집 목적으로 모델을 로딩하거나 GPU를 초기화하지 않는다.
    import sys
    torch = sys.modules.get("torch")
    if torch is not None:
        try:
            if torch.cuda.is_initialized():
                result["cuda_allocated_mb"] = torch.cuda.memory_allocated() / 1048576
                result["cuda_reserved_mb"] = torch.cuda.memory_reserved() / 1048576
        except (RuntimeError, AttributeError):
            pass
    return result