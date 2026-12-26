FROM python:3.11-slim

WORKDIR /app

# Copy the zero-dependency Python stdlib backend (includes built-in voice
# diversity pruning fallback when ../tool/prune_community_voices.py is absent)
COPY server.py /app/server.py

ENV PORT=8090
EXPOSE 8090

CMD ["python3", "server.py"]
