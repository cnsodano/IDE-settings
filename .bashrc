set -o vi
bind 'set show-mode-in-prompt on'
bind 'set vi-ins-mode-string "(I) \1\e[6 q\2"'
bind 'set vi-cmd-mode-string "(N) \1\e[2 q\2"'
# Git variables
out='@{u}...HEAD'
inc='HEAD...@{u}'

export PYTHONBREAKPOINT="pudb.set_trace"

# ---- code-server in a Docker Sandbox ----
DEVCODE_DIR="$HOME/.devcode"

devcode() {
  local box="${1:-devbox}"
  if ! sbx ls 2>/dev/null | awk -v b="$box" '$1==b' | grep -qi running; then
    echo "not started, start it with sbx exec -it $box bash"
    return 1
  fi
  ssh -o ExitOnForwardFailure=yes -L 8080:127.0.0.1:8080 "$box.sbx" 'code-server --bind-addr 127.0.0.1:8080 --auth password'
}

devcode-status() {
  local box="${1:-devbox}" pidfile="$DEVCODE_DIR/${1:-devbox}.pid"
  local state cs port="" pid="none" url="none"

  # Sandbox state: pull the status word from the sandbox's row in `sbx ls`
  state="$(sbx ls 2>/dev/null | awk -v b="$box" '$1==b' \
    | grep -oiE 'running|stopped|exited|created|paused|starting|stopping' | head -1)"
  [ -z "$state" ] && state="not found"

  if [ "$state" = "running" ]; then
    port="$(ssh "$box.sbx" '
      pids=$(pgrep -f "[c]ode-server" | paste -sd"|")
      [ -n "$pids" ] && ss -ltnpH 2>/dev/null | grep -E "pid=($pids)," | awk "{print \$4}" | sed "s/.*://" | sort -u | paste -sd,
    ' 2>/dev/null)"
  fi

  if [ -n "$port" ]; then
    cs="running (devcode-kill $box)"
  else
    cs="not running (devcode $box)"
    port="none"
  fi

  # Local terminal holding the tunnel
  if [ -f "$pidfile" ]; then
    read -r p lport < "$pidfile"
    if kill -0 "$p" 2>/dev/null; then pid="$p"; url="http://localhost:$lport"; else rm -f "$pidfile"; fi
  fi

  printf 'sandbox:     %s (%s) (sbx ls)\n' "$box" "$state"
  printf 'code-server: %s\n' "$cs"
  printf 'port:        %s (uvx portui)\n' "$port"
}

devcode-stop() {
  local box="${1:-devbox}"
  ssh "$box.sbx" 'pkill -f "[c]ode-server"; sleep 1; pkill -9 -f "[c]ode-server" 2>/dev/null; true'
  echo "code-server stopped in $box"
  read -r -p "Stop the sandbox $box as well? (y/n) " ans
  if [[ "$ans" =~ ^[Yy]$ ]]; then
    sbx stop "$box" && echo "$box stopped"
  fi
}