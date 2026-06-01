FROM ubuntu:22.04

# Install base tools
RUN apt-get update && apt-get install -y \
    curl wget git build-essential \
    python3 python3-pip \
    nodejs npm \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . .

# Install dependencies based on project type
RUN if [ -f requirements.txt ]; then pip install -r requirements.txt; fi
RUN if [ -f package.json ]; then npm install; fi

EXPOSE 8080
RUN addgroup -S appgroup 2>/dev/null || groupadd -r appgroup && adduser -S appuser -G appgroup 2>/dev/null || useradd -r -g appgroup appuser
USER appuser

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 CMD wget --no-verbose --tries=1 --spider http://localhost:8080/health || wget --no-verbose --tries=1 --spider http://localhost:8080/ || exit 1
CMD ["sh", "-c", "echo 'Container ready'"]
