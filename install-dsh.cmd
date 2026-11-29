@echo off
rem ======================================================================
rem  DeepSeek Harness (dsh) one-click installer for Windows.
rem  Downloads Node, Git (only if missing) and pnpm into %DSH_DIR%\tools,
rem  fetches a pinned dsh source into %DSH_DIR%\repo, installs and builds it,
rem  then copies the preset profile into %USERPROFILE%\.dsh\profiles\web.
rem  No administrator rights needed. Needs Internet and about 4 GB of disk.
rem  Safe to re-run: finished steps are skipped.
rem  Source: https://github.com/nguyenquocan0101/dsh-installer
rem ======================================================================
setlocal EnableExtensions
title DeepSeek Harness installer

rem Pinned dsh version: 0.2.3-alpha.3.
if not defined REPO_URL set "REPO_URL=https://github.com/nguyenquocan0101/deepseek-harness.git"
if not defined DSH_COMMIT set "DSH_COMMIT=841f76d3c51966375ebed9b25512ebce4ac02079"
set "INSTALLER_RAW=https://raw.githubusercontent.com/nguyenquocan0101/dsh-installer/main"
set "NODE_VER=24.22.3"
set "PNPM_VER=11.28.5"
set "GIT_ZIP_URL=https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.1/MinGit-2.56.1-64-bit.zip"
if not defined STARTER_URL set "STARTER_URL=https://github.com/nguyenquocan0101/harness-tool.git"
if not defined HARNESS_FLOW_REF set "HARNESS_FLOW_REF=8c395ebbed86d1c6bbc68f6f6a0fff0549d01032"
if not defined HARNESS_MAP_REF set "HARNESS_MAP_REF=2e2fc4b36c04d701d5b4bb49f50db65f008388d4"
if not defined HARNESS_FLOW_SPEC set "HARNESS_FLOW_SPEC=github:nguyenquocan0101/harness-flow#%HARNESS_FLOW_REF%"
if not defined HARNESS_MAP_SPEC set "HARNESS_MAP_SPEC=github:nguyenquocan0101/harness-map#%HARNESS_MAP_REF%"
if not defined DSH_DIR set "DSH_DIR=C:\dsh"

set "TOOLS=%DSH_DIR%\tools"
set "REPO=%DSH_DIR%\repo"
rem dsh opens <documentsDirectory>\deepseek-harness\default-workspace on first use;
rem the profile points documentsDirectory at %DSH_DIR%, so the starter lands here.
set "WORKSPACE=%DSH_DIR%\deepseek-harness\default-workspace"
set "NODE_ARCH=x64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "NODE_ARCH=arm64"
set "NODE_NAME=node-v%NODE_VER%-win-%NODE_ARCH%"

echo.
echo  [1/9] Checking this computer...
where curl >nul 2>nul || (echo  ERROR: curl not found. Windows 10 version 1803 or later is required. & goto :fail)
where tar  >nul 2>nul || (echo  ERROR: tar not found. Windows 10 version 1803 or later is required. & goto :fail)
if not exist "%TOOLS%" mkdir "%TOOLS%" || (echo  ERROR: cannot create folder %TOOLS% & goto :fail)

echo  [2/9] Node %NODE_VER%...
if exist "%TOOLS%\node\node.exe" goto :node_ok
curl -fL --retry 3 -o "%TOOLS%\node.zip" "https://nodejs.org/dist/v%NODE_VER%/%NODE_NAME%.zip" || goto :fail
tar -xf "%TOOLS%\node.zip" -C "%TOOLS%" || goto :fail
move "%TOOLS%\%NODE_NAME%" "%TOOLS%\node" >nul || goto :fail
del "%TOOLS%\node.zip"
:node_ok
set "PATH=%TOOLS%\node;%TOOLS%\git\cmd;%PATH%"

echo  [3/9] Git...
where git >nul 2>nul && goto :git_ok
curl -fL --retry 3 -o "%TOOLS%\git.zip" "%GIT_ZIP_URL%" || goto :fail
mkdir "%TOOLS%\git" 2>nul
tar -xf "%TOOLS%\git.zip" -C "%TOOLS%\git" || goto :fail
del "%TOOLS%\git.zip"
:git_ok

echo  [4/9] pnpm %PNPM_VER%...
if exist "%TOOLS%\node\pnpm.cmd" goto :pnpm_ok
set "npm_config_prefix=%TOOLS%\node"
call npm install -g --no-fund --no-audit pnpm@%PNPM_VER% || goto :fail
:pnpm_ok

