# TODO

## GitHub identities for agents

- [ ] Rename the existing GitHub App to `smarak-autonomous-agent` in GitHub settings. Verify App ID `3911988` and installation ID `136716951`. Rename the encrypted file and update the Nix references at the same time.
- [ ] Verify Hermes can open PRs and still needs owner approval to merge into `main`.
- [ ] Create `smarak-supervised-agent` for Codex, Claude and agy. Keep Smarak’s Git author and committer settings for supervised work.
- [ ] Allow the supervised App to push directly to `main` in `nixos-config` by bypassing only `require-owner-pr`. Keep force pushes and deletion blocked and linear history required.
- [ ] Route supervised GitHub pushes through the App. Preserve SSH access to agent boxes while keeping personal GitHub credentials out of the sandbox.

## Bluetooth earbud switcher (`CX True Wireless`)

- [ ] Set up a one-keybind script on `msi-laptop` to disconnect `CX True Wireless` (`00:1B:66:29:D7:09`) from `oneplus-12` (e.g. via Tasker/MacroDroid triggered over a Tailscale HTTP webhook or KDE Connect) and then connect locally via `bluetoothctl connect 00:1B:66:29:D7:09`.

