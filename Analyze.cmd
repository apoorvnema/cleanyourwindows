@echo off
rem cleanyourwindows: read-only analysis. Usage: Analyze.cmd [drive letter]   e.g. Analyze.cmd D
set "DRV=%~1"
if "%DRV%"=="" set /p "DRV=Drive letter to analyze (Enter = system drive): "
if "%DRV%"=="" set "DRV=%SystemDrive%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Analyze-PC.ps1" -Drive %DRV%
pause
