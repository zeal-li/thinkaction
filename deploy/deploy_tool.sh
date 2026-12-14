#!/bin/bash - 
#===============================================================================
#
#          FILE: deploy_tool.sh
# 
#         USAGE: deploy_tool.sh -o <操作>
# 
#   DESCRIPTION: 服务器部署工具
#        AUTHOR: xxx 
#       CREATED: 01/31/2024 12:13
#===============================================================================

set -o nounset                              # Treat unset variables as an error

#查看帮助
function print_help
{
    cat <<EOF
服务器部署工具

用法: $0 -o <操作> [操作参数...]

参数说明:
    -o <操作>  操作类型(必填), 可选值见下方
    操作参数  deploy_project 需要依次传入: 项目名 svn仓库路径

操作类型(-o):
    create_block                       创建 block 用户并初始化 ssh
    deploy_project <项目名> <svn路径>  部署项目

示例:
    $0 -o create_block
    $0 -o deploy_project my_project http://svn.example.com/repo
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

#部署项目
function deploy_project
{
    local project_name="$1"
    local checkout_url="$2"
    local deploy_dir="/data/game/${project_name}"

    if [[ -z "${project_name}" ]]; then
        echo "project_name must not be empty"
        exit 1
    fi

    if [[ -z "${checkout_url}" ]]; then
        echo "checkout_url must not be empty"
        exit 1
    fi

    if [[ -z "${deploy_dir}" ]]; then
        echo "deploy_dir must not be empty"
        exit 1
    fi

    read -p " 开始部署项目[${project_name}]，svn仓库路径[${checkout_url}]？(y/n)" var
    if [[ "y" != "${var}" ]]; then
        exit
    fi

    mkdir "${deploy_dir}"
    #检出服务器
    svn checkout "${checkout_url}/server/skynet" "${deploy_dir}/server/skynet"
    svn checkout "${checkout_url}/server/release" "${deploy_dir}/server/release"
    svn checkout "${checkout_url}/common/config" "${deploy_dir}/server/config"
    #检出common
    svn checkout "${checkout_url}/common/sql" "${deploy_dir}/common/sql"
    (cd "${deploy_dir}" && find -type f -name "*.sh" | xargs -l chmod +x)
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

shift $((OPTIND - 1))

case "${server_operate}" in
    create_block) create_block ;;
    deploy_project) deploy_project "$@" ;;
    *)       print_help; exit 2 ;;
esac
