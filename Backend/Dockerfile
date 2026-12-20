FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 MALLOC_ARENA_MAX=2
WORKDIR /app
RUN useradd --uid 10001 --create-home peerup && mkdir -p /data && chown peerup /data
COPY requirements.txt requirements.lock.txt /app/
RUN pip install --no-cache-dir --no-compile -r requirements.lock.txt
COPY server.py social.py clerk_auth.py learning.py educators.py verification.py database.py cloud_start.py http_runtime.py runtime_support.py job_queue.py ai_transport.py /app/
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 CMD python -c "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:'+os.environ.get('PORT','8787')+'/health',timeout=3)"
# Entry point validates Clerk, fixes mounted-volume ownership, then drops to UID 10001.
CMD ["python", "cloud_start.py"]
