@echo off
title Update mods
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0update-mods.ps1" %*
if not defined NOPAUSE pause
