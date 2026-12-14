@echo off
rem Galactic Civilizations III Japanese MOD installer launcher (no Python needed)
rem Reset PSModulePath in case this was started from PowerShell 7
set PSModulePath=
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\GalCiv3_JP_Installer.ps1" "%~1"
