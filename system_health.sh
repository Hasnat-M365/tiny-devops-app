#!/bin/bash
set -euo pipefail

# -----------------------------
# Default configuration
# -----------------------------
CPU_THRESHOLD=80
MEM_THRESHOLD=80
DISK_THRESHOLD=80
CRITICAL_THRESHOLD=90
JSON_MODE=false
LOG_FILE="health_log.txt"
MAX_LOG_SIZE=1048576

# -----------------------------
# Help
# -----------------------------
show_help() {
    cat <<HELP
Usage: ./system_health.sh [OPTIONS]

System health monitoring script.

Options:
  --cpu PERCENT     CPU warning threshold (default: 80)
  --mem PERCENT     Memory warning threshold (default: 80)
  --disk PERCENT    Disk warning threshold (default: 80)
  --json            Output summary as JSON
  --help            Show this help message

Exit codes:
  0  Healthy
  1  Warning
  2  Critical

Examples:
  ./system_health.sh
  ./system_health.sh --cpu 70 --mem 75 --disk 85
  ./system_health.sh --json
HELP
}

# -----------------------------
# Validate threshold
# -----------------------------
validate_threshold() {
    local value="$1"
    local option="$2"

    if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -lt 1 ] || [ "$value" -gt 100 ]; then
        echo "Error: $option must be an integer between 1 and 100." >&2
        exit 2
    fi
}

# -----------------------------
# Command-line arguments
# -----------------------------
while [ "$#" -gt 0 ]; do
    case "$1" in
        --cpu)
            [ "$#" -ge 2 ] || { echo "Error: --cpu requires a value." >&2; exit 2; }
            validate_threshold "$2" "--cpu"
            CPU_THRESHOLD="$2"
            shift 2
            ;;
        --mem)
            [ "$#" -ge 2 ] || { echo "Error: --mem requires a value." >&2; exit 2; }
            validate_threshold "$2" "--mem"
            MEM_THRESHOLD="$2"
            shift 2
            ;;
        --disk)
            [ "$#" -ge 2 ] || { echo "Error: --disk requires a value." >&2; exit 2; }
            validate_threshold "$2" "--disk"
            DISK_THRESHOLD="$2"
            shift 2
            ;;
        --json)
            JSON_MODE=true
            shift
            ;;
        --help)
            show_help
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            show_help >&2
            exit 2
            ;;
    esac
done

# -----------------------------
# Basic log rotation
# -----------------------------
rotate_log() {
    if [ -f "$LOG_FILE" ]; then
        local size
        size=$(stat -c%s "$LOG_FILE" 2>/dev/null || echo 0)

        if [ "$size" -ge "$MAX_LOG_SIZE" ]; then
            mv "$LOG_FILE" "${LOG_FILE}.1"
        fi
    fi
}

# -----------------------------
# Health status helpers
# -----------------------------
OVERALL_STATUS=0

set_warning() {
    if [ "$OVERALL_STATUS" -lt 1 ]; then
        OVERALL_STATUS=1
    fi
}

set_critical() {
    OVERALL_STATUS=2
}

evaluate_metric() {
    local name="$1"
    local value="$2"
    local warning="$3"

    if [ "$value" -ge "$CRITICAL_THRESHOLD" ]; then
        printf '[CRITICAL] %s usage is %s%%\n' "$name" "$value"
        set_critical
    elif [ "$value" -ge "$warning" ]; then
        printf '[WARNING] %s usage is %s%%\n' "$name" "$value"
        set_warning
    else
        printf '[HEALTHY] %s usage is %s%%\n' "$name" "$value"
    fi
}

# -----------------------------
# Collect metrics
# -----------------------------
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
HOSTNAME_VALUE=$(hostname)

read_cpu_times() {
    read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat

    local idle_all=$((idle + iowait))
    local non_idle=$((user + nice + system + irq + softirq + steal))
    local total=$((idle_all + non_idle))

    echo "$total $idle_all"
}

read -r CPU_TOTAL_1 CPU_IDLE_1 <<< "$(read_cpu_times)"
sleep 1
read -r CPU_TOTAL_2 CPU_IDLE_2 <<< "$(read_cpu_times)"

