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
CMD ["sh", "-c", "echo 'Container ready'"]
