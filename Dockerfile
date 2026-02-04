FROM postgres:18

RUN apt-get update \
    && apt-get install --no-install-recommends -y postgresql-18-pglogical \
    && rm -rf /var/lib/apt/lists/*
