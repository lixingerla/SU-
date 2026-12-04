@echo off
chcp 65001 >nul
title SU 网络开关 - 安装
cd /d "%~dp0"

echo ================================================
echo   SU NetSwitch  -  安装
echo   控制 SketchUp / LayOut 的网络访问
echo ================================================
echo.
echo 即将请求管理员权限（UAC），请点「是」。
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0src\SUNetSwitch-Setup.ps1"
if errorlevel 1 (
    echo.
    echo 安装过程返回错误，请查看上面的提示。
    pause
)