CPU_TOTAL_DIFF=$((CPU_TOTAL_2 - CPU_TOTAL_1))
CPU_IDLE_DIFF=$((CPU_IDLE_2 - CPU_IDLE_1))

if [ "$CPU_TOTAL_DIFF" -gt 0 ]; then
    CPU_USAGE=$((100 * (CPU_TOTAL_DIFF - CPU_IDLE_DIFF) / CPU_TOTAL_DIFF))
else
    CPU_USAGE=0
fi

MEM_TOTAL=$(free | awk '/^Mem:/ {print $2}')
MEM_USED=$(free | awk '/^Mem:/ {print $3}')
MEM_USAGE=$((MEM_USED * 100 / MEM_TOTAL))

LOAD_AVG=$(awk '{print $1", "$2", "$3}' /proc/loadavg)

DISK_REPORT=$(df -P -h -x tmpfs -x devtmpfs -x overlay -x iso9660)

DISK_MAX=$(df -P -x tmpfs -x devtmpfs -x overlay -x iso9660 | awk '
    NR > 1 {
        gsub("%", "", $5)
        if ($5 ~ /^[0-9]+$/ && $5 > max) {
            max = $5
        }
    }
    END {
        print max + 0
    }
')

TOP_PROCESSES=$(ps -eo pid,comm,%mem --sort=-%mem | head -n 6)

# -----------------------------
# Log rotation and timestamped log
# -----------------------------
rotate_log

{
    echo "[$TIMESTAMP] Host=$HOSTNAME_VALUE CPU=${CPU_USAGE}% Memory=${MEM_USAGE}% MaxDisk=${DISK_MAX}% Load=$LOAD_AVG"
} >> "$LOG_FILE"

# -----------------------------
# JSON output
# -----------------------------
if [ "$JSON_MODE" = true ]; then
    if [ "$CPU_USAGE" -ge "$CRITICAL_THRESHOLD" ] ||
       [ "$MEM_USAGE" -ge "$CRITICAL_THRESHOLD" ] ||
       [ "$DISK_MAX" -ge "$CRITICAL_THRESHOLD" ]; then
        OVERALL_STATUS=2
        STATUS_TEXT="critical"
    elif [ "$CPU_USAGE" -ge "$CPU_THRESHOLD" ] ||
         [ "$MEM_USAGE" -ge "$MEM_THRESHOLD" ] ||
         [ "$DISK_MAX" -ge "$DISK_THRESHOLD" ]; then
        OVERALL_STATUS=1
        STATUS_TEXT="warning"
    else
        STATUS_TEXT="healthy"
    fi

    printf '{"timestamp":"%s","hostname":"%s","status":"%s","cpu_percent":%s,"memory_percent":%s,"max_disk_percent":%s,"load_average":"%s"}\n' \
        "$TIMESTAMP" "$HOSTNAME_VALUE" "$STATUS_TEXT" "$CPU_USAGE" "$MEM_USAGE" "$DISK_MAX" "$LOAD_AVG"

    exit "$OVERALL_STATUS"
fi

# -----------------------------
# Human-readable report
# -----------------------------
echo "================================="
echo "       SYSTEM HEALTH REPORT"
echo "================================="
echo "Timestamp: $TIMESTAMP"
echo "Hostname:  $HOSTNAME_VALUE"
echo "Load avg:  $LOAD_AVG"
echo ""

evaluate_metric "CPU" "$CPU_USAGE" "$CPU_THRESHOLD"
evaluate_metric "Memory" "$MEM_USAGE" "$MEM_THRESHOLD"
evaluate_metric "Disk" "$DISK_MAX" "$DISK_THRESHOLD"

echo ""
echo "=== ALL MOUNTED FILESYSTEMS ==="
printf '%s' "$DISK_REPORT"

echo ""
echo "=== TOP 5 PROCESSES BY MEMORY ==="
printf '%s\n' "$TOP_PROCESSES"

echo ""
echo "=== FINAL RESULT ==="

case "$OVERALL_STATUS" in
    0)
        echo "[HEALTHY] All monitored resources are within thresholds"
        ;;
    1)
        echo "[WARNING] One or more resources exceeded warning thresholds"
        ;;
    2)
        echo "[CRITICAL] One or more resources exceeded critical thresholds"
        ;;
esac

exit "$OVERALL_STATUS"
