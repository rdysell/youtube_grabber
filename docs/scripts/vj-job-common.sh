# Shared helpers for youtube-vj / convert-vj / convert-vj-splits (status, stop, progress).
VJ_CACHE="${VJ_CACHE:-${HOME}/.cache/yt-dlp}"

vj_pid_file() { echo "${VJ_CACHE}/$1.pid"; }
vj_state_file() { echo "${VJ_CACHE}/$1.state"; }

# Serialize state updates so a once-a-second progress write cannot drop STOP_AFTER.
vj_state_lock() {
  local lock="${VJ_CACHE}/$1.state.lock" i=0
  mkdir -p "$VJ_CACHE"
  while ! mkdir "$lock" 2>/dev/null; do
    i=$((i + 1))
    if [[ "$i" -ge 20 ]]; then
      rm -rf "$lock"
      i=0
    fi
    sleep 0.05
  done
}

vj_state_unlock() {
  rmdir "${VJ_CACHE}/$1.state.lock" 2>/dev/null || true
}

# Values may contain spaces and slashes (file paths). Avoid sed metacharacters.
vj_state_set() {
  local job="$1" key="$2" val="$3" f tmp status=0
  vj_state_lock "$job"
  f=$(vj_state_file "$job")
  mkdir -p "$VJ_CACHE"
  touch "$f"
  tmp="${f}.tmp.$$"
  grep -v "^${key}=" "$f" >"$tmp" || true
  printf '%s=%s\n' "$key" "$val" >>"$tmp" || status=1
  mv -f "$tmp" "$f" || status=1
  vj_state_unlock "$job"
  return "$status"
}

vj_state_get() {
  local job="$1" key="$2" f val
  f=$(vj_state_file "$job")
  if [[ ! -f "$f" ]]; then
    return 0
  fi
  val=$(grep "^${key}=" "$f" 2>/dev/null | tail -1 | cut -d= -f2- || true)
  printf '%s' "$val"
}

# "VJ 20s split" when this run (or the last one) asked for 20-second clips.
vj_splits_label() {
  local sec="${VJ_SPLIT_SEGMENT_SEC:-}"
  if [[ ! "$sec" =~ ^[0-9]+$ ]]; then
    sec=$(vj_state_get convert-vj-splits SEGMENT_SEC)
  fi
  if [[ ! "$sec" =~ ^[0-9]+$ ]]; then
    sec=55
  fi
  printf 'VJ %ss split' "$sec"
}

vj_job_running_pid() {
  local job="$1" pf pid
  pf=$(vj_pid_file "$job")
  [[ -f "$pf" ]] || return 1
  pid=$(<"$pf")
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null || return 1
  echo "$pid"
}

vj_job_acquire_pid() {
  local job="$1" running
  mkdir -p "$VJ_CACHE"
  if running=$(vj_job_running_pid "$job"); then
    echo "Already running (pid ${running}). Use: make ${job}-stop" >&2
    exit 1
  fi
  rm -f "$(vj_pid_file "$job")"
  echo $$ >"$(vj_pid_file "$job")"
  trap "rm -f '$(vj_pid_file "$job")'" EXIT
}

vj_kill_tree() {
  local pid="$1" child
  [[ -n "$pid" ]] || return 0
  for child in $(pgrep -P "$pid" 2>/dev/null); do
    vj_kill_tree "$child"
  done
  kill "$pid" 2>/dev/null || true
}

vj_job_stop() {
  local job="$1" pid
  pid=$(vj_job_running_pid "$job" || true)
  if [[ -z "$pid" ]]; then
    echo "${job}: not running"
    rm -f "$(vj_pid_file "$job")"
    return 0
  fi
  echo "Stopping ${job} (pid ${pid}) and child processes..."
  vj_kill_tree "$pid"
  sleep 2
  if kill -0 "$pid" 2>/dev/null; then
    kill -9 "$pid" 2>/dev/null || true
  fi
  rm -f "$(vj_pid_file "$job")"
  vj_state_set "$job" PHASE "stopped"
  echo "${job}: stopped"
  case "$job" in
    youtube-vj)
      vj_print_summary "$job" "${VJ_CACHE}/vj-batch.log" "YouTube VJ batch"
      ;;
    youtube-vj-audio)
      vj_print_summary "$job" "${VJ_CACHE}/vj-batch-audio.log" "YouTube VJ batch (with audio)"
      ;;
    convert-vj)
      vj_print_summary "$job" "${VJ_CACHE}/convert-vj.log" "Local VJ convert"
      ;;
    convert-vj-splits)
      vj_print_summary "$job" "${VJ_CACHE}/convert-vj-splits.log" "$(vj_splits_label)"
      ;;
  esac
}

