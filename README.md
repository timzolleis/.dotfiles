# .dotfiles

Personal macOS setup: pi agent config, Claude/agents skills, zsh, git, and Homebrew packages. Managed with GNU Stow.

## Fresh machine

```bash
git clone git@github.com:timzolleis/.dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./dot init
```

Then: run `pi` (reinstalls its packages from `settings.json`, then `/login`), `gh auth login`, and `exec zsh`.

## Codex Web and Claude Code Web

Use this block in a personal environment with GitHub access. It needs Bash and Git.
Keep the checkout in place because the instructions and skills link to it.

```bash
set -e
repo="$HOME/.dotfiles"
if [ -d "$repo/.git" ]; then
  git -C "$repo" pull --ff-only
else
  git clone --depth 1 https://github.com/timzolleis/.dotfiles.git "$repo"
fi
bash "$repo/install-agents.sh"
```

- [Codex Web](https://learn.chatgpt.com/docs/environments/cloud-environments) — run the block while preparing your environment, then publish. To update, rerun it in Edit and republish.
- [Claude Code Web](https://code.claude.com/docs/en/cloud-environments) — paste the block into the environment setup script. Refresh the environment cache after updates. In a new session, check `/context` for the user instructions and `/skills` for `handoff`.

The installer checks existing paths before linking. It accepts links to the same files and stops on conflicts. It respects `CODEX_HOME` and `CLAUDE_CONFIG_DIR`. The T3-specific advisor stays local. Project instructions and project skills stay in each repository.

## Layout

```
dot              # CLI: init | stow | doctor | update | brew-dump
packages/bundle  # Brewfile
home/            # mirrored to ~ via `stow --no-folding`
  .zshrc
  .gitconfig
  .pi/agent/     # AGENTS.md (global instructions), settings.json, plannotator.json, extensions/
agents/          # mirrored to ~ via `stow` (folding)
  .agents/skills/  # shared skills, including pinned local copies
  .codex/skills/   # Codex-specific skills
```

## How it works

- `agents/` is stowed with folding: each `~/.agents/skills/<skill>` is a directory symlink into the repo, so new files in a skill need no restow. `dot stow` creates `~/.agents/skills` first, so `~/.agents` itself never becomes a symlink.
- `stow --no-folding` symlinks **individual files** from `home/` into `~`. Runtime dirs (`~/.pi/agent/sessions`, `npm/`, `auth.json`, …) stay as real files outside the repo — secrets structurally can't end up here.
- Codex and Claude share the global instructions in `home/.pi/agent/AGENTS.md` through Stow links.
- The shared skills include snapshots of `pr` and `writing-for-agents` from mattpocock/skills, `unslop` from backnotprop/pstack, and `plannotator` from Plannotator. After an installer update, check `dot doctor` for replaced links.
- pi's extensions from npm/git (plannotator, pi-web-access, …) are **not** checked in — `home/.pi/agent/settings.json`'s `packages` list is the manifest; pi reinstalls them on first run.
- `dot doctor` verifies tools, symlink health, and fails if any secret/runtime file is ever tracked by git.

## Day to day

```bash
dot stow       # after adding/moving files in home/
dot brew-dump  # after installing new brew packages
dot update     # pull + brew bundle + restow
dot doctor     # when something feels off
```
