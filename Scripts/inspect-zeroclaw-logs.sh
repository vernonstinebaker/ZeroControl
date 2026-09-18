#!/bin/bash
# ZeroClaw Log Inspection Helper
# Tailored for the known deployments:
#   - Radxa: user-level systemd (zeroclaw.service)
#   - vdsmini: docker compose (service name likely "zeroclaw")

set -e

echo "=== ZeroClaw Diagnostic Script ==="
echo "Hostname: $(hostname)"
echo "Date:     $(date -Iseconds)"
echo

echo "=== 1. Process check ==="
ps aux | grep -iE '[z]eroclaw|[z]ero.claw' | grep -v grep || echo "(no zeroclaw process visible via ps)"

echo
echo "=== 2. RADXA - User-level systemd (most likely here) ==="
if systemctl --user list-units --type=service | grep -q zeroclaw; then
    echo "--- systemctl --user status zeroclaw ---"
    systemctl --user status zeroclaw --no-pager || true

    echo
    echo "--- journalctl --user -u zeroclaw (last 400 lines, last 4 hours) ---"
    journalctl --user -u zeroclaw -n 400 --no-pager --since "4 hours ago" 2>/dev/null | tail -300 || true

    echo
    echo "--- Service file ---"
    cat ~/.config/systemd/user/zeroclaw.service 2>/dev/null || echo "Could not read ~/.config/systemd/user/zeroclaw.service"
else
    echo "No user-level zeroclaw service detected on this machine."
fi

echo
echo "=== 3. DOCKER COMPOSE (most likely on vdsmini) ==="
if command -v docker >/dev/null 2>&1; then
    echo "Docker is available."

    # Try common docker compose locations / project names
    for dir in ~ /opt/zeroclaw /srv/zeroclaw /home/* /root; do
        if [ -f "$dir/docker-compose.yml" ] || [ -f "$dir/docker-compose.yaml" ]; then
            echo
            echo "Found compose file in: $dir"
            (cd "$dir" && docker compose ps 2>/dev/null || docker-compose ps 2>/dev/null || true)

            echo
            echo "Recent logs (tail 300):"
            (cd "$dir" && docker compose logs --tail 300 --timestamps zeroclaw 2>/dev/null) || \
            (cd "$dir" && docker compose logs --tail 300 --timestamps 2>/dev/null | head -400) || \
            (cd "$dir" && docker-compose logs --tail 300 --timestamps zeroclaw 2>/dev/null) || true
        fi
    done

    # Generic container search
    echo
    echo "All containers containing 'zero' or 'claw':"
    docker ps -a --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep -iE 'zero|claw' || docker ps --format "table {{.Names}}\t{{.Status}}"

    echo
    echo "Trying docker compose logs at current directory (if you're in the project):"
    docker compose logs --tail 200 --timestamps zeroclaw 2>/dev/null || docker compose logs --tail 200 --timestamps 2>/dev/null | tail -150 || true
else
    echo "Docker not found on PATH"
fi

echo
echo "=== 4. Binary & environment ==="
which zeroclaw 2>/dev/null || find / -name zeroclaw -type f 2>/dev/null | head -5 || echo "Could not locate zeroclaw binary easily"

echo
echo "=== 5. Recent filesystem logs (last 24h) ==="
sudo find /var/log /opt /srv /home /root -type f \( -name "*.log" -o -name "*zeroclaw*" -o -name "*zero*claw*" \) -mmin -1440 2>/dev/null | head -20 || echo "No obvious recent log files found in common places"

echo
echo "=== Done ==="
echo "Please paste the interesting parts (especially journalctl and docker compose logs sections)."
