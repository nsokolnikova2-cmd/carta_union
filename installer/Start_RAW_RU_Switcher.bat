@echo off
chcp 65001 >nul
title Republic at War 1.5 - Russian switcher
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install_RAW_RU.ps1"
if errorlevel 1 (
  echo.
  echo The installer exited with an error. See the message above.
  pause
)
