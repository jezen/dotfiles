# dotfiles

My macOS system, described as a [nix-darwin] flake with [home-manager] and
[nix-homebrew]. Apple Silicon only.

Use stuff from here if you like, but don't blame me if your computer explodes.

## What's where

- `flake.nix`: everything. System packages and defaults, Homebrew casks, the
  Linux builder VM, and the home-manager config for git, neovim, tmux, zsh
  and the rest.
- `iterm2.nix`: iTerm2 preferences. The generated plist is read-only, so
  settings are changed here and not in the GUI.
- `claude/`: Claude Code settings and global instructions, symlinked into
  `~/.claude` so they stay writable.

## Setting up a new machine

1. Install Nix. Use upstream Nix and not Determinate Nix, because this config
   has nix-darwin manage the Nix installation itself.
2. Clone this repository to `/etc/nix-darwin`. The path matters: the Claude
   Code symlinks point at it.

   ```
   sudo mkdir -p /etc/nix-darwin
   sudo chown $(id -nu):$(id -ng) /etc/nix-darwin
   git clone https://github.com/jezen/dotfiles.git /etc/nix-darwin
   ```

3. Build and activate. The user account is expected to be called `jgt`.

   ```
   sudo nix --extra-experimental-features 'nix-command flakes' \
     run nix-darwin -- switch --flake /etc/nix-darwin#jgt
   ```

4. Run `voice-model` once to download the Whisper model used by the
   dictation binding in neovim.
5. Restore the things listed below.

## Not in this repository

Secrets and credentials are kept out on purpose and have to be restored by
hand from the password manager or a backup:

- `~/.ssh/id_ed25519` and its `.pub`. Commits are signed with this key, so
  git will refuse to commit without it.
- Any other SSH keys, and `~/.ssh/config`.
- GPG keys (`~/.gnupg`).
- `~/.git-crypt-keys/`.
- `/etc/nix/netrc`, which grants access to the private binary cache. Builds
  work without it, only slower.
- `~/.hackage-token` and `~/.cf-redirect-token`.
- Logins: `gh auth login`, `stripe login`, 1Password, and the apps installed
  through Homebrew.

## Day to day

Flakes only see files that git knows about, so `git add` new files before
rebuilding.

```
sudo darwin-rebuild switch --flake /etc/nix-darwin#jgt
```

To update everything, run `nix flake update` first and commit the new
`flake.lock`.

[nix-darwin]: https://github.com/nix-darwin/nix-darwin
[home-manager]: https://github.com/nix-community/home-manager
[nix-homebrew]: https://github.com/zhaofengli/nix-homebrew
