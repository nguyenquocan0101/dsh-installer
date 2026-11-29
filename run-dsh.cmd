@echo off
rem Starts DeepSeek Harness in your browser. Closing this window stops dsh.
setlocal EnableExtensions
title DeepSeek Harness - running (close this window to stop)
set "DSH_DIR=%~dp0"
if "%DSH_DIR:~-1%"=="\" set "DSH_DIR=%DSH_DIR:~0,-1%"
if not exist "%DSH_DIR%\repo\package.json" (
  echo  dsh is not installed in %DSH_DIR%\repo. Run install-dsh.cmd first.
  pause
  exit /b 1
)
set "PATH=%DSH_DIR%\tools\node;%DSH_DIR%\tools\git\cmd;%PATH%"
cd /d "%DSH_DIR%\repo"
call pnpm -s dsh web %*
pause
