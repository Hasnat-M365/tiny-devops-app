#!/bin/bash

echo "=============================="
echo "     SYSTEM HEALTH REPORT"
echo "=============================="
echo "Date: $(date)"
echo "Hostname: $(hostname)"
echo "Uptime: $(uptime -p)"
echo ""
echo "=== MEMORY USAGE ==="
free -h

echo ""
echo "=== DISK USAGE ==="
df -h /

echo ""
echo "=== CPU / LOAD ==="
echo "CPU cores: $(nproc)"
echo "Load average: $(cat /proc/loadavg | awk '{print $1, $2, $3}')"

echo ""
echo "=== DOCKER STATUS ==="

if docker info > /dev/null 2>&1; then
    echo "Docker is running"
    echo ""
    echo "Running containers:"
    docker ps
else
    echo "Docker is NOT running"
fi

echo ""
echo "=== APPLICATION HEALTH ==="

if curl -fsS http://localhost:8080/ > /dev/null; then
    echo "Application is responding on port 8080"
else
    echo "Application is NOT responding on port 8080"
fi
