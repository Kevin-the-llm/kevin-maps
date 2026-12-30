# The app's server. The build context is server/:
#
#   docker build server/
#
# Same base as kevin-email's service. Pinned by digest.
FROM python:3.15-alpine@sha256:20a82dbc2783112ddb91d1534603f802d222a3e63e593cd002eb2ac534e70211

# tzdata: Alpine ships no time zones without it.
RUN apk upgrade --no-cache && apk add --no-cache tzdata

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt \
 && pip uninstall -y pip
COPY kevinmaps ./kevinmaps

# Pod Security "restricted": a fixed non-root user. It only reads /data, and
# writes the saved places to /store.
RUN adduser -D -H -u 10001 kevinmaps && mkdir /data /store && chown 10001:10001 /store
USER 10001:10001

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1
EXPOSE 8080
CMD ["python", "-m", "kevinmaps.main"]
