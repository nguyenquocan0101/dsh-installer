#!/usr/bin/env bash
# ======================================================================
#  DeepSeek Harness (dsh) one-step installer for macOS.
#  Downloads Node and pnpm into $DSH_DIR/tools, fetches a pinned dsh source
#  into $DSH_DIR/repo, installs and builds it, then copies the preset
#  profile into ~/.dsh/profiles/web.
#  No administrator rights needed. Needs Internet and about 4 GB of disk.
#  Safe to re-run: finished steps are skipped.
#
#  Usage (in Terminal):
#    curl -fsSL https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main/install-dsh.sh | bash
#  Source: https://github.com/nguyenquocan0101/dsh-installer
# ======================================================================
set -Eeuo pipefail

# Everything runs inside main() so bash reads the whole script before it
# starts, which keeps "curl ... | bash" safe.
main() {
  # Pinned dsh version: 0.2.3-alpha.3.
  local repo_url="${REPO_URL:-https://github.com/nguyenquocan0101/deepseek-harness.git}"
  local dsh_commit="${DSH_COMMIT:-841f76d3c51966375ebed9b25512ebce4ac02079}"
  local installer_raw="https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main"
  local node_ver="24.22.3"
  local pnpm_ver="11.28.5"
  local dsh_dir="${DSH_DIR:-$HOME/dsh}"
  local tools="$dsh_dir/tools"
  local repo="$dsh_dir/repo"
  local starter_url="${STARTER_URL:-https://github.com/nguyenquocan0101/harness-tool.git}"
  local harness_flow_ref="${HARNESS_FLOW_REF:-8c395ebbed86d1c6bbc68f6f6a0fff0549d01032}"
  local harness_map_ref="${HARNESS_MAP_REF:-2e2fc4b36c04d701d5b4bb49f50db65f008388d4}"
  local harness_flow_spec="${HARNESS_FLOW_SPEC:-github:nguyenquocan0101/harness-flow#$harness_flow_ref}"
  local harness_map_spec="${HARNESS_MAP_SPEC:-github:nguyenquocan0101/harness-map#$harness_map_ref}"
  # dsh opens <documentsDirectory>/deepseek-harness/default-workspace on first use;
  # the profile points documentsDirectory at $dsh_dir, so the starter lands here.
  local workspace="$dsh_dir/deepseek-harness/default-workspace"

  trap on_error ERR

  echo
  echo " [1/9] Checking this computer..."
  [ "$(uname -s)" = "Darwin" ] || die "This installer is for macOS. On Windows, use install-dsh.cmd."
  command -v curl >/dev/null || die "curl not found."
  command -v tar >/dev/null || die "tar not found."
  local node_arch
  case "$(uname -m)" in
    arm64) node_arch="arm64" ;;
    x86_64) node_arch="x64" ;;
    *) die "Unsupported processor: $(uname -m)." ;;
  esac
  mkdir -p "$tools"

  echo " [2/9] Node $node_ver..."
  if [ ! -x "$tools/node/bin/node" ]; then
    local node_name="node-v$node_ver-darwin-$node_arch"
    curl -fL --retry 3 -o "$tools/node.tar.gz" "https://nodejs.org/dist/v$node_ver/$node_name.tar.gz"
    tar -xzf "$tools/node.tar.gz" -C "$tools"
    rm -rf "$tools/node"
    mv "$tools/$node_name" "$tools/node"
    rm -f "$tools/node.tar.gz"
  fi
  export PATH="$tools/node/bin:$PATH"

  echo " [3/9] Git..."
  # On a fresh Mac, /usr/bin/git is only a stub until the Command Line Tools are installed.
  if ! git --version >/dev/null 2>&1; then
    xcode-select --install >/dev/null 2>&1 || true
    echo
    echo " Git is missing. macOS has opened a window to install the Command Line Tools."
    echo " Click Install, wait until it finishes, then run this installer again."
    echo
    exit 1
  fi

  echo " [4/9] pnpm $pnpm_ver..."
  if [ ! -x "$tools/node/bin/pnpm" ]; then
    npm_config_prefix="$tools/node" npm install -g --no-fund --no-audit "pnpm@$pnpm_ver" </dev/null
  fi

  echo " [5/9] Fetching dsh source into $repo ..."
  [ -d "$repo/.git" ] || git init -q "$repo"
  git -C "$repo" fetch --depth 1 "$repo_url" "$dsh_commit"
  git -C "$repo" checkout -q -f FETCH_HEAD
  cd "$repo"

  echo " [6/9] Installing dependencies and building (slowest step, about 5-10 minutes)..."
  pnpm install --frozen-lockfile </dev/null
  pnpm run build:artifacts </dev/null

  echo " [7/9] Applying the dsh profile..."
  # Use the files next to this script when the whole repo was downloaded;
  # otherwise (for example "curl | bash") fetch them from GitHub.
  local src=""
  if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
    src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  fi
  if [ -z "$src" ] || [ ! -f "$src/profiles/web/package.json" ] || [ ! -f "$src/run-dsh.command" ]; then
    src="$dsh_dir/installer"
    mkdir -p "$src/profiles/web"
    curl -fsSL --retry 3 -o "$src/profiles/web/package.json" "$installer_raw/profiles/web/package.json"
    curl -fsSL --retry 3 -o "$src/profiles/web/cordis.patch.yml" "$installer_raw/profiles/web/cordis.patch.yml"
    curl -fsSL --retry 3 -o "$src/run-dsh.command" "$installer_raw/run-dsh.command"
  fi
  local profile="$HOME/.dsh/profiles/web"
  mkdir -p "$profile"
  local f
  for f in cordis.patch.yml package.json; do
    [ -f "$profile/$f" ] && cp "$profile/$f" "$profile/$f.bak"
    cp "$src/profiles/web/$f" "$profile/$f"
  done
  printf '%s\n' '- id: workspace-controller' \
    '  name: "@deepseek-ai/dsh-api-workspace-controller"' \
    '  config:' \
    "    documentsDirectory: '$dsh_dir'" >> "$profile/cordis.patch.yml"
  if [ "$src" != "$dsh_dir" ]; then
    cp "$src/run-dsh.command" "$dsh_dir/run-dsh.command"
  fi
  chmod +x "$dsh_dir/run-dsh.command"
  xattr -d com.apple.quarantine "$dsh_dir/run-dsh.command" 2>/dev/null || true

  echo " [8/9] Installing pinned Harness Flow and Harness Map plugins..."
  pnpm -s dsh plugin --profile web install "$harness_flow_spec" </dev/null
  pnpm -s dsh plugin --profile web install "$harness_map_spec" </dev/null

  echo " [9/9] Starter project into $workspace ..."
  if [ -d "$workspace/.git" ]; then
    :
  elif [ -e "$workspace" ]; then
    die "$workspace already exists and is not the starter repository."
  else
    git clone --depth 1 "$starter_url" "$workspace"
  fi

  echo
  echo " ===== DONE ====="
  echo " Starter project: $workspace"
  echo " It opens as the default workspace the first time you start dsh."
  echo " To start dsh, double-click run-dsh.command in the $dsh_dir folder,"
  echo " or run this in Terminal:  $dsh_dir/run-dsh.command"
  echo " Your browser opens dsh. On first use, enter your own DeepSeek API key there."
  echo
}

die() {
  echo " ERROR: $*" >&2
  on_error
}

on_error() {
  trap - ERR
  echo
  echo " ===== INSTALL FAILED ====="
  echo " Take a screenshot of this window and send it to your instructor or admin."
  echo " After fixing the problem, run the installer again; finished steps are skipped."
  echo
  exit 1
}

main "$@"
