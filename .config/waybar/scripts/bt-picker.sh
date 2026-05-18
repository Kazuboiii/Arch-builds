#!/bin/bash
# bt-picker.sh — Bluetooth manager for Waybar (Hyprland)
# Requires: bluez, bluez-utils, wofi (or swap for rofi)
# Place in ~/.config/waybar/scripts/bt-picker.sh
# chmod +x bt-picker.sh

MENU="wofi --dmenu --prompt"
# If you prefer rofi, replace with:
# MENU="rofi -dmenu -p"

# ─── Helpers ─────────────────────────────────────────────────────────────────

bt_power_on() {
    bluetoothctl power on > /dev/null
}

bt_power_off() {
    bluetoothctl power off > /dev/null
}

is_powered() {
    bluetoothctl show | grep -q "Powered: yes"
}

is_scanning() {
    bluetoothctl show | grep -q "Discovering: yes"
}

get_paired_devices() {
    bluetoothctl paired-devices | sed 's/Device //' | awk '{mac=$1; $1=""; name=substr($0,2); print mac " " name}'
}

get_available_devices() {
    bluetoothctl devices | sed 's/Device //' | awk '{mac=$1; $1=""; name=substr($0,2); print mac " " name}'
}

get_connected_devices() {
    bluetoothctl devices Connected | sed 's/Device //' | awk '{mac=$1; $1=""; name=substr($0,2); print mac " " name}'
}

connect_device() {
    local mac="$1"
    notify-send "Bluetooth" "Connecting to $mac..." -i bluetooth -t 3000
    result=$(bluetoothctl connect "$mac" 2>&1)
    if echo "$result" | grep -q "Connection successful"; then
        name=$(bluetoothctl info "$mac" | grep "Name:" | awk '{$1=""; print substr($0,2)}')
        notify-send "Bluetooth" "Connected to ${name:-$mac}" -i bluetooth -t 3000
    else
        notify-send "Bluetooth" "Failed to connect to $mac" -i bluetooth-disabled -t 3000
    fi
}

disconnect_device() {
    local mac="$1"
    local name="$2"
    bluetoothctl disconnect "$mac" > /dev/null
    notify-send "Bluetooth" "Disconnected from ${name:-$mac}" -i bluetooth -t 3000
}

pair_device() {
    local mac="$1"
    notify-send "Bluetooth" "Pairing with $mac..." -i bluetooth -t 3000
    bluetoothctl pair "$mac" && bluetoothctl trust "$mac"
    connect_device "$mac"
}

remove_device() {
    local mac="$1"
    local name="$2"
    bluetoothctl remove "$mac" > /dev/null
    notify-send "Bluetooth" "Removed ${name:-$mac}" -i bluetooth -t 3000
}

# ─── Scan ────────────────────────────────────────────────────────────────────

scan_devices() {
    notify-send "Bluetooth" "Scanning for 10 seconds..." -i bluetooth -t 10000
    bluetoothctl scan on &
    SCAN_PID=$!
    sleep 10
    bluetoothctl scan off
    kill $SCAN_PID 2>/dev/null
}

# ─── Menus ───────────────────────────────────────────────────────────────────

device_action_menu() {
    local mac="$1"
    local name="$2"
    local is_connected
    is_connected=$(bluetoothctl info "$mac" | grep -c "Connected: yes")

    local options=""
    if [ "$is_connected" -gt 0 ]; then
        options="󰂱  Disconnect\n󰚃  Remove / Unpair"
    else
        options="󰂴  Connect\n󰚃  Remove / Unpair"
    fi

    local choice
    choice=$(echo -e "$options" | $MENU "Device: $name")

    case "$choice" in
        *Connect*)    connect_device "$mac" ;;
        *Disconnect*) disconnect_device "$mac" "$name" ;;
        *Remove*)     remove_device "$mac" "$name" ;;
    esac
}

scan_menu() {
    local choice
    choice=$(echo -e "󰑐  Start 10s scan\n󰄬  Back" | $MENU "Scan for devices")

    case "$choice" in
        *scan*|*Scan*|*Start*)
            scan_devices
            main_menu
            ;;
    esac
}

available_devices_menu() {
    local devices
    devices=$(get_available_devices)

    if [ -z "$devices" ]; then
        notify-send "Bluetooth" "No devices found. Try scanning first." -i bluetooth -t 3000
        main_menu
        return
    fi

    local list
    list=$(echo "$devices" | awk '{mac=$1; $1=""; name=substr($0,2); print "  " name " [" mac "]"}')

    local choice
    choice=$(echo -e "$list\n󰄬  Back" | $MENU "Available Devices")

    if [[ "$choice" == *Back* ]] || [ -z "$choice" ]; then
        main_menu
        return
    fi

    # Extract MAC from selection
    local mac
    mac=$(echo "$choice" | grep -oP '[A-F0-9:]{17}')
    local name
    name=$(echo "$choice" | sed 's/.*\s//' | sed 's/\[.*\]//' | xargs)

    if [ -n "$mac" ]; then
        local is_paired
        is_paired=$(bluetoothctl paired-devices | grep -c "$mac")
        if [ "$is_paired" -gt 0 ]; then
            device_action_menu "$mac" "$name"
        else
            pair_device "$mac"
        fi
    fi
}

paired_devices_menu() {
    local devices
    devices=$(get_paired_devices)

    if [ -z "$devices" ]; then
        notify-send "Bluetooth" "No paired devices." -i bluetooth -t 3000
        main_menu
        return
    fi

    local list
    list=$(echo "$devices" | while read -r mac name; do
        connected=$(bluetoothctl info "$mac" | grep -c "Connected: yes")
        if [ "$connected" -gt 0 ]; then
            echo "󰂱  $name ✓ [$mac]"
        else
            echo "   $name [$mac]"
        fi
    done)

    local choice
    choice=$(echo -e "$list\n󰄬  Back" | $MENU "Paired Devices")

    if [[ "$choice" == *Back* ]] || [ -z "$choice" ]; then
        main_menu
        return
    fi

    local mac
    mac=$(echo "$choice" | grep -oP '[A-F0-9:]{17}')
    local name
    name=$(echo "$choice" | sed 's/[󰂱 ✓]//g' | sed 's/\[.*\]//' | xargs)

    [ -n "$mac" ] && device_action_menu "$mac" "$name"
}

# ─── Main Menu ───────────────────────────────────────────────────────────────

main_menu() {
    local power_label
    local options

    if is_powered; then
        power_label="󰂲  Turn Bluetooth OFF"
        options="$power_label\n󰑐  Scan for Devices\n󰂳  Paired Devices\n󰐱  All Nearby Devices"
    else
        power_label="󰂱  Turn Bluetooth ON"
        options="$power_label"
    fi

    local choice
    choice=$(echo -e "$options" | $MENU "Bluetooth")

    case "$choice" in
        *"Turn Bluetooth ON"*)
            bt_power_on
            notify-send "Bluetooth" "Powered ON" -i bluetooth -t 2000
            main_menu
            ;;
        *"Turn Bluetooth OFF"*)
            bt_power_off
            notify-send "Bluetooth" "Powered OFF" -i bluetooth-disabled -t 2000
            ;;
        *"Scan"*)
            scan_menu
            ;;
        *"Paired"*)
            paired_devices_menu
            ;;
        *"Nearby"*)
            available_devices_menu
            ;;
    esac
}

# ─── Entry Point ─────────────────────────────────────────────────────────────
main_menu