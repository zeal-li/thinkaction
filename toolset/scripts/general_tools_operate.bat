@echo off
setlocal enabledelayedexpansion

::::统一切到 936 代码页，保证本脚本（GBK）里的中文正常显示
chcp 936 >nul

::::用法: general_tools_operate.bat <功能名>
::::功能名: telnet_debug（telnet调试，在控制台输入服务器 IP 和端口后连接）
:::::------------------------------------------------------------

set "action=%~1"

if "!action!"=="" (
    call :print_usage
    exit /b 1
)

if /i "!action!"=="telnet_debug" (
    call :telnet_debug
    goto :finish
)

echo [错误] 未定义的功能: !action!
call :print_usage
exit /b 1

::::------------------------------------------------------------
::::用法
::::------------------------------------------------------------
:print_usage
echo 用法: %~nx0 ^<功能名^>
echo 可用功能:
echo   telnet_debug - 远程调试：在控制台输入服务器 IP 和端口，确认后用 telnet 连接服务器
echo.
echo 示例:
echo   %~nx0 telnet_debug
exit /b 0

::::telnet调试：输入 IP 和端口后连接服务器
:telnet_debug
    ::::选择IP地址
    set /p arg_telnet_host=请输入服务器Ip:

    set i=0
    for %%a in ("!arg_telnet_host:.=" "!") do (
        set /a i+=1
        set "octet[!i!]=%%~a"
    )

    ::::循环校验IP各段
    for /l %%i in (1, 1, !i!) do (
        set host_part=!octet[%%i]!
        echo !host_part!|findstr /r "^[0-9]*$">nul
        if !errorlevel! neq 0 (
            echo 不是一个有效IP:!arg_telnet_host!
            exit /b 1
        )

        if !host_part! lss 0 (
            echo 不是一个有效IP:!arg_telnet_host!
            exit /b 2
        )

        if !host_part! gtr 255 (
            echo 不是一个有效IP:!arg_telnet_host!
            exit /b 3
        )
    )

    ::::选择端口并校验
    set /p arg_telnet_port=请输入服务器Port:
    echo !arg_telnet_port!|findstr /r "^[0-9]*$">nul
    if !errorlevel! neq 0 (
        echo 不是一个有效Port:!arg_telnet_port!
        exit /b 4
    )

    echo 即将连接服务器 地址【!arg_telnet_host!】端口【!arg_telnet_port!】
    choice /c YN /M "确认执行操作"
    if !errorlevel! neq 1 (
        echo 取消连接
        exit /b 5
    )

    ::::连接服务器
    telnet !arg_telnet_host! !arg_telnet_port!
    exit /b 0

:finish
exit /b !errorlevel!

