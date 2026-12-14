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
服务器工具: 创建 block 用户

用法: $0 -o <操作>

参数说明:
    -o <操作>  操作类型(必填), 可选值见下方

操作类型(-o):
    create_block 创建 block 用户并初始化 ssh

示例:
    $0 -o create_block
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

while getopts ":o:" opt; do
     case "$opt" in
         o) server_operate=$OPTARG ;;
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
