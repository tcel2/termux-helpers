#!/usr/bin/env bash

clear

mkdir -p bin

(
cd bin
pwd

find "/data/data/com.termux/files/home/storage/shared/DriveSyncFiles/bin/" -maxdepth 1 -iname "*.sh"  -or -iname "*.py" |while read strFl;do
    #ln -vsf "$strFl" "$(basename "$strFl")"
    cp -vf "$strFl" ./
    chmod -v +x "$(basename "$strFl")"
    #break
done
)


PATH="$PATH:$HOME/bin"
declare -p PATH
ls -l *.sh bin/*

 # cd /data/data/com.termux/files/home/storage/shared/DriveSyncFiles/bin

echo "usage: . cdb"
