@echo off
python "%~dp0instalar.py"
if errorlevel 1 echo Si dice que no encuentra Python, instalalo desde python.org y marca "Add python.exe to PATH".
pause
