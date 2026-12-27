@echo off
chcp 936 >nul
cd /d "%~dp0"
set "PY="
where py >nul 2>nul
if not errorlevel 1 set "PY=py -3"
if not defined PY (
  where python >nul 2>nul
  if not errorlevel 1 set "PY=python"
)
if not defined PY (
  echo 未检测到 Python 3。请先安装 Python 3.9 或更高版本（安装时勾选 Add python.exe to PATH），然后重新双击本文件。
  pause
  exit /b 1
)
%PY% "%~dp0助手.py" %*
if errorlevel 1 pause
