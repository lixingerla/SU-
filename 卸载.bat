@echo off
chcp 65001 >nul
title SU 网络开关 - 卸载
cd /d "%~dp0"

echo ================================================
echo   SU NetSwitch  -  卸载
echo ================================================
echo.
echo 将移除：计划任务、防火墙规则、hosts 拦截段、
echo         C:\ProgramData\SUNetSwitch 目录、桌面快捷方式
echo.
pause

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\uninstall.ps1"
if errorlevel 1 (
    echo.
    echo 卸载过程返回错误。
)
pause
