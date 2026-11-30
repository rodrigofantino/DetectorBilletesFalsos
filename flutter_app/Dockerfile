FROM python:3.12-slim

WORKDIR /app
ENV PYTHONUNBUFFERED=1 BANKNOTE_HOST=0.0.0.0 BANKNOTE_STORAGE=firestore

COPY backend/cloud-requirements.txt backend/cloud-requirements.txt
RUN pip install --no-cache-dir -r backend/cloud-requirements.txt

COPY backend/*.py backend/identification_regions.tsv backend/
COPY assets/data/currencyinfo.json assets/data/currencyinfo.json

USER 65532:65532
CMD ["python", "backend/server.py", "serve"]
