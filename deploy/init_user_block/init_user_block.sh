#!/bin/bash - 
#===============================================================================
#
#          FILE: init_user_block.sh
# 
#         USAGE: ./init_user_block.sh group_name user_name
# 
#   DESCRIPTION: 创建用户
#        AUTHOR: xxx 
#       CREATED: 01/21/2024 12:13
#===============================================================================

set -o nounset                              # Treat unset variables as an error

if [ $# != 2 ]; then
    echo USAGE:./init_user_block.sh group_name user_name
    exit 1
fi

new_group_name=$1
new_user_name=$2

cd $(dirname `/usr/sbin/lsof -p $$ | gawk '$4 =="255r"{print $NF}'`)
read -p " 开始创建用户组[$new_group_name]用户[$new_user_name]？(y/n)" var
if [[ "n" == "${var}" ]];then
    exit 2
fi

groupadd $new_group_name
useradd -m -g $new_group_name $new_user_name
cp -rf ./ssh /home/$new_user_name/.ssh
chmod 700 /home/$new_user_name/.ssh/authorized_keys
chown -R $new_group_name:$new_user_name /home/$new_user_name/.ssh
echo "init $new_group_name:$new_user_name succ"

