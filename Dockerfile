# ---------- Образ застосунку: сервіс prediction'у сорту вина ----------
FROM python:3.12-slim

LABEL org.opencontainers.image.title="ml-app" \
      org.opencontainers.image.description="Wine classification API (scikit-learn + Flask), ЛР-4"

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    MODEL_DIR=/model \
    PORT=8000

WORKDIR /app

# Залежності окремим шаром — кешується, доки requirements.txt не зміниться
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Код, тести та конфігурація pytest (тести запускаються в цьому ж образі: docker run ... pytest)
COPY app/ app/
COPY tests/ tests/
COPY pytest.ini .

# Модель за замовчуванням навчається під час збирання, тому контейнер працює одразу;
# її можна замінити, змонтувавши інший каталог у /model
RUN python app/train.py --out /model \
 && useradd --system --uid 10003 appuser \
 && chown -R appuser /app /model
USER appuser

EXPOSE 8000
HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health')" || exit 1

CMD ["sh", "-c", "exec gunicorn --chdir app --bind 0.0.0.0:${PORT} --workers 2 --access-logfile - 'service:create_app()'"]
