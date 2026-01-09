#!/bin/bash

# Boomi Node Health Check Script
# Usage: ./boomi_health_check.sh [BOOMI_HOME_PATH]

BOOMI_HOME=${1:-"/opt/boomi"}
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
LOG_FILE="boomi_health_$(date '+%Y%m%d_%H%M%S').log"

echo "=== Boomi Node Health Check - $TIMESTAMP ===" | tee $LOG_FILE

# System Information
echo -e "\n[SYSTEM INFO]" | tee -a $LOG_FILE
uname -a | tee -a $LOG_FILE
uptime | tee -a $LOG_FILE

# CPU and Memory
echo -e "\n[CPU & MEMORY]" | tee -a $LOG_FILE
top -l 1 -n 0 | grep "CPU usage\|PhysMem" | tee -a $LOG_FILE
free -h 2>/dev/null || vm_stat | tee -a $LOG_FILE

# Disk Space
echo -e "\n[DISK USAGE]" | tee -a $LOG_FILE
df -h | tee -a $LOG_FILE

# Disk I/O
echo -e "\n[DISK I/O]" | tee -a $LOG_FILE
iostat 1 1 2>/dev/null | tee -a $LOG_FILE || echo "iostat not available" | tee -a $LOG_FILE

# Boomi Process Check
echo -e "\n[BOOMI PROCESSES]" | tee -a $LOG_FILE
ps aux | grep -i boomi | grep -v grep | tee -a $LOG_FILE
if [ $? -ne 0 ]; then
    echo "WARNING: No Boomi processes found" | tee -a $LOG_FILE
fi

# Java Process Check
echo -e "\n[JAVA PROCESSES]" | tee -a $LOG_FILE
ps aux | grep java | grep -v grep | tee -a $LOG_FILE

# Network Connectivity
echo -e "\n[NETWORK CONNECTIVITY]" | tee -a $LOG_FILE
echo "Testing Boomi platform connectivity..." | tee -a $LOG_FILE
curl -I --connect-timeout 10 https://platform.boomi.com 2>&1 | head -5 | tee -a $LOG_FILE

# Port Checks
echo -e "\n[PORT CHECKS]" | tee -a $LOG_FILE
for port in 443 9090 9093; do
    nc -z platform.boomi.com $port 2>/dev/null && echo "Port $port: OPEN" || echo "Port $port: CLOSED"
done | tee -a $LOG_FILE

# DNS Resolution
echo -e "\n[DNS RESOLUTION]" | tee -a $LOG_FILE
nslookup platform.boomi.com | tee -a $LOG_FILE

# Boomi Directory Check
echo -e "\n[BOOMI DIRECTORIES]" | tee -a $LOG_FILE
if [ -d "$BOOMI_HOME" ]; then
    echo "Boomi home: $BOOMI_HOME" | tee -a $LOG_FILE
    ls -la "$BOOMI_HOME" | tee -a $LOG_FILE
    
    # Check disk usage of Boomi directory
    du -sh "$BOOMI_HOME" 2>/dev/null | tee -a $LOG_FILE
    
    # Log files check
    if [ -d "$BOOMI_HOME/logs" ]; then
        echo -e "\n[LOG FILES]" | tee -a $LOG_FILE
        ls -lah "$BOOMI_HOME/logs/" | tee -a $LOG_FILE
        
        # Recent errors in logs
        echo -e "\n[RECENT ERRORS]" | tee -a $LOG_FILE
        find "$BOOMI_HOME/logs" -name "*.log" -mtime -1 -exec grep -l "ERROR\|FATAL\|Exception" {} \; | head -5 | while read logfile; do
            echo "Errors in $logfile:" | tee -a $LOG_FILE
            tail -20 "$logfile" | grep "ERROR\|FATAL\|Exception" | tail -5 | tee -a $LOG_FILE
        done
    fi
    
    # Work directory check
    if [ -d "$BOOMI_HOME/work" ]; then
        echo -e "\n[WORK DIRECTORY]" | tee -a $LOG_FILE
        du -sh "$BOOMI_HOME/work" | tee -a $LOG_FILE
        find "$BOOMI_HOME/work" -type f -mtime -1 | wc -l | xargs echo "Recent files in work dir:" | tee -a $LOG_FILE
    fi
else
    echo "WARNING: Boomi home directory not found at $BOOMI_HOME" | tee -a $LOG_FILE
fi

# File Descriptors
echo -e "\n[FILE DESCRIPTORS]" | tee -a $LOG_FILE
ulimit -n | xargs echo "Max file descriptors:" | tee -a $LOG_FILE
lsof | wc -l | xargs echo "Current open files:" | tee -a $LOG_FILE

# Load Average
echo -e "\n[LOAD AVERAGE]" | tee -a $LOG_FILE
cat /proc/loadavg 2>/dev/null || uptime | awk '{print $10,$11,$12}' | tee -a $LOG_FILE

# Temp Directory Space
echo -e "\n[TEMP SPACE]" | tee -a $LOG_FILE
df -h /tmp | tee -a $LOG_FILE

# Certificate Check (if applicable)
echo -e "\n[SSL CERTIFICATE]" | tee -a $LOG_FILE
echo | openssl s_client -connect platform.boomi.com:443 2>/dev/null | openssl x509 -noout -dates 2>/dev/null | tee -a $LOG_FILE

# Summary
echo -e "\n[HEALTH SUMMARY]" | tee -a $LOG_FILE
echo "Health check completed at $(date)" | tee -a $LOG_FILE
echo "Log saved to: $LOG_FILE" | tee -a $LOG_FILE

# Check for critical issues
CRITICAL_ISSUES=0
if ! ps aux | grep -i boomi | grep -v grep > /dev/null; then
    echo "CRITICAL: Boomi process not running" | tee -a $LOG_FILE
    CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
fi

if ! curl -I --connect-timeout 5 https://platform.boomi.com > /dev/null 2>&1; then
    echo "CRITICAL: Cannot reach Boomi platform" | tee -a $LOG_FILE
    CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
fi

DISK_USAGE=$(df / | tail -1 | awk '{print $5}' | sed 's/%//')
if [ "$DISK_USAGE" -gt 90 ]; then
    echo "CRITICAL: Disk usage above 90%" | tee -a $LOG_FILE
    CRITICAL_ISSUES=$((CRITICAL_ISSUES + 1))
fi

echo "Critical issues found: $CRITICAL_ISSUES" | tee -a $LOG_FILE
exit $CRITICAL_ISSUES