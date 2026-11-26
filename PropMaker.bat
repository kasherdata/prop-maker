@echo off
rem Opens Prop Maker. Closing its window stops it.
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0prop_maker\prop_maker.ps1"
