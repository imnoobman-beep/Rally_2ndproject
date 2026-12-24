FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1
WORKDIR /app
RUN apt-get update \
    && apt-get install -y --no-install-recommends ffmpeg libgl1 libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt .
RUN grep -E '^torch(vision)?==' requirements.txt > /tmp/torch-requirements.txt \
    && python -m pip install --no-cache-dir --index-url https://download.pytorch.org/whl/cpu -r /tmp/torch-requirements.txt \
    && python -m pip install --no-cache-dir -r requirements.txt pandas parse tqdm
COPY *.py court_calibration.npz ./
COPY tracknet/*.py ./tracknet/
COPY tracknet/utils/*.py ./tracknet/utils/
CMD ["uvicorn", "api_server:app", "--host", "0.0.0.0", "--port", "8000"]
