#!/bin/bash
# Prova il ciclo completo con agenti finti (nessun consumo di abbonamenti). Dura pochi secondi.
set -u
DUO="$(cd "$(dirname "$0")/.." && pwd)/duo"
T=$(mktemp -d); P="$T/prova$$"; S="duo-prova$$"; fail=0
# server tmux separato: le sessioni vere non vengono toccate
export TMUX_TMPDIR="$T"; unset TMUX TMUX_PANE
trap 'tmux -L fuori kill-server 2>/dev/null; tmux kill-server 2>/dev/null; rm -rf "$T"' EXIT
unset DUO_AGENT DUO_DIR GIT_CONFIG_PARAMETERS
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
ok()  { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
no()  { if eval "$2"; then echo "FAIL $1"; fail=1; else echo "ok   $1"; fi; }
till(){ for _ in $(seq 100); do eval "$2" && { echo "ok   $1"; return; }; sleep 0.1; done; echo "FAIL $1 (tempo scaduto)"; fail=1; }
as()  { local a=$1; shift; (cd "$P-duo/$a" && env DUO_AGENT=$a DUO_DIR="$P/.duo" GIT_CONFIG_PARAMETERS="'core.hooksPath'='$(dirname "$DUO")/hooks'" "$@"); }
u()   { (cd "$P" && "$DUO" "$@"); }

mkdir -p "$T/bin" "$P"/{api,web}
printf '#!/bin/sh\necho "agente finto pronto"\nexec cat\n' | tee "$T/bin/claude" > "$T/bin/codex"; chmod +x "$T/bin/"*
cd "$P" && git init -q -b main && echo SEGRETO > .env && echo .env > .gitignore && touch api/a web/w && git add -A && git commit -qm init
PATH="$T/bin:$PATH" u start --claude "backend: api/ + git" --codex "frontend: web/, App-*/" --link .env --detach >/dev/null
ok "worktree creati"            '[ -d "$P-duo/claude" ] && [ -d "$P-duo/codex" ]'
[ $fail = 0 ] || exit 1
ok ".env collegato e ignorato"  'grep -q SEGRETO "$P-duo/codex/.env" && [ -z "$(git -C "$P-duo/codex" status --porcelain)" ]'
ok "repo principale pulito"     '[ -z "$(git -C "$P" status --porcelain)" ]'

ok "aree con jolly"            'python3 - "$DUO" <<<"import sys,importlib.machinery as m
d=m.SourceFileLoader(\"duo\",sys.argv[1]).load_module()
s=dict(roles=dict(claude=dict(paths=[\"app\"]),codex=dict(paths=[\"App-*\"])))
o=lambda f:d.area_owner(s,f)
assert [o(\"App-x1/a/b\"),o(\"app/x\"),o(\"applicazione/x\"),o(\"x/App-1/a\")]==[\"codex\",\"claude\",None,None]"'
as claude "$DUO" task "pagina" --body "crea web/p" >/dev/null
till "messaggio consegnato"     'tmux capture-pane -p -t "$S:duo.1" | grep -q "duo m1"'
no "claude non prende compiti di codex" 'as claude "$DUO" claim 1 2>/dev/null'
as codex "$DUO" claim 1 >/dev/null; echo p > "$P-duo/codex/web/p"; echo x > "$P-duo/codex/api/x"
ok "sconfinamento segnalato"    'as codex "$DUO" deliver 1 -m fatto | grep -q "Fuori area: api/x"'
no "non approva il proprio lavoro" 'as codex "$DUO" approve 1 2>/dev/null'
ok "diff mostra i file nuovi"   'as claude "$DUO" diff 1 | grep -q "web/p"'
as claude "$DUO" reject 1 -m "togli api/x" >/dev/null; rm "$P-duo/codex/api/x"
as codex "$DUO" deliver 1 -m ok >/dev/null
no "commit senza approvazione"  'as claude "$DUO" commit 1 -m no >/dev/null'
as claude "$DUO" approve 1 >/dev/null
no "commit da chi non ha git"   'as codex "$DUO" commit 1 -m no >/dev/null'
no "git commit diretto di codex" 'as codex git commit -q --no-verify --allow-empty -m x 2>/dev/null'
no "git branch di codex"        'as codex git branch altro 2>/dev/null'
ok "git status di codex"        'as codex git status >/dev/null'
no "claude non tocca main"      'as claude git -C "$P" commit -q --no-verify --allow-empty -m x 2>/dev/null'
git init -q --bare "$T/remoto"
no "push da agente"             'as claude git push -q "$T/remoto" duo/claude 2>/dev/null'
ok "commit approvato"           'as claude "$DUO" commit 1 -m "pagina" | grep -q OK'
till "allineamento a claude"    '[ -f "$P-duo/claude/web/p" ]'

u pause >/dev/null; u send codex "ciao pausa" >/dev/null; sleep 2.5
no "in pausa non consegna"      'tmux capture-pane -p -t "$S:duo.1" | grep -q "ciao pausa"'
u resume; till "ripresa"        'tmux capture-pane -p -t "$S:duo.1" | grep -q "ciao pausa"'

tmux send-keys -t "$S:duo.0" "❯ 1. Yes" Enter; u send claude "durante permesso" >/dev/null; sleep 2.5
no "non scrive in una richiesta di permesso" 'tmux capture-pane -p -t "$S:duo.0" | grep -q "durante permesso"'

u task giri --build codex >/dev/null; as codex "$DUO" claim 2 >/dev/null
for i in 1 2 3; do echo $i > "$P-duo/codex/web/g"; as codex "$DUO" deliver 2 -m g >/dev/null; as claude "$DUO" reject 2 -m no >/dev/null; done
ok "blocco dopo 3 giri"         'u status | grep -q "002 blocked"'
no "agente non sblocca"         'as codex "$DUO" unblock 2 -m x 2>/dev/null'
u unblock 2 -m "va bene" >/dev/null; as codex "$DUO" deliver 2 -m g >/dev/null; echo dopo > "$P-duo/codex/web/g"
as claude "$DUO" approve 2 >/dev/null
ok "modifica dopo la consegna"  'u status | grep -q "002 doing"'
u cancel 2 >/dev/null; rm "$P-duo/codex/web/g"

no "agente non fa merge"        'as claude "$DUO" merge -y 2>/dev/null'
u merge -y >/dev/null; ok "merge utente" '[ -f "$P/web/p" ]'
u roles --claude "revisiona" --codex "tutto + git" >/dev/null
ok "ruoli cambiati"             '[ "$(cat "$P/.duo/git_owner")" = codex ]'
u stop >/dev/null
no "stop chiude la sessione"    'tmux has-session -t "=$S" 2>/dev/null'

# Ctrl-b Q con un vero client: duo gira dentro un secondo tmux, a cui si mandano i tasti
PATH="$T/bin:$PATH" u start --detach >/dev/null
tmux new-session -d -s altra cat
key() { tmux -L fuori send-keys -t f "$@"; }
vedo() { tmux -L fuori capture-pane -p -t f | grep -q "$1"; }
tmux -L fuori new-session -d -s f -x 160 -y 50 "env -u TMUX tmux attach -t '$S'"
till "promemoria nella barra"   'vedo "Ctrl-b Q: chiudi"'
key C-b Q; till "Q chiede conferma" 'vedo "Chiudere duo?"'
key n; sleep 0.5
ok "n non chiude"               'tmux has-session -t "=$S"'
key C-b Q; till "Q richiede conferma" 'vedo "Chiudere duo?"'
key y; till "y chiude duo"      '! tmux has-session -t "=$S" 2>/dev/null'
tmux -L fuori new-session -d -s g -x 160 -y 50 "env -u TMUX tmux attach -t altra"; sleep 0.5
tmux -L fuori send-keys -t g C-b Q; sleep 0.3; tmux -L fuori send-keys -t g y; sleep 0.3
ok "Q non chiude altre sessioni" 'tmux has-session -t "=altra"'
rm "$P-duo/"*/.env
ok "clean"                      'u clean >/dev/null && [ ! -e "$P-duo" ] && [ -f "$P/web/p" ]'
exit $fail
