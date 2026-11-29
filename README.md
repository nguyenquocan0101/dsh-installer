# dsh-installer

A one-click Windows installer for [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness) (dsh).
You do not need Node.js or Git installed first.

## Install (once)

1. Download **[install-dsh.cmd](https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main/install-dsh.cmd)**. Right-click the link and choose "Save link as…".
2. Double-click the downloaded file.
   - If Windows shows "Windows protected your PC", click **More info**, then **Run anyway**.
3. Wait about 5–10 minutes until the window shows **DONE**.

Everything is installed into `C:\dsh`. You do not need administrator rights.
You need an Internet connection and about 4 GB of free disk space.

## Start dsh

- Double-click `C:\dsh\run-dsh.cmd`. Your browser opens dsh.
- On first use, enter your own DeepSeek API key in the dsh page.
- To stop dsh, close the console window.

## Troubleshooting

If the installer stops with **INSTALL FAILED**, take a screenshot of the window and send it to whoever supports you.
After fixing the problem, run `install-dsh.cmd` again. Steps that already finished are skipped.

## What it installs

| Component | Version | Location |
| --- | --- | --- |
| Node.js | 24.22.3 | `C:\dsh\tools\node` |
| pnpm | 11.28.5 | `C:\dsh\tools\node` |
| Git (MinGit, only if Git is missing) | 2.56.1 | `C:\dsh\tools\git` |
| dsh source, built locally | 0.2.3-alpha.3 (pinned commit) | `C:\dsh\repo` |
| dsh web profile | from `profiles/web` | `%USERPROFILE%\.dsh\profiles\web` |

The profile turns on the Trajectory and Statistics views and the plugin market.
It contains no API keys.
If you already have a profile, the installer backs it up to `*.bak` before replacing it.

## Options

Set these environment variables before running the installer:

- `DSH_DIR`: install folder. The default is `C:\dsh`.
- `DSH_COMMIT`: the dsh commit to build.
- `REPO_URL`: the dsh repository to fetch from.

## Repository layout

```
install-dsh.cmd            installer
run-dsh.cmd                launcher, copied to C:\dsh
profiles/web/package.json  bundles enabled in the dsh web profile
profiles/web/cordis.patch.yml  per-plugin settings
```
