#!/bin/bash - 
#===============================================================================
#
#          FILE: server_tool.sh
# 
#         USAGE: server_tool.sh
# 
#   DESCRIPTION: 服务器工具
#        AUTHOR: xxx 
#       CREATED: 01/31/2024 12:13
#===============================================================================

set -o nounset                              # Treat unset variables as an error

#查看帮助
function print_help
{
    cat <<EOF
服务器工具: 编译 / 发版 / 管理 skynet 服务器 / 创建 block 用户

用法: $0 -o <操作> [-m <服务器类型>] [-n <服务器名>] [-s <服务器ID>]

参数说明:
    -o <操作>  操作类型(必填), 可选值见下方
    -m <类型>  服务器类型: logserver dbserver loginserver gateway gameserver
    -n <名称>  服务器名
    -s <ID>    服务器ID(正整数)

操作类型(-o):
    create_block 创建 block 用户并初始化 ssh
    build    skynet 编译
    rebuild  skynet 清理并重新编译
    clean    skynet 清理
    release  发版服务器(编译项目、编译Lua、拷贝到发版目录、提交SVN)
    start    启动服务器
    stop     关闭服务器
    status   查看服务器状态
    tail     追踪服务器日志

参数依赖:
    create_block                       无需参数
    build / rebuild / clean / release  无需 -m -n -s
    start / tail                       需要 -m -n -s
    stop                               需要 -m 或 -n (可选 -s)
    status                             需要 -m 或 -n

示例:
    $0 -o create_block
    $0 -o build
    $0 -o start  -m gameserver -n game -s 1
    $0 -o stop   -m gameserver
    $0 -o status -m gameserver
    $0 -o tail   -m gameserver -n game -s 1
EOF
}

#创建用户组和用户并初始化 ssh
function create_block
{
    local new_group_name="block"
    local new_user_name="block"

    groupadd "${new_group_name}"
    useradd -m -g "${new_group_name}" "${new_user_name}"
    cp -rf ./conf/ssh_block "/home/${new_user_name}/.ssh"
    chmod 700 "/home/${new_user_name}/.ssh/authorized_keys"
    chown -R "${new_group_name}:${new_user_name}" "/home/${new_user_name}/.ssh"
    echo "create ${new_group_name}:${new_user_name} succ"
}

#参数
server_operate=''

cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

while getopts ":o:m:n:s:" opt; do
     case "$opt" in
         o) server_operate=$OPTARG ;;
         m) server_model=$OPTARG ;;
         n) server_name=$OPTARG ;;
         s) server_id=$OPTARG ;;
         \?) print_help; exit 1 ;;
         :) print_help; exit 1 ;;
     esac
done

if [[ -z "${server_operate}" ]]; then
    print_help; exit 1
fi

case "${server_operate}" in
    create_block) create_block ;;
    *)       print_help; exit 2 ;;
esac