echo  [5/9] Fetching dsh source into %REPO% ...
if exist "%REPO%\.git" goto :repo_init_ok
git init -q "%REPO%" || goto :fail
:repo_init_ok
git -C "%REPO%" config core.longpaths true
git -C "%REPO%" fetch --depth 1 "%REPO_URL%" %DSH_COMMIT% || goto :fail
git -C "%REPO%" checkout -q -f FETCH_HEAD || goto :fail
cd /d "%REPO%" || goto :fail

echo  [6/9] Installing dependencies and building (slowest step, about 5-10 minutes)...
call pnpm install --frozen-lockfile || goto :fail
call pnpm run build:artifacts || goto :fail

echo  [7/9] Applying the dsh profile...
rem Use the files next to this script when the whole repo was downloaded;
rem otherwise fetch them from GitHub.
set "SRC=%~dp0"
if exist "%SRC%profiles\web\package.json" if exist "%SRC%run-dsh.cmd" goto :src_ok
set "SRC=%DSH_DIR%\installer\"
if not exist "%SRC%profiles\web" mkdir "%SRC%profiles\web"
curl -fsSL --retry 3 -o "%SRC%profiles\web\package.json" "%INSTALLER_RAW%/profiles/web/package.json" || goto :fail
curl -fsSL --retry 3 -o "%SRC%profiles\web\cordis.patch.yml" "%INSTALLER_RAW%/profiles/web/cordis.patch.yml" || goto :fail
curl -fsSL --retry 3 -o "%SRC%run-dsh.cmd" "%INSTALLER_RAW%/run-dsh.cmd" || goto :fail
:src_ok
set "PROFILE=%USERPROFILE%\.dsh\profiles\web"
if not exist "%PROFILE%" mkdir "%PROFILE%"
if exist "%PROFILE%\cordis.patch.yml" copy /y "%PROFILE%\cordis.patch.yml" "%PROFILE%\cordis.patch.yml.bak" >nul
if exist "%PROFILE%\package.json" copy /y "%PROFILE%\package.json" "%PROFILE%\package.json.bak" >nul
copy /y "%SRC%profiles\web\cordis.patch.yml" "%PROFILE%\cordis.patch.yml" >nul || goto :fail
copy /y "%SRC%profiles\web\package.json" "%PROFILE%\package.json" >nul || goto :fail
>> "%PROFILE%\cordis.patch.yml" echo - id: workspace-controller
>> "%PROFILE%\cordis.patch.yml" echo   name: "@deepseek-ai/dsh-api-workspace-controller"
>> "%PROFILE%\cordis.patch.yml" echo   config:
>> "%PROFILE%\cordis.patch.yml" echo     documentsDirectory: '%DSH_DIR%'
if /i "%SRC%"=="%DSH_DIR%\" goto :launcher_ok
copy /y "%SRC%run-dsh.cmd" "%DSH_DIR%\run-dsh.cmd" >nul || goto :fail
:launcher_ok

echo  [8/9] Installing pinned Harness Flow and Harness Map plugins...
call pnpm -s dsh plugin --profile web install "%HARNESS_FLOW_SPEC%" || goto :fail
call pnpm -s dsh plugin --profile web install "%HARNESS_MAP_SPEC%" || goto :fail

echo  [9/9] Starter project into %WORKSPACE% ...
if exist "%WORKSPACE%\.git" goto :starter_ok
if exist "%WORKSPACE%" (
  echo  ERROR: %WORKSPACE% already exists and is not the starter repository.
  goto :fail
)
git -c core.longpaths=true clone --depth 1 "%STARTER_URL%" "%WORKSPACE%" || goto :fail
:starter_ok

echo.
echo  ===== DONE =====
echo  Starter project: %WORKSPACE%
echo  It opens as the default workspace the first time you start dsh.
echo  To start dsh, double-click:  %DSH_DIR%\run-dsh.cmd
echo  Your browser opens dsh. On first use, enter your own DeepSeek API key there.
echo.
pause
exit /b 0

:fail
echo.
echo  ===== INSTALL FAILED =====
echo  Take a screenshot of this window and send it to your instructor or admin.
echo  After fixing the problem, double-click this file again; finished steps are skipped.
echo.
pause
exit /b 1
