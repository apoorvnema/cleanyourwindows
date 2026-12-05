@echo off
rem cleanyourwindows: double-click for the menu, or run "PC-Tools.cmd 5" for one action (see README).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\PC-Tools.ps1" %1
if not "%~1"=="" pause
