# duo

[English](README.md) | Italiano

Claude Code e Codex sullo stesso progetto, in due finestre affiancate, che si passano i compiti da soli.
Uno sviluppa, l'altro revisiona, e nulla viene committato finché chi revisiona non approva.

    cd ~/mio-progetto
    duo start --claude "backend: api/, db/ + git" --codex "frontend: web/"

![Codex sviluppa una piccola funzione, Claude Code la revisiona e fa il commit](docs/demo.gif)

*Una sessione vera di circa un minuto, a velocità doppia.*

Si apre tmux: Claude a sinistra, Codex a destra, sotto il registro del coordinatore. La seconda
finestra (`Ctrl-b n`) è una shell per te. `Ctrl-b d` esce lasciandoli al lavoro, `duo attach` rientra.
`Ctrl-b Q` (maiuscola) chiude tutto dopo una conferma, come `duo stop`; `duo start` riprende da lì.

I messaggi del comando sono in inglese; agli agenti viene chiesto di risponderti nella lingua in cui scrivi.

## Installazione
Servono Python 3.9+, git 2.31+, tmux (provato con 3.4) e i comandi `claude` e `codex` installati e con accesso già fatto.
Sviluppato e provato su Linux. macOS non è ancora stato provato: segnalazioni benvenute. Windows solo tramite WSL, anch'esso non provato.

    git clone https://github.com/downlevel/duo-agent.git
    ln -s "$PWD/duo-agent/duo" /usr/local/bin/duo    # può servire sudo

## Aggiornare
    git -C percorso/di/duo-agent pull

Quando esce una nuova versione, te lo dice il riquadro del coordinatore. duo non si aggiorna mai da solo.
Per saperlo legge i tag pubblici di questo repository al massimo una volta al giorno (`git ls-remote`), senza inviare nulla
su di te o sul progetto; GitHub vede il tuo indirizzo IP, come per ogni `git pull`. Per disattivarlo:
`export DUO_NO_UPDATE_CHECK=1` prima di `duo start`.

Le versioni fino alla 0.1.4 non hanno questo avviso. `duo --version` mostra la tua; per ricevere le notifiche da GitHub: *Watch → Custom → Releases*.

## Ruoli
- Testo libero (`"scrive il codice"`), aree (`"backend: api/, db/"`) e `+ git` per chi fa i commit.
- Le aree accettano jolly: `plugin-*/` copre anche le cartelle create in seguito.
- Senza `+ git` i commit li fai tu con `duo commit N -m "..."`.
- Si cambiano quando vuoi: `duo roles --claude "..." --codex "..." --git claude|codex|user` (`user` sei tu).
- Il controllo delle aree segnala gli sconfinamenti alla consegna, non li impedisce.

## Uso
Parla direttamente con uno dei due, oppure crea compiti:

    duo task "Login" --build codex --body "dettagli"

`todo → doing → review → approved → done`. Chi sviluppa non approva; dopo 3 respingimenti decidi tu.

| Comando | Cosa fa |
|---|---|
| `duo status`, `duo show N`, `duo diff N` | stato, storia, modifiche |
| `duo pause` / `duo resume` | ferma e riprende i messaggi |
| `duo unblock N -m "decisione"`, `duo cancel N` | intervieni su un compito |
| `duo restart claude` | riapre un agente che si è chiuso |
| `duo merge` | unisce tutto nel branch principale (solo tu; il push resta manuale) |
| `duo stop`, `duo clean` | chiude; rimuove worktree e branch già uniti |

## Chiudere e riprendere
Non serve lasciare duo aperto: `duo start` nello stesso progetto riprende l'ultima conversazione di entrambi
(`claude --continue`, `codex resume --last`), con ruoli, compiti, messaggi in coda e modifiche non committate.

- Se un agente si è chiuso ma la sessione è rimasta aperta, `duo start` e `duo attach` lo riaprono con la sua ultima conversazione.
- Se chiudi mentre un agente lavora, l'operazione si interrompe: alla riapertura scrivigli "continua".
- `--claude-args` e `--codex-args` non vengono ricordati: ripetili a ogni `duo start`.
- Per una conversazione più vecchia: `/resume` nel riquadro dell'agente.
- Per conversazioni nuove, mantenendo compiti e ruoli: `duo start --new`. Utile tra un compito e l'altro, per non far crescere il contesto.
- A sessione aperta, per un solo agente: `duo restart claude --new` (o `codex`) dalla finestra shell.
- `duo clean` azzera: archivia i compiti, e il `duo start` successivo apre conversazioni nuove.
- `Ctrl-b d` serve solo se vuoi che gli agenti continuino a lavorare mentre non ci sei.

## Come funziona
- Worktree in `<progetto>-duo/claude` e `<progetto>-duo/codex`, branch `duo/claude` e `duo/codex`.
- Stato in `<progetto>/.duo/`, escluso da git tramite `.git/info/exclude`. Nessun file del progetto viene modificato.
- Il coordinatore consegna i messaggi, esegue i commit approvati e riallinea i worktree liberi.
  Non scrive se stai digitando nella finestra o se c'è una richiesta di permesso aperta.
- Hook git attivi solo nelle finestre degli agenti: niente push, niente commit sul branch principale,
  niente commit da chi non ha il ruolo. Fermano gli errori, non sono una barriera di sicurezza.

## Da sapere
- I worktree non contengono i file ignorati da git (`.env`, `node_modules`): usa `--link .env`
  o installa le dipendenze in ciascuno. Un file collegato è lo stesso file, non una copia.
- Al primo avvio in un progetto i due agenti chiedono se ti fidi della cartella.
- Se lasci un testo scritto a metà in una finestra per più di 8 secondi, un messaggio può accodarsi lì.
- Due agenti usano due abbonamenti (o account API), e anche le revisioni consumano token.

## Contribuire
Issue e pull request sono benvenute. Prima lancia `tests/test_duo.sh`: usa agenti finti, non consuma abbonamenti
e gira in un server tmux separato.

duo è un progetto indipendente, non affiliato ad Anthropic o OpenAI né da loro approvato.

Licenza: [MIT](LICENSE).
