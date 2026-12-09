FROM python:3.13-slim
WORKDIR /app
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf OTEL_LOGS_EXPORTER=none
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && useradd --uid 10001 --no-create-home solidary
COPY app.py .
USER 10001
EXPOSE 8081
ENTRYPOINT ["opentelemetry-instrument","gunicorn","--bind","0.0.0.0:8081","--workers","2","--threads","2","--access-logfile","-","--control-socket","/tmp/gunicorn.sock","app:app"]