vj_print_status() {
  local job="$1" log="$2" label="$3"
  local pid total done pct phase current source_path output_path
  pid=$(vj_job_running_pid "$job" || true)
  total=$(vj_state_get "$job" TOTAL)
  done=$(vj_state_get "$job" DONE)
  phase=$(vj_state_get "$job" PHASE)
  current=$(vj_state_get "$job" CURRENT)

  echo "${label}"
  if [[ -n "$pid" ]]; then
    echo "  State:    RUNNING (pid ${pid})"
  else
    echo "  State:    not running"
  fi
  if [[ -n "$phase" ]]; then
    echo "  Phase:    ${phase}"
  fi
  if [[ -n "$total" && "$total" =~ ^[0-9]+$ ]]; then
    done=${done:-0}
    if [[ "$done" =~ ^[0-9]+$ && "$total" -gt 0 ]]; then
      pct=$((done * 100 / total))
      echo "  Progress: ${done}/${total} (${pct}%)"
    else
      echo "  Progress: ?/${total}"
    fi
  fi
  if [[ -n "$current" ]]; then
    echo "  Current:  ${current}"
  fi
  source_path=$(vj_state_get "$job" SOURCE)
  output_path=$(vj_state_get "$job" OUTPUT)
  if [[ -n "$source_path" ]]; then
    echo "  Source:   ${source_path}"
  fi
  if [[ -n "$output_path" ]]; then
    echo "  Output:   ${output_path}"
  fi
  echo "  Log:      ${log}"
  if [[ -f "$log" ]]; then
    echo "  --- log (last 8 job lines) ---"
    { grep -E '^\[20[0-9]{2}-|^(ENCODE|OK|SKIP|FAIL|ARCHIVE|Removed)' "$log" 2>/dev/null || tail -20 "$log"; } | tail -8 | sed 's/^/    /'
  fi
}

# Append timestamped line to log file only (keeps make youtube-vj quiet on the terminal).
vj_log() {
  local logfile="$1"
  shift
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >>"$logfile"
}

vj_print_job_banner() {
  local title="$1" status_make="$2" log="$3"
  echo "${title} running (output is in the log, not this terminal)."
  echo "  Status: ${status_make}"
  echo "  Log:    ${log}"
}

vj_stop_after_current_request() {
  local job="$1" label="$2" noun="${3:-item}"
  if ! vj_job_running_pid "$job" >/dev/null; then
    echo "${label}: not running."
    exit 1
  fi
  vj_state_set "$job" STOP_AFTER 1
  echo "${label}: will stop after the current ${noun} finishes."
}

# Ask the job process to stop itself before its children are killed, so it can
# keep finished work. Falls back to killing the tree if it does not exit.
vj_job_stop_graceful() {
  local job="$1" pid i
  pid=$(vj_job_running_pid "$job" || true)
  if [[ -z "$pid" ]]; then
    echo "${job}: not running"
    rm -f "$(vj_pid_file "$job")"
    return 0
  fi
  echo "Stopping ${job} (pid ${pid})..."
  kill -TERM "$pid" 2>/dev/null || true
  i=0
  while kill -0 "$pid" 2>/dev/null; do
    i=$((i + 1))
    if [[ "$i" -ge 15 ]]; then
      echo "Still running; killing child processes..."
      vj_kill_tree "$pid"
      sleep 0.5
      kill -KILL "$pid" 2>/dev/null || true
      break
    fi
    sleep 0.2
  done
  rm -f "$(vj_pid_file "$job")"
  vj_state_set "$job" PHASE "stopped"
  echo "${job}: stopped"
  case "$job" in
    convert-vj-splits)
      vj_print_summary "$job" "${VJ_CACHE}/convert-vj-splits.log" "$(vj_splits_label)"
      ;;
  esac
}

vj_maybe_stop_after_current() {
  local job="$1" log="$2" summary_title="$3"
  if [[ "$(vj_state_get "$job" STOP_AFTER)" != "1" ]]; then
    return 0
  fi
  vj_state_set "$job" STOP_AFTER 0
  vj_state_set "$job" PHASE "stopped_after_current"
  vj_state_set "$job" CURRENT ""
  {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] Stop-after-current: exiting before next item."
  } >>"$log"
  vj_print_summary "$job" "$log" "$summary_title"
  exit 0
}

