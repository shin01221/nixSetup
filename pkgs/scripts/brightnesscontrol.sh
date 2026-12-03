#!/usr/bin/env bash

# Fixed step size
STEP=5

print_error() {
	cmd=$(basename "$0")
	cat <<EOF
    "${cmd}" <action>
    ...valid actions are...
        i -- increase brightness [+5%]
        d -- decrease brightness [-5%]

    Example:
        "${cmd}" i    # Increase brightness by 5%
        "${cmd}" d    # Decrease brightness by 5%
EOF
}

# Pick the amdgpu backlight device (amdgpu_bl0, amdgpu_bl1, ...); fall back to
# the first available backlight if amdgpu has none.
backlight=$(ls /sys/class/backlight 2>/dev/null | grep -m1 '^amdgpu_bl' || true)
if [ -z "$backlight" ]; then
	backlight=$(ls /sys/class/backlight 2>/dev/null | head -n1 || true)
fi
if [ -z "$backlight" ]; then
	echo "brightnesscontrol: no backlight device found" >&2
	exit 1
fi

case "$1" in
i | -i) # increase brightness
	brightnessctl --device "$backlight" set +"$STEP"%
	;;
d | -d) # decrease brightness
	brightnessctl --device "$backlight" set "$STEP"%-
	;;
*) # invalid usage
	print_error
	;;
esac
