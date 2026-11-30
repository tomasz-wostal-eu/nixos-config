#!/bin/sh
set -eu

log=/tmp/llama-local-classifier.log
model=qwen3-8b-q4_k_m
host=http://127.0.0.1:8080

/Users/twostal/.local/bin/llama serve \
  --host 127.0.0.1 \
  --port 8080 \
  --models-dir /Users/twostal/.local/share/llama/models \
  --models-autoload \
  --models-max 1 \
  --ctx-size 8192 \
  --flash-attn on \
  --n-gpu-layers all \
  >>"$log" 2>&1 &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT INT TERM

for _ in $(seq 1 60); do
  if curl -fsS --max-time 2 "$host/health" >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

curl -fsS --max-time 10 -X POST \
  -H 'Content-Type: application/json' \
  -d "{\"model\":\"$model\"}" \
  "$host/models/load" >/dev/null

wait "$server_pid"
