#!/bin/zsh -f
exec /bin/zsh -f "${0:A:h}/server/play-local.zsh" studio "$@"
