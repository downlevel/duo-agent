# duo

English | [Italiano](README.it.md)

[![tests](https://github.com/downlevel/duo-agent/actions/workflows/tests.yml/badge.svg)](https://github.com/downlevel/duo-agent/actions/workflows/tests.yml)

Claude Code and Codex on the same project, side by side, handing tasks to each other.
One builds, the other reviews, and nothing is committed until the reviewer approves.

    cd ~/my-project
    duo start --claude "backend: api/, db/ + git" --codex "frontend: web/"

![Codex builds a small feature, Claude Code reviews it and commits it](docs/demo.gif)

*A real session, about a minute long, played at 2x speed.*

This opens tmux: Claude on the left, Codex on the right, the coordinator log below. The second
window (`Ctrl-b n`) is a shell for you. `Ctrl-b d` leaves while they keep working, `duo attach` gets you back in.
`Ctrl-b Q` (capital Q) closes everything after a confirmation, like `duo stop`; `duo start` picks up from there.

- **The real CLIs.** Both run interactively with your existing sign-ins: type to either one at any time.
- **They stay out of each other's way.** One worktree and one branch each; your main branch changes only when you run `duo merge`.
- **Cross-review.** The builder cannot approve their own work, and a file changed after delivery sends the task back.
- **Small.** One Python file, standard library only, no server.

The command speaks English; the agents are told to answer in the language you write to them.

## Installation
You need Python 3.9+, git 2.31+, tmux (tested with 3.4), and the `claude` and `codex` commands installed and signed in.
Developed and tested on Linux. macOS has not been tried yet: reports are welcome. Windows only through WSL, also untried.

    git clone https://github.com/downlevel/duo-agent.git
    ln -s "$PWD/duo-agent/duo" /usr/local/bin/duo    # may need sudo

## Updating
    git -C path/to/duo-agent pull

When a new version is out, the coordinator pane tells you. duo never updates itself.
To find out, it reads this repository's public tags at most once a day (`git ls-remote`), sending nothing about you
or your project; GitHub sees your IP address, as with any `git pull`. To turn it off: `export DUO_NO_UPDATE_CHECK=1`
before `duo start`.

Versions up to 0.1.4 do not have this notice. `duo --version` shows yours; to be notified by GitHub: *Watch → Custom → Releases*.

## Roles
- Free text (`"writes the code"`), areas (`"backend: api/, db/"`), and `+ git` for whoever makes the commits.
- Areas accept wildcards: `plugin-*/` also covers folders created later.
- Without `+ git`, you make the commits yourself with `duo commit N -m "..."`.
- Change them whenever you like: `duo roles --claude "..." --codex "..." --git claude|codex|user` (`user` is you).
- The area check reports out-of-area changes on delivery; it does not prevent them.

## Usage
Talk directly to either agent, or create tasks:

    duo task "Login" --build codex --body "details"

`todo → doing → review → approved → done`. Whoever builds a task cannot approve it; after 3 rejections, you decide.

| Command | What it does |
|---|---|
| `duo status`, `duo show N`, `duo diff N` | status, history, changes |
| `duo pause` / `duo resume` | stops and resumes messages |
| `duo unblock N -m "decision"`, `duo cancel N` | step in on a task |
| `duo restart claude` | reopens an agent that has exited |
| `duo merge` | merges everything into the main branch (only you; pushing stays manual) |
| `duo stop`, `duo clean` | closes the session; removes worktrees and branches already merged |

## Closing and resuming
You don't need to leave duo open: `duo start` in the same project resumes the latest conversation of both agents
(`claude --continue`, `codex resume --last`), along with roles, tasks, queued messages, and uncommitted changes.

- If an agent has exited while the session stayed open, `duo start` and `duo attach` reopen it with its latest conversation.
- If you close while an agent is working, the operation is interrupted: after reopening, tell it to continue.
- `--claude-args` and `--codex-args` are not remembered: pass them again on every `duo start`.
- For an older conversation: `/resume` in the agent's pane.
- For new conversations, keeping tasks and roles: `duo start --new`. Useful between tasks, so the context does not keep growing.
- With the session open, for one agent only: `duo restart claude --new` (or `codex`) from the shell window.
- `duo clean` starts over: it archives the tasks, and the next `duo start` opens new conversations.
- `Ctrl-b d` is only needed if you want the agents to keep working while you are away.

## How it works
- Worktrees in `<project>-duo/claude` and `<project>-duo/codex`, on branches `duo/claude` and `duo/codex`.
- State lives in `<project>/.duo/`, excluded from git through `.git/info/exclude`. No project files are modified.
- The coordinator delivers messages, makes approved commits, and realigns idle worktrees.
  It does not write to a window while you are typing in it or while a permission prompt is open.
- Git hooks are active only in the agents' windows: no pushes, no commits on the main branch,
  no commits from an agent without the git role. They catch mistakes; they are not a security barrier.

## Good to know
- Worktrees do not contain files ignored by git (`.env`, `node_modules`): use `--link .env`
  or install dependencies in each one. A linked file is the same file, not a copy.
- The first time you start duo in a project, both agents ask whether you trust the folder.
- If you leave half-written text in a window for more than 8 seconds, a message may be appended to it.
- Two agents use two subscriptions (or API accounts), and reviews cost tokens too.

## Contributing
Issues and pull requests are welcome. Run `tests/test_duo.sh` first: it uses fake agents, so it does not
consume your subscriptions, and it runs in its own tmux server.

duo is an independent project, not affiliated with or endorsed by Anthropic or OpenAI.

License: [MIT](LICENSE).
