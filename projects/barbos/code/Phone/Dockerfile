FROM python:3.12-slim
WORKDIR /app
COPY service.py /app/service.py
RUN useradd --uid 10001 --create-home barbos && mkdir /data && chown barbos:barbos /data
USER barbos
ENV BARBOS_PHONE_BIND=0.0.0.0 BARBOS_PHONE_DB=/data/jobs.sqlite PORT=8791
VOLUME ["/data"]
EXPOSE 8791
CMD ["python", "service.py"]
