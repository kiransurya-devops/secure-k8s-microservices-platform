# Official PostgreSQL image with the unused gosu binary removed.
# The entrypoint calls gosu only when started as root. This platform always runs PostgreSQL as
# UID 70, so gosu is dead code, and it carried 1 CRITICAL and 25 HIGH Go standard library CVEs.
FROM postgres:18-alpine
RUN apk upgrade --no-cache && rm -f /usr/local/bin/gosu
USER 70:70
