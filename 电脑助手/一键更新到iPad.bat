@echo off
chcp 936 >nul
cd /d "%~dp0"
if exist "%~dp0工具\ipad_sync.exe" (
  "%~dp0工具\ipad_sync.exe" --apply --pause
  exit /b %errorlevel%
)
set "PY="
where py >nul 2>nul
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  where python >nul 2>nul
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  echo 未检测到 Python 3，且没有找到 工具\ipad_sync.exe。请重新解压完整的发布包，或安装 Python 3.9+ 后重试。
  pause
  exit /b 1
)
%PY% "%~dp0工具\ipad_sync.py" --apply --pause
if errorlevel 1 pause
