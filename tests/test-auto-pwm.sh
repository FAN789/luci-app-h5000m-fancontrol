#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
sed '/^case /,$d' "$ROOT/root/usr/sbin/h5000m-fancontrol" > "$TMP/functions"
. "$TMP/functions"
STATE_FILE="$TMP/state"
tick=100
date() { echo "$tick"; }
find_pwm() { echo "$TMP/pwm"; }
read_sensors() { CONTROL_TEMP="$sample"; MODEM_FLOOR="${modem:-0}"; }
set_thermal_floor() { THERMAL_FLOOR="${floor:-0}"; THERMAL_OWNER=userspace; THERMAL_STATE=0; THERMAL_MAX_STATE=3; }
take_thermal_control() { :; }
logger() { :; }
uci() {
	case "${3##*.}" in
		curve) echo silent ;;
		hysteresis) echo 3 ;;
		start_boost_ms) echo 0 ;;
		*) return 1 ;;
	esac
}
check() {
	sample="$1"
	apply_once
	if [ "$(cat "$TMP/pwm")" != "$2" ]; then
		cat "$STATE_FILE"
		echo "Expected PWM $2 at t=$tick" >&2
		exit 1
	fi
	tick=$((tick + 5))
}

# A cooler sample inside the deadband must not accelerate after the delay.
echo 130 > "$TMP/pwm"
check 57 130
for i in 1 2 3 4 5 6 7 8; do check 56 130; done
# Average a short spike, but bypass filtering on rapid heat or high temperatures.
check 64 135
echo 60 > "$TMP/pwm"
check 74 163
echo 60 > "$TMP/pwm"
check 80 178
# Start one delay, then ramp down without re-arming it on each step.
for i in 1 2 3 4 5 6; do check 50 178; done
check 50 168
check 50 158
# Rising output is bounded unless a protection level is active.
echo 60 > "$TMP/pwm"
check 50 80
floor=192
check 50 192
modem=255
check 50 255
floor=0; modem=0
echo 80 > "$TMP/pwm"
check '' 255
grep -qx 'reason=sensor-failsafe' "$STATE_FILE"
# Ignore stale samples and future timestamps after a clock correction.
echo 127 > "$TMP/pwm"
check 55 127
tick=$((tick + 60))
check 64 142
tick=$((tick - 120))
check 69 150
echo 'PASS: automatic PWM smoothing, hysteresis, ramp and safety overrides'
