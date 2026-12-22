# shellcheck shell=sh
# Replaces the file from fcitx5-autostart, which also sets GTK_IM_MODULE=fcitx.
# See /usr/lib/environment.d/60-fcitx5.conf for why it stays unset.
if [ ! "$XDG_SESSION_TYPE" = "tty" ]
then
    export INPUT_METHOD=fcitx
    export QT_IM_MODULE=fcitx
    export XMODIFIERS=@im=fcitx
fi
