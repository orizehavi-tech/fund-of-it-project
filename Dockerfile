FROM ubuntu:noble

RUN apt-get update && apt-get install -y \
    ca-certificates \
    curl \
    jq \
    && apt-get clean

WORKDIR /app

COPY bin/ /app/bin/
COPY raw/ /app/raw/

RUN chmod +x /app/bin/*.sh

CMD ["bash", "-c", "bin/collect.sh || echo 'Continuing with the existing raw/ files' >&2; bin/normalise.sh && bin/analyse.sh && cat data/findings.json"]
