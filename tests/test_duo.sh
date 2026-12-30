#!/bin/bash
# Runs the full cycle with fake agents (no subscription is consumed).
# Without arguments every section runs in parallel, each in its own project and tmux server.
# To run one: tests/test_duo.sh flow|messages|rounds|keys|updates
# shellcheck disable=SC2016,SC2317,SC2329  # conditions are run by eval, sections are called by name
set -u
SECTIONS="flow messages rounds keys updates"
if [ $# = 0 ]; then
  out=$(mktemp -d); trap 'rm -rf "$out"' EXIT; fail=0; pids=""
  for x in $SECTIONS; do "$0" "$x" > "$out/$x" 2>&1 & pids="$pids $x:$!"; done
  for x in $pids; do
    wait "${x#*:}" || { fail=1; echo "FAILED SECTION: ${x%:*}"; }
    echo "== ${x%:*}"; cat "$out/${x%:*}"
  done
  exit $fail
fi

DUO="$(cd "$(dirname "$0")/.." && pwd)/duo"
T=$(mktemp -d); P="$T/test$$"; S="duo-test$$"; fail=0
# separate tmux server: real sessions are not touched
export TMUX_TMPDIR="$T"; unset TMUX TMUX_PANE
export DUO_NO_UPDATE_CHECK=1 XDG_CACHE_HOME="$T/cache"   # no network
trap 'tmux -L outer kill-server 2>/dev/null; tmux kill-server 2>/dev/null; rm -rf "$T"' EXIT
unset DUO_AGENT DUO_DIR GIT_CONFIG_PARAMETERS
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
ok()  { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
no()  { if eval "$2"; then echo "FAIL $1"; fail=1; else echo "ok   $1"; fi; }
till(){ for _ in $(seq 100); do eval "$2" && { echo "ok   $1"; return; }; sleep 0.1; done; echo "FAIL $1 (timed out)"; fail=1; }
as()  { local a=$1; shift; (cd "$P-duo/$a" && env DUO_AGENT="$a" DUO_DIR="$P/.duo" GIT_CONFIG_PARAMETERS="'core.hooksPath'='$(dirname "$DUO")/hooks'" "$@"); }
u()   { (cd "$P" && "$DUO" "$@"); }
pane(){ tmux capture-pane -p -t "$S:duo.$1"; }

mkdir -p "$T/bin" "$P"/{api,web}
printf '#!/bin/sh\necho "fake agent ready"\nexec cat\n' | tee "$T/bin/claude" > "$T/bin/codex"; chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH"
cd "$P" && git init -q -b main && echo SECRET > .env && echo .env > .gitignore && touch api/a web/w && git add -A && git commit -qm init
u start --claude "backend: api/ + git" --codex "frontend: web/, App-*/" --link .env --detach >/dev/null
ok "worktrees created"          '[ -d "$P-duo/claude" ] && [ -d "$P-duo/codex" ]'
[ $fail = 0 ] || exit 1

flow() {
  ok ".env linked and ignored"    'grep -q SECRET "$P-duo/codex/.env" && [ -z "$(git -C "$P-duo/codex" status --porcelain)" ]'
  ok "main repository clean"      '[ -z "$(git -C "$P" status --porcelain)" ]'
  ok "areas with wildcards"       'python3 - "$DUO" <<<"import sys,types
d=types.ModuleType(\"duo\"); d.__file__=sys.argv[1]
exec(compile(open(sys.argv[1]).read(),sys.argv[1],\"exec\"),d.__dict__)
s=dict(roles=dict(claude=dict(paths=[\"app\"]),codex=dict(paths=[\"App-*\"])))
o=lambda f:d.area_owner(s,f)
assert [o(\"App-x1/a/b\"),o(\"app/x\"),o(\"application/x\"),o(\"x/App-1/a\")]==[\"codex\",\"claude\",None,None]"'
  as claude "$DUO" task "page" --body "create web/p" >/dev/null
  till "message delivered"        'pane 1 | grep -q "duo m1"'
  no "claude cannot claim codex tasks" 'as claude "$DUO" claim 1 2>/dev/null'
  as codex "$DUO" claim 1 >/dev/null; echo p > "$P-duo/codex/web/p"; echo x > "$P-duo/codex/api/x"
  ok "out-of-area change reported" 'as codex "$DUO" deliver 1 -m done | grep -q "Out of area: api/x"'
  no "no approving own work"      'as codex "$DUO" approve 1 2>/dev/null'
  ok "diff shows new files"       'as claude "$DUO" diff 1 | grep -q "web/p"'
  as claude "$DUO" reject 1 -m "remove api/x" >/dev/null; rm "$P-duo/codex/api/x"
  as codex "$DUO" deliver 1 -m ok >/dev/null
  no "no commit without approval" 'as claude "$DUO" commit 1 -m no >/dev/null'
  as claude "$DUO" approve 1 >/dev/null
  no "no commit without git role" 'as codex "$DUO" commit 1 -m no >/dev/null'
  no "no direct git commit by codex" 'as codex git commit -q --no-verify --allow-empty -m x 2>/dev/null'
  no "no git branch by codex"     'as codex git branch other 2>/dev/null'
  ok "git status by codex"        'as codex git status >/dev/null'
  no "claude cannot touch main"   'as claude git -C "$P" commit -q --no-verify --allow-empty -m x 2>/dev/null'
  git init -q --bare "$T/remote"
  no "no push by an agent"        'as claude git push -q "$T/remote" duo/claude 2>/dev/null'
  ok "approved commit"            'as claude "$DUO" commit 1 -m "page" | grep -q OK'
  no "no extra approval notice when an agent commits" 'grep -rq "approved by" "$P/.duo/log.txt" "$P/.duo/queue"'
  till "claude realigned"         '[ -f "$P-duo/claude/web/p" ]'
  no "no merge by an agent"       'as claude "$DUO" merge -y 2>/dev/null'
  u merge -y >/dev/null; ok "merge by the user" '[ -f "$P/web/p" ]'
  u roles --claude "reviews" --codex "everything + git" >/dev/null
  ok "roles changed"              '[ "$(cat "$P/.duo/git_owner")" = codex ]'
  u stop >/dev/null
  no "stop closes the session"    'tmux has-session -t "=$S" 2>/dev/null'
  # state saved by the Italian-only version
  python3 - "$P/.duo/state.json" <<<'import json,sys
f=sys.argv[1]; s=json.load(open(f)); s["git"]="utente"; s["tasks"]["001"]["reviewer"]="nessuno"; json.dump(s,open(f,"w"))'
  u start --detach >/dev/null
  ok "restart reads old state"    'tmux has-session -t "=$S" && [ "$(cat "$P/.duo/git_owner")" = user ] && u status -a | grep -q "codex→none"'
  u stop >/dev/null; rm "$P-duo/"*/.env; u send codex "stale" >/dev/null
  ok "clean"                      'u clean >/dev/null && [ ! -e "$P-duo" ] && [ -f "$P/web/p" ]'
  ok "clean drops queued messages" '[ -z "$(ls "$P/.duo/queue" 2>/dev/null)" ]'
  PATH="$T/bin:$PATH" u start --detach >/dev/null
  ok "start after clean"          'tmux has-session -t "=$S" && [ -d "$P/.duo/queue" ]'
}

messages() {
  till "agent ready"              'pane 1 | grep -q "fake agent ready"'
  u pause >/dev/null; u send codex "hello pause" >/dev/null; sleep 2.5
  no "nothing delivered while paused" 'pane 1 | grep -q "hello pause"'
  u resume; till "resumed"        'pane 1 | grep -q "hello pause"'
  tmux send-keys -t "$S:duo.0" "❯ 1. Yes" Enter; u send claude "during prompt" >/dev/null; sleep 2.5
  no "does not write into a permission prompt" 'pane 0 | grep -q "during prompt"'
  # an agent that exits leaves a dead pane: going back in reopens it, without touching the other
  dead() { [ "$(tmux display-message -p -t "$S:duo.$1" "#{pane_dead}")" = 1 ]; }
  pid()  { tmux display-message -p -t "$S:duo.$1" "#{pane_pid}"; }
  # shellcheck disable=SC2034  # used by eval
  other=$(pid 1)
  tmux send-keys -t "$S:duo.0" C-d; till "claude exited" 'dead 0'
  as codex "$DUO" attach >/dev/null
  ok "an agent does not reopen the other" 'dead 0'
  u start --detach >/dev/null
  no "start reopens an exited agent" 'dead 0'
  ok "reopened with its conversation" 'tmux display-message -p -t "$S:duo.0" "#{pane_start_command}" | grep -q -- "--continue"'
  ok "the running agent is left alone" '[ "$(pid 1)" = "$other" ]'
  tmux send-keys -t "$S:duo.1" C-d; till "codex exited" 'dead 1'
  u attach >/dev/null
  no "attach reopens an exited agent" 'dead 1'
  # when the user makes the commits, the builder must still hear about the approval
  u roles --git user >/dev/null; u task "notify" --build codex >/dev/null
  as codex "$DUO" claim 1 >/dev/null; echo n > "$P-duo/codex/web/n"; as codex "$DUO" deliver 1 -m n >/dev/null
  as claude "$DUO" approve 1 >/dev/null
  till "builder told of the approval" 'grep -q "→ codex: .*Task 001 approved by claude" "$P/.duo/log.txt"'
  ok "user told of the approval"  'grep -q "FOR YOU: Task 001 approved" "$P/.duo/log.txt"'
}

rounds() {
  u task rounds --build codex >/dev/null; as codex "$DUO" claim 1 >/dev/null
  for i in 1 2 3; do echo "$i" > "$P-duo/codex/web/g"; as codex "$DUO" deliver 1 -m g >/dev/null; as claude "$DUO" reject 1 -m no >/dev/null; done
  ok "blocked after 3 rounds"     'u status | grep -q "001 blocked"'
  no "an agent cannot unblock"    'as codex "$DUO" unblock 1 -m x 2>/dev/null'
  u unblock 1 -m "fine" >/dev/null; as codex "$DUO" deliver 1 -m g >/dev/null; echo later > "$P-duo/codex/web/g"
  as claude "$DUO" approve 1 >/dev/null
  ok "change after delivery"      'u status | grep -q "001 doing"'
  u cancel 1 >/dev/null
  ok "cancelled"                  'u status -a | grep -q "001 cancelled"'
  # the coordinator pane must stay readable in terminals smaller than the initial 50 rows
  for h in 36 24; do
    tmux -L outer new-session -d -s "h$h" -x 120 -y "$h" "env -u TMUX tmux attach -t '$S'"
    till "coordinator readable in $h rows" '[ "$(tmux display-message -p -t "$S:duo.0" "#{window_height}")" -lt '"$h"' ] && [ "$(tmux display-message -p -t "$S:duo.2" "#{pane_height}")" -ge 4 ]'
    tmux -L outer kill-session -t "h$h"
  done
  # on the very first start the coordinator can run before anything has been logged
  u stop >/dev/null; rm "$P/.duo/log.txt"
  ok "coordinator starts without a log" '(cd "$P" && timeout 2 "$DUO" _daemon >/dev/null 2>&1); [ $? = 124 ]'
  # start resumes both conversations, start --new opens new ones but keeps tasks and roles
  cmd() { tmux display-message -p -t "$S:duo.$1" "#{pane_start_command}"; }
  u start --detach >/dev/null
  ok "start resumes both"         'cmd 0 | grep -q -- "--continue" && cmd 1 | grep -q "resume --last"'
  no "start --new refused while running" 'u start --new --detach >/dev/null 2>&1'
  ok "the session is left alone"  'cmd 0 | grep -q -- "--continue"'
  u stop >/dev/null; u start --new --detach >/dev/null
  ok "start --new opens new conversations" 'cmd 0 | grep -q "duo next" && cmd 1 | grep -q "duo next" && ! { cmd 0; cmd 1; } | grep -qE -- "--continue|resume --last"'
  ok "start --new keeps tasks and roles" 'u status -a | grep -q "001 cancelled" && u roles | grep -q "backend: api/"'
}

# Ctrl-b Q with a real client: duo runs inside a second tmux, which receives the keys
keys() {
  key() { tmux -L outer send-keys -t f "$@"; }
  see() { tmux -L outer capture-pane -p -t f | grep -q "$1"; }
  tmux new-session -d -s other cat
  tmux -L outer new-session -d -s keep cat   # the outer server must survive when f closes
  tmux -L outer new-session -d -s f -x 160 -y 50 "env -u TMUX tmux attach -t '$S'"
  till "reminder in the status bar" 'see "Ctrl-b Q: quit"'
  key C-b Q; till "Q asks for confirmation" 'see "Quit duo?"'
  key n; sleep 0.5
  ok "n does not quit"            'tmux has-session -t "=$S"'
  key C-b Q; till "Q asks again"  'see "Quit duo?"'
  key y; till "y quits duo"       '! tmux has-session -t "=$S" 2>/dev/null'
  tmux -L outer new-session -d -s g -x 160 -y 50 "env -u TMUX tmux attach -t other"; sleep 0.5
  tmux -L outer send-keys -t g C-b Q
  till "Q outside duo only shows a note" 'tmux -L outer capture-pane -p -t g | grep -q "Not in a duo session"'
  tmux -L outer send-keys -t g y; sleep 0.3
  ok "Q does not close other sessions" 'tmux has-session -t "=other"'
}

# the public repository is replaced by a local one, through git's insteadOf
updates() {
  ok "opt-out reaches the coordinator" 'tmux display-message -p -t "$S:duo.2" "#{pane_start_command}" | grep -q DUO_NO_UPDATE_CHECK=1'
  u stop >/dev/null
  export GIT_CONFIG_GLOBAL="$T/gitconfig"
  git config --global "url.file://$T/pub.insteadOf" https://github.com/downlevel/duo-agent.git
  notice() { rm -f "$P/.duo/log.txt"; (cd "$P" && timeout 3 "$DUO" _daemon 2>&1); }
  pub()    { git -C "$P" push -q "$T/pub" "main:refs/tags/$1"; }
  git init -q --bare "$T/pub"; pub v0.0.9; pub v99.0.0-rc1
  no "opt-out: no notice, no request" 'notice | grep -q "is available" || [ -e "$T/cache" ]'
  unset DUO_NO_UPDATE_CHECK
  no "no notice when up to date"  'notice | grep -q "is available"'
  ok "the check is remembered"    'grep -q "0.0.9" "$T/cache/duo/update.json"'
  pub v99.2.0; pub v99.10.0
  no "asks at most once a day"    'notice | grep -q "is available"'
  rm -r "$T/cache"
  ok "notice of the newest version" 'notice | grep -q "duo 99.10.0 is available (you have .*): git -C .* pull"'
  mv "$T/pub" "$T/gone"
  ok "notice repeated from memory" 'notice | grep -q "duo 99.10.0 is available"'
  rm -r "$T/cache"
  ok "silent without a network"   '[ -z "$(notice)" ] && [ -e "$T/cache/duo/update.json" ]'
}

case " $SECTIONS " in *" $1 "*) "$1" ;; *) echo "unknown section: $1"; exit 2 ;; esac
exit $fail