vj_bump_done() {
  local job="$1" done total
  done=$(vj_state_get "$job" DONE)
  done=${done:-0}
  done=$((done + 1))
  vj_state_set "$job" DONE "$done"
  total=$(vj_state_get "$job" TOTAL)
  if [[ -n "$total" && "$total" =~ ^[0-9]+$ && "$done" -ge "$total" ]]; then
    vj_state_set "$job" PHASE "finished"
  fi
}

# Drop yt-dlp / encode leftovers in VJ_CACHE (keeps logs, state, pid, split-source markers).
vj_cleanup_cache_scrap() {
  local logfile="${1:-}" cache="$VJ_CACHE" f removed=0 pf pid
  [[ -d "$cache" ]] || return 0

  for pf in "$cache"/youtube-vj.pid "$cache"/youtube-vj-audio.pid "$cache"/convert-vj.pid "$cache"/convert-vj-splits.pid; do
    [[ -f "$pf" ]] || continue
    pid=$(tr -d '[:space:]' <"$pf" 2>/dev/null || true)
    if [[ -n "$pid" && "$pid" != "$$" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
  done

  while IFS= read -r -d '' f; do
    rm -f "$f" && removed=$((removed + 1))
  done < <(find "$cache" -maxdepth 1 -type f \( \
    -name '*.part' -o -name '*.ytdl' -o -name '*.temp' -o -name '*.tmp' -o -name '*.frag' \
    -o -name '*.mp4' -o -name '*.mkv' -o -name '*.webm' -o -name '*.m4a' -o -name '*.mov' \
    \) ! -name '*.log' -print0 2>/dev/null)

  if [[ "$removed" -gt 0 && -n "$logfile" ]]; then
    vj_log "$logfile" "Cache cleanup: removed ${removed} scrap file(s) from ${cache}"
  fi
}

# Short CLI report when a job finishes or is stopped (printed to stdout).
vj_print_summary() {
  local job="$1" log="$2" title="$3"
  local total done phase pct fails remain ok skip never

  total=$(vj_state_get "$job" TOTAL)
  done=$(vj_state_get "$job" DONE)
  phase=$(vj_state_get "$job" PHASE)
  fails=0
  ok=0
  skip=0
  never=0
  if [[ -f "$log" ]]; then
    fails=$(grep -cE '\] FAIL ' "$log" 2>/dev/null || true)
    ok=$(grep -cE '\] OK \[' "$log" 2>/dev/null || true)
    skip=$(grep -cE '\] SKIP ' "$log" 2>/dev/null || true)
    never=$(grep -cE '\] FAIL never started ' "$log" 2>/dev/null || true)
    fails=${fails:-0}
    ok=${ok:-0}
    skip=${skip:-0}
    never=${never:-0}
  fi

  {
    echo ""
    echo "── ${title} — summary ──"
    case "${phase}" in
      finished) echo "  Result:   completed" ;;
      stopped) echo "  Result:   stopped early" ;;
      stopped_after_current) echo "  Result:   stopped after current item" ;;
      *) echo "  Result:   ${phase:-done}" ;;
    esac
    if [[ -n "$total" && "$total" =~ ^[0-9]+$ ]]; then
      done=${done:-0}
      if [[ "$total" -gt 0 ]]; then
        pct=$((done * 100 / total))
        echo "  Progress: ${done}/${total} items (${pct}%)"
        remain=$((total - done))
        echo "  Log:      OK=${ok} SKIP=${skip} FAIL=${fails}"
        if [[ "$never" -gt 0 ]]; then
          echo "  Never started: ${never} (see FAIL never started lines)"
        fi
        if [[ "$remain" -gt 0 ]]; then
          echo "  Remaining: ${remain} item(s) not counted done (failed or not finished)"
        fi
      else
        echo "  Progress: 0 items in queue"
      fi
    fi
    if [[ "$fails" -gt 0 ]]; then
      echo "  Failures: ${fails} (grep FAIL in log)"
    fi
    echo "  Log file: ${log}"
    echo "  Status:   make ${job}-status"
    echo "────────────────────────────"
    echo ""
  } | {
    if [[ -t 1 ]]; then
      tee -a "$log"
    else
      cat >>"$log"
    fi
  }

  if [[ "$phase" == "finished" && "$fails" -eq 0 && "$never" -eq 0 ]]; then
    vj_cleanup_cache_scrap "$log"
  fi
}
