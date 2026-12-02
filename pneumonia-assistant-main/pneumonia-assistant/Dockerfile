# Container for hosts with a function size limit too small for CatBoost (e.g. Render).
FROM python:3.14-slim

# pdftotext and tesseract read uploaded lab reports (api/lab_extractor.py)
RUN apt-get update && apt-get install -y --no-install-recommends poppler-utils tesseract-ocr \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY . .

# Render sets PORT; 8000 locally
CMD ["sh", "-c", "uvicorn app:app --host 0.0.0.0 --port ${PORT:-8000}"]
