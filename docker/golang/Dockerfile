# Multi-stage Dockerfile for Go applications
# Optimized for production with minimal image size

# ============================================================================
# Stage 1: Build
# ============================================================================
FROM golang:1.23-alpine AS builder

# Install security updates and build dependencies
RUN apk update && \
    apk upgrade --no-cache && \
    apk add --no-cache ca-certificates git

WORKDIR /app

# Copy go mod files
COPY go.mod go.sum ./

# Download dependencies
RUN go mod download && go mod verify

# Copy source code
COPY . .

# Build the application with security flags
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build \
    -ldflags='-w -s -extldflags "-static"' \
    -a -installsuffix cgo \
    -o /app/main ./cmd/main.go

# ============================================================================
# Stage 2: Production
# ============================================================================
FROM scratch AS runner

# Copy CA certificates for HTTPS
COPY --from=builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/

# Copy the binary
COPY --from=builder /app/main /main

# Set environment variables
ENV PORT=8080

# Expose port
EXPOSE 8080

# Run as non-root user (UID 65534 is nobody in scratch)
USER 65534:65534

# scratch has no shell/wget -- use Kubernetes liveness/readiness probes:
#   livenessProbe:
#     httpGet: { path: /health, port: 8080 }
#     initialDelaySeconds: 10
#     periodSeconds: 30
HEALTHCHECK NONE

ENTRYPOINT ["/main"]
