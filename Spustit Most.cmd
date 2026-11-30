@echo off
rem Most Druziny Severu: spusti skript DruzinaSeveru-Most.ps1 z tohto priecinka. Nic ine nerobi.
rem Skript sa pri tom skopiruje do %APPDATA%\DruzinaSeveru a prida do ponuky Start (potom sa tento priecinok moze zmazat).
start "" powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0DruzinaSeveru-Most.ps1" -Install
