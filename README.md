# dsh-installer

[![Install test](https://github.com/nguyenquocan0101/dsh-installer/actions/workflows/install-test.yml/badge.svg)](https://github.com/nguyenquocan0101/dsh-installer/actions/workflows/install-test.yml)

A one-step installer for [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (dsh) on Windows and macOS.
You do not need Node.js installed first.

## Windows

### Install (once)

1. Open **PowerShell**: press the Windows key, type `PowerShell`, then press Enter.
2. Paste this line and press Enter:

   ```powershell
   irm https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main/install-dsh.cmd -OutFile "$env:TEMP\install-dsh.cmd"; & "$env:TEMP\install-dsh.cmd"
   ```

3. Wait about 5–10 minutes until the window shows **DONE**.

Without PowerShell, you can instead download **[install-dsh.cmd](https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main/install-dsh.cmd)** (right-click the link and choose "Save link as…") and double-click it.
If Windows then shows "Windows protected your PC", click **More info**, then **Run anyway**.

Everything is installed into `C:\dsh`. If Git is missing, a private copy is installed there too.

### Start dsh

Double-click `C:\dsh\run-dsh.cmd`. To stop dsh, close the console window.

## macOS

### Install (once)

1. Open **Terminal**: press Cmd+Space, type `Terminal`, then press Return.
2. Paste this line and press Return:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main/install-dsh.sh | bash
   ```

3. Wait about 5–10 minutes until the window shows **DONE**.
   - If macOS asks to install the **Command Line Tools** (needed for Git), click **Install**. When that finishes, run the line from step 2 again.

Everything is installed into `~/dsh`, the `dsh` folder in your home folder.

### Start dsh

Double-click `run-dsh.command` in the `dsh` folder in your home folder.
You can also run `~/dsh/run-dsh.command` in Terminal.
To stop dsh, close the Terminal window or press Ctrl+C.

## First use

Your browser opens dsh. On first use, enter your own DeepSeek API key in the dsh page.
New sessions use **Harness Flow** by default. **Harness Map** is already installed and available from the right-side panel.

## Starter project

The installer also clones the [harness-tool](https://github.com/nguyenquocan0101/harness-tool) starter project.
The first time you start dsh, this project opens as the default workspace, so you can start working right away.
The starter does not choose a language, framework, or package manager. Students choose their technology during the lab, then record their setup, run, and verification commands in `AGENTS.md`.

| Windows | macOS |
| --- | --- |
| `C:\dsh\deepseek-harness\default-workspace` | `~/dsh/deepseek-harness/default-workspace` |

dsh creates its default workspace only on a fresh install, when it has no workspaces and no sessions yet.
If you used dsh before, add the folder above as a workspace in dsh yourself.

You do not need administrator rights on either system. You need an Internet connection and about 4 GB of free disk space.

## Troubleshooting

If the installer stops with **INSTALL FAILED**, take a screenshot of the window and send it to whoever supports you.
After fixing the problem, run the installer again. Steps that already finished are skipped.

## What it installs

| Component | Version | Windows | macOS |
| --- | --- | --- | --- |
| Node.js | 24.22.3 | `C:\dsh\tools\node` | `~/dsh/tools/node` |
| pnpm | 11.28.5 | `C:\dsh\tools\node` | `~/dsh/tools/node/bin` |
| Git | MinGit 2.56.1 on Windows, only if Git is missing; Apple Command Line Tools on macOS | `C:\dsh\tools\git` | system |
| dsh source, built locally | 0.2.3-alpha.3 (pinned commit) | `C:\dsh\repo` | `~/dsh/repo` |
| dsh web profile | from `profiles/web` | `%USERPROFILE%\.dsh\profiles\web` | `~/.dsh/profiles/web` |
| [Harness Flow](https://github.com/nguyenquocan0101/harness-flow) | pinned commit `8c395eb` | profile dependency | profile dependency |
| [Harness Map](https://github.com/nguyenquocan0101/harness-map) | pinned commit `2e2fc4b` | profile dependency | profile dependency |

The profile turns on the Trajectory and Statistics views and the plugin market. It installs both course plugins as profile dependencies, registers both bundles, and sets the exact preset ID `harness-flow` as the default.
It also points dsh's first-use workspace folder at the install folder instead of `Documents`, which keeps the project out of OneDrive or iCloud syncing.
It contains no API keys.
If you already have a profile, the installer preserves unrelated dependencies, bundles, and patch entries. It keeps one `*.pre-dsh-installer.bak` copy of the pre-migration manifest and patch, then transactionally relinks the derived `node_modules` with the bundled pnpm version. A failed profile install restores the previous manifest, lockfile, patch, workspace settings, and `node_modules`.

Plugin sources are pinned to full Git commit IDs, so a fresh install does not silently follow a moving branch. To update a plugin, set `HARNESS_FLOW_REF` or `HARNESS_MAP_REF` to another full commit and re-run the installer; normal re-runs safely restore the documented pinned revisions.

## Options

Set these environment variables before running the installer:

- `DSH_DIR`: install folder. The default is `C:\dsh` on Windows and `~/dsh` on macOS.
- `DSH_COMMIT`: the dsh commit to build.
- `REPO_URL`: the dsh repository to fetch from.
- `STARTER_URL`: the starter project to clone.
- `HARNESS_FLOW_REF`: full Harness Flow Git commit. The default is the tested revision shown above.
- `HARNESS_MAP_REF`: full Harness Map Git commit. The default is the tested revision shown above.
- `HARNESS_FLOW_SPEC` and `HARNESS_MAP_SPEC`: advanced overrides for complete pnpm install specs.

## Repository layout

```
install-dsh.cmd                Windows installer
run-dsh.cmd                    Windows launcher, copied to C:\dsh
install-dsh.sh                 macOS installer
install-profile.mjs            safe profile merge and pnpm-store migration
run-dsh.command                macOS launcher, copied to ~/dsh
profiles/web/package.json      bundles enabled in the dsh web profile
profiles/web/cordis.patch.yml  per-plugin settings
tests/                         profile merge regression tests
.github/workflows/             installs on clean Windows and macOS machines for every change
```
