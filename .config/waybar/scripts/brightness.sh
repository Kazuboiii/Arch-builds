#!/bin/bash
case "$1" in
    "get")
        brightnessctl get
        ;;
    "up")
        brightnessctl s +5%
        ;;
    "down")
        brightnessctl s 5%-
        ;;
    "set")
        brightnessctl s "$2%"
        ;;
    *)
        echo "Usage: $0 [get|up|down|set <value>]"
        exit 1
        ;;
esac   
