#!/bin/bash
# macbook-checkup.sh — pre-purchase health check for a second-hand MacBook.
#
# Run this on the Mac you're inspecting. No installs required — uses only
# built-in macOS tools (system_profiler, ioreg, pmset, profiles, diskutil,
# csrutil, spctl, networksetup, log, sysctl, defaults, fdesetup).
#
# Usage:
#   ./macbook-checkup.sh                 # colored, full report
#   ./macbook-checkup.sh --no-color      # plain output (good for piping)
#   ./macbook-checkup.sh --quiet         # only print the verdict
#
# Exit codes:
#   0  BUY     — no failures, ≤ 1 warning
#   1  CAUTION — multiple warnings, no failures
#   2  AVOID   — at least one hard failure
#   3  could not run (wrong platform, etc.)

set -u

# ---------- args ----------
USE_COLOR=1
QUIET=0
for arg in "$@"; do
  case "$arg" in
    --no-color) USE_COLOR=0 ;;
    --quiet|-q) QUIET=1 ;;
    -h|--help)
      sed -n '2,/^$/p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
  esac
done

# ---------- color ----------
if [ "$USE_COLOR" -eq 1 ] && [ -t 1 ]; then
  C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
  C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'; C_RED=$'\033[31m'; C_CYAN=$'\033[36m'
else
  C_RESET=""; C_BOLD=""; C_DIM=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_CYAN=""
fi
OK_MARK="${C_GREEN}  OK  ${C_RESET}"
WARN_MARK="${C_YELLOW} WARN ${C_RESET}"
FAIL_MARK="${C_RED} FAIL ${C_RESET}"
INFO_MARK="${C_DIM} info ${C_RESET}"
NA_MARK="${C_DIM} n/a  ${C_RESET}"

# ---------- platform ----------
if [ "$(uname)" != "Darwin" ]; then
  echo "This script only runs on macOS." >&2
  exit 3
fi

# ---------- counters ----------
WARN_COUNT=0
FAIL_COUNT=0
WARNS=()
FAILS=()
flag_warn() { WARN_COUNT=$((WARN_COUNT + 1)); WARNS+=("$1"); }
flag_fail() { FAIL_COUNT=$((FAIL_COUNT + 1)); FAILS+=("$1"); }

# ---------- helpers ----------
section() {
  [ "$QUIET" -eq 1 ] && return
  echo
  echo "${C_BOLD}${C_CYAN}[$1]${C_RESET}"
}
row() {
  # row <mark> <label> <value>
  [ "$QUIET" -eq 1 ] && return
  printf "  %b  %-22s %s\n" "$1" "$2" "$3"
}
sp() { system_profiler "$1" 2>/dev/null; }

# ---------- detect ----------
ARCH=$(uname -m)
if [ "$ARCH" = "arm64" ]; then
  CHIP_FAMILY="apple_silicon"
else
  CHIP_FAMILY="intel"
fi

# ---------- header ----------
if [ "$QUIET" -eq 0 ]; then
  echo
  echo "${C_BOLD}================================================${C_RESET}"
  echo "${C_BOLD}   MacBook Pre-Purchase Checkup${C_RESET}"
  echo "${C_BOLD}================================================${C_RESET}"
  echo "${C_DIM}   $(date '+%Y-%m-%d %H:%M:%S')${C_RESET}"
fi

# ============================================================
# 1) IDENTITY
# ============================================================
section "Identity"

HW_INFO=$(sp SPHardwareDataType)
SW_INFO=$(sp SPSoftwareDataType)

get_hw() { echo "$HW_INFO" | awk -F: -v k="$1" 'index($0,k){sub(/^[^:]*:[ ]*/,""); print; exit}'; }
get_sw() { echo "$SW_INFO" | awk -F: -v k="$1" 'index($0,k){sub(/^[^:]*:[ ]*/,""); print; exit}'; }

MARKETING_NAME=$(get_hw "Model Name")
MODEL_ID=$(get_hw "Model Identifier")
MODEL_NUM=$(get_hw "Model Number")
SERIAL=$(get_hw "Serial Number (system)")
[ -z "$SERIAL" ] && SERIAL=$(ioreg -l 2>/dev/null | awk -F'"' '/IOPlatformSerialNumber/{print $4; exit}')
HW_UUID=$(get_hw "Hardware UUID")
PROV_UDID=$(get_hw "Provisioning UDID")
CHIP_NAME=$(get_hw "Chip")
[ -z "$CHIP_NAME" ] && CHIP_NAME=$(get_hw "Processor Name")
TOTAL_CORES=$(get_hw "Total Number of Cores")
RAM=$(get_hw "Memory")
BOOT_ROM=$(get_hw "System Firmware Version")
[ -z "$BOOT_ROM" ] && BOOT_ROM=$(get_hw "Boot ROM Version")
SMC_VER=$(get_hw "SMC Version (system)")
[ -z "$SMC_VER" ] && SMC_VER="N/A (Apple Silicon)"
ACTIVATION_LOCK=$(get_hw "Activation Lock Status")

OS_VERSION=$(get_sw "System Version")
KERNEL_VERSION=$(get_sw "Kernel Version")
BOOT_VOLUME=$(get_sw "Boot Volume")
SECURE_VM=$(get_sw "Secure Virtual Memory")

WIFI_IFACE=$(networksetup -listallhardwareports 2>/dev/null \
  | awk '/Hardware Port: Wi-Fi/{getline; print $2; exit}')
[ -z "$WIFI_IFACE" ] && WIFI_IFACE=$(networksetup -listallhardwareports 2>/dev/null \
  | awk '/Hardware Port: AirPort/{getline; print $2; exit}')
WIFI_MAC=""
if [ -n "$WIFI_IFACE" ]; then
  WIFI_MAC=$(ifconfig "$WIFI_IFACE" 2>/dev/null | awk '/ether /{print $2; exit}')
fi
BT_MAC=$(sp SPBluetoothDataType | awk '/Address:/{print $2; exit}')

print_id() {
  printf "  %b  %-22s %s\n" "$INFO_MARK" "$1" "$2"
}
print_id "Marketing name:"    "${MARKETING_NAME:-unknown}"
print_id "Model identifier:"  "${MODEL_ID:-unknown}"
print_id "Model number:"      "${MODEL_NUM:-unknown}"
print_id "Chip / processor:"  "${CHIP_NAME:-unknown}  (${TOTAL_CORES:-?} cores)"
print_id "Memory:"            "${RAM:-unknown}"
print_id "macOS:"             "${OS_VERSION:-unknown}"
print_id "Kernel:"            "${KERNEL_VERSION:-unknown}"
print_id "Architecture:"      "${ARCH} (${CHIP_FAMILY})"
print_id "Boot ROM:"          "${BOOT_ROM:-unknown}"
print_id "SMC version:"       "${SMC_VER:-unknown}"
print_id "Wi-Fi MAC:"         "${WIFI_MAC:-unknown}"
print_id "Bluetooth MAC:"     "${BT_MAC:-unknown}"

if [ "$QUIET" -eq 0 ]; then
  echo
  echo "  ${C_BOLD}Serials — show these to the seller / cross-check on Apple:${C_RESET}"
  printf "    %-22s ${C_BOLD}%s${C_RESET}\n" "Serial number:"     "${SERIAL:-UNKNOWN}"
  printf "    %-22s ${C_BOLD}%s${C_RESET}\n" "Hardware UUID:"     "${HW_UUID:-UNKNOWN}"
  printf "    %-22s ${C_BOLD}%s${C_RESET}\n" "Provisioning UDID:" "${PROV_UDID:-UNKNOWN}"
  echo
  echo "  Cross-check the serial here:"
  if [ -n "$SERIAL" ]; then
    echo "    • Apple coverage:   https://checkcoverage.apple.com/?sn=${SERIAL}"
  else
    echo "    • Apple coverage:   https://checkcoverage.apple.com/"
  fi
  echo "    • Apple repair:     https://support.apple.com/mac/repair"
  echo "    • Ask the seller for the original Apple receipt that matches"
  echo "      this serial. Real receipts include the serial; resellers often"
  echo "      can't produce one for a stolen unit."
fi

# ============================================================
# 2) OWNERSHIP LOCKS
# ============================================================
section "Ownership locks"

# Activation Lock
case "$ACTIVATION_LOCK" in
  *Enabled*|*Yes*|*On*)
    row "$FAIL_MARK" "Activation Lock:" "ENABLED — buyer cannot use this Mac"
    flag_fail "Activation Lock is ENABLED — seller must sign out of iCloud and Find My BEFORE you pay."
    ;;
  *Disabled*|*No*|*Off*)
    row "$OK_MARK" "Activation Lock:" "Disabled"
    ;;
  "")
    row "$NA_MARK" "Activation Lock:" "not reported (older Intel Mac without T2 chip)"
    ;;
  *)
    row "$INFO_MARK" "Activation Lock:" "$ACTIVATION_LOCK"
    ;;
esac

# MDM enrollment
MDM_OUT=$(profiles status -type enrollment 2>&1)
if echo "$MDM_OUT" | grep -qi "MDM enrollments: None\|Not enrolled"; then
  row "$OK_MARK" "MDM enrollment:" "not enrolled"
elif echo "$MDM_OUT" | grep -qi "Enrolled via DEP: Yes"; then
  row "$FAIL_MARK" "MDM enrollment:" "DEP-enrolled (Apple Business/School Manager)"
  flag_fail "Device is in someone's MDM (DEP/ABM). On reset it will re-enroll into their organization — useless to you."
elif echo "$MDM_OUT" | grep -qi "MDM"; then
  row "$WARN_MARK" "MDM enrollment:" "an MDM profile is present"
  flag_warn "MDM profile is installed — confirm it was removed by the seller."
else
  row "$INFO_MARK" "MDM enrollment:" "$(echo "$MDM_OUT" | head -1)"
fi

# Remote management (NVRAM hint)
if nvram -p 2>/dev/null | grep -qi "first-boot-mdm-data\|EnrolledFromDEP"; then
  row "$WARN_MARK" "NVRAM MDM key:"   "DEP-related NVRAM key present"
  flag_warn "DEP-related NVRAM key detected — likely an organizational device."
else
  row "$OK_MARK" "NVRAM MDM key:"    "none"
fi

# iCloud signed-in (current user)
ICLOUD_FILE="$HOME/Library/Preferences/MobileMeAccounts.plist"
if [ -f "$ICLOUD_FILE" ]; then
  ICLOUD_COUNT=$(defaults read "$ICLOUD_FILE" Accounts 2>/dev/null | grep -c "AccountID" || true)
  if [ "${ICLOUD_COUNT:-0}" -gt 0 ]; then
    ICLOUD_ID=$(defaults read "$ICLOUD_FILE" Accounts 2>/dev/null \
      | awk -F'"' '/AccountID/{print $2; exit}')
    row "$FAIL_MARK" "iCloud sign-in:" "SIGNED IN as ${ICLOUD_ID:-someone}"
    flag_fail "iCloud is still signed in. The Mac was not properly handed over. Have the seller sign out and erase the Mac (System Settings → General → Transfer or Reset → Erase All Content and Settings) BEFORE you pay."
  else
    row "$OK_MARK" "iCloud sign-in:" "not signed in"
  fi
else
  row "$OK_MARK" "iCloud sign-in:" "not signed in"
fi

# ============================================================
# 3) WIPE STATE
# ============================================================
section "Wipe state (was the device properly reset?)"

# Non-system user accounts
USER_LIST=$(dscl . list /Users 2>/dev/null \
  | grep -vE '^_|^daemon$|^nobody$|^root$' || true)
USER_COUNT=$(echo "$USER_LIST" | grep -cE '.' || true)
USER_COUNT=${USER_COUNT:-0}
if [ "$USER_COUNT" -le 1 ]; then
  row "$OK_MARK" "User accounts:" "$USER_COUNT (clean)"
elif [ "$USER_COUNT" -le 2 ]; then
  row "$WARN_MARK" "User accounts:" "$USER_COUNT found"
  flag_warn "Multiple user accounts exist: $(echo "$USER_LIST" | paste -sd, -). Confirm the seller wiped previous accounts."
else
  row "$FAIL_MARK" "User accounts:" "$USER_COUNT found"
  flag_fail "Multiple user accounts still on the device: $(echo "$USER_LIST" | paste -sd, -). Mac was not properly reset."
fi

# Touch ID enrolled (requires sudo to read; skip silently if not root)
if [ "$(id -u)" -eq 0 ] && command -v bioutil >/dev/null 2>&1; then
  TID_COUNT=$(bioutil -rc 2>/dev/null | awk '/Number of enrolled fingerprints/{print $NF}')
  if [ -n "$TID_COUNT" ] && [ "$TID_COUNT" -gt 0 ]; then
    row "$WARN_MARK" "Touch ID:" "$TID_COUNT fingerprint(s) enrolled"
    flag_warn "Touch ID still has $TID_COUNT enrolled fingerprint(s) — not a fresh setup."
  else
    row "$OK_MARK" "Touch ID:" "no fingerprints enrolled"
  fi
else
  row "$INFO_MARK" "Touch ID:" "skipped (re-run with sudo to check enrolled fingerprints)"
fi

# Saved Wi-Fi networks
if [ -n "$WIFI_IFACE" ]; then
  WIFI_COUNT=$(networksetup -listpreferredwirelessnetworks "$WIFI_IFACE" 2>/dev/null \
    | tail -n +2 | grep -cE '\S' || true)
  WIFI_COUNT=${WIFI_COUNT:-0}
  if [ "$WIFI_COUNT" -le 2 ]; then
    row "$OK_MARK" "Saved Wi-Fi:" "$WIFI_COUNT networks"
  elif [ "$WIFI_COUNT" -le 10 ]; then
    row "$INFO_MARK" "Saved Wi-Fi:" "$WIFI_COUNT networks"
  else
    row "$WARN_MARK" "Saved Wi-Fi:" "$WIFI_COUNT networks (prior owner data)"
    flag_warn "$WIFI_COUNT saved Wi-Fi networks — prior owner's network history is still on the device."
  fi
fi

# Bluetooth paired devices
BT_PAIRED=$(sp SPBluetoothDataType | awk '
  /^    Connected:/      { in_block=1; next }
  /^    Not Connected:/  { in_block=1; next }
  /^    Bluetooth/       { in_block=0 }
  /^    [A-Z][a-z]/      { in_block=0 }
  in_block && /^        [^ ]/ { n++ }
  END { print n+0 }')
if [ "${BT_PAIRED:-0}" -le 1 ]; then
  row "$OK_MARK" "Paired Bluetooth:" "${BT_PAIRED:-0} devices"
elif [ "${BT_PAIRED:-0}" -le 4 ]; then
  row "$INFO_MARK" "Paired Bluetooth:" "${BT_PAIRED:-0} devices"
else
  row "$WARN_MARK" "Paired Bluetooth:" "${BT_PAIRED:-0} devices (prior owner data)"
  flag_warn "${BT_PAIRED:-0} paired Bluetooth devices — prior owner did not unpair."
fi

# Login keychain
if [ -e "$HOME/Library/Keychains/login.keychain-db" ]; then
  row "$INFO_MARK" "Login keychain:" "present (normal if you've already set up the Mac)"
else
  row "$OK_MARK" "Login keychain:" "absent (clean install)"
fi

# Time Machine destinations
TM_DEST=$(tmutil destinationinfo 2>/dev/null | awk -F: '/Name/{print $2; exit}' | sed 's/^ //')
if [ -n "$TM_DEST" ]; then
  row "$WARN_MARK" "Time Machine:" "configured → ${TM_DEST}"
  flag_warn "A Time Machine destination is configured ($TM_DEST). Remove it if not yours."
else
  row "$OK_MARK" "Time Machine:" "no destination configured"
fi

# FileVault
FV_STATUS=$(fdesetup status 2>/dev/null | head -1)
case "$FV_STATUS" in
  *"FileVault is On"*)
    row "$WARN_MARK" "FileVault:" "ON (under previous owner's recovery key)"
    flag_warn "FileVault is ON. If you don't have the seller's recovery key, you can't recover the disk if locked out. A fresh handover should have it OFF (you turn it on yourself)."
    ;;
  *"FileVault is Off"*)
    row "$OK_MARK" "FileVault:" "off (you'll turn it on after setup)"
    ;;
  *)
    row "$INFO_MARK" "FileVault:" "${FV_STATUS:-unknown}"
    ;;
esac

# ============================================================
# 4) GENUINE PARTS  (best-effort — Apple only fully surfaces this in Settings UI)
# ============================================================
section "Genuine parts (best-effort)"

# Battery manufacturer — try system_profiler first (Apple Silicon), fall back to ioreg.
BATT_MFR=$(sp SPPowerDataType | awk -F: '
  /Battery Information/        { in_batt=1 }
  in_batt && /Manufacturer/    { sub(/^[ ]+/,"",$2); print $2; exit }')
if [ -z "$BATT_MFR" ]; then
  BATT_MFR=$(ioreg -rn AppleSmartBattery 2>/dev/null \
    | awk -F'"' '/"Manufacturer" =/{print $4; exit}')
fi
case "$BATT_MFR" in
  Apple*|"Apple Inc."|SMP|ATL|SUN|SWD|Sunwoda|LGC|DSY|SONY|"Simplo"|"Sanyo")
    row "$OK_MARK" "Battery vendor:" "$BATT_MFR (genuine)"
    ;;
  "")
    row "$NA_MARK" "Battery vendor:" "not reported"
    ;;
  *)
    row "$WARN_MARK" "Battery vendor:" "$BATT_MFR (unrecognized — possibly third-party)"
    flag_warn "Battery vendor '$BATT_MFR' is not a known Apple supplier. May be a third-party replacement."
    ;;
esac

# Built-in display info (limit to the built-in panel; ignore any external monitor).
BUILTIN_DISPLAY=$(sp SPDisplaysDataType 2>/dev/null | awk '
  /^        [A-Z][^:]+:$/ { name=$0; sub(/^[ ]+/,"",name); sub(/:$/,"",name); have_name=1; type=""; res=""; builtin="" }
  /Display Type:/         { sub(/^[ ]+/,""); type=$0 }
  /Resolution:/           { sub(/^[ ]+/,""); res=$0 }
  /Main Display: Yes|Built-In: Yes|Display Type: Built-in/ { builtin=1 }
  have_name && /^$/ && builtin {
      print name " | " type " | " res; exit
  }')
if [ -n "$BUILTIN_DISPLAY" ]; then
  row "$INFO_MARK" "Built-in display:" "$BUILTIN_DISPLAY"
fi

if [ "$QUIET" -eq 0 ]; then
  echo
  echo "  ${C_DIM}Definitive 'Genuine Apple Parts' status is only visible in:${C_RESET}"
  echo "  ${C_DIM}  System Settings → General → About → More Info → System Report${C_RESET}"
  echo "  ${C_DIM}  → look for a 'Parts and Service History' or 'Unknown Part' note${C_RESET}"
  echo "  ${C_DIM}  on the battery, display, camera, Touch ID, top case.${C_RESET}"
fi

# ============================================================
# 5) BATTERY
# ============================================================
section "Battery"

PWR=$(sp SPPowerDataType)
CYCLES=$(echo "$PWR" | awk -F: '/Cycle Count/{gsub(/ /,"",$2); print $2; exit}')
MAX_CAP=$(echo "$PWR" | awk -F: '/Maximum Capacity/{gsub(/[ %]/,"",$2); print $2; exit}')
CONDITION=$(echo "$PWR" | awk -F: '/Condition/{sub(/^ +/,"",$2); print $2; exit}')
DESIGN_CYCLES=1000  # All modern MacBooks. Older models (pre-2010) had 300/500.

if [ -n "$CYCLES" ]; then
  PCT_CYC=$(( CYCLES * 100 / DESIGN_CYCLES ))
  if [ "$CYCLES" -lt 300 ]; then
    row "$OK_MARK" "Cycle count:" "$CYCLES / $DESIGN_CYCLES (${PCT_CYC}% used)"
  elif [ "$CYCLES" -lt 800 ]; then
    row "$INFO_MARK" "Cycle count:" "$CYCLES / $DESIGN_CYCLES (${PCT_CYC}% used)"
  elif [ "$CYCLES" -lt 1000 ]; then
    row "$WARN_MARK" "Cycle count:" "$CYCLES / $DESIGN_CYCLES (${PCT_CYC}% used)"
    flag_warn "Battery is at $CYCLES cycles (out of ~$DESIGN_CYCLES). Near end of rated life — budget for a battery swap or negotiate the price down."
  else
    row "$FAIL_MARK" "Cycle count:" "$CYCLES / $DESIGN_CYCLES (over rated life)"
    flag_fail "Battery has exceeded its rated cycle life ($CYCLES > $DESIGN_CYCLES). A replacement is due."
  fi
else
  row "$NA_MARK" "Cycle count:" "not reported"
fi

if [ -n "$MAX_CAP" ]; then
  if [ "$MAX_CAP" -ge 90 ]; then
    row "$OK_MARK" "Max capacity:" "${MAX_CAP}% of design"
  elif [ "$MAX_CAP" -ge 80 ]; then
    row "$INFO_MARK" "Max capacity:" "${MAX_CAP}% of design"
  elif [ "$MAX_CAP" -ge 70 ]; then
    row "$WARN_MARK" "Max capacity:" "${MAX_CAP}% of design"
    flag_warn "Battery max capacity is ${MAX_CAP}% of design. Noticeably degraded."
  else
    row "$FAIL_MARK" "Max capacity:" "${MAX_CAP}% of design"
    flag_fail "Battery max capacity is ${MAX_CAP}% of design — significantly degraded."
  fi
else
  row "$NA_MARK" "Max capacity:" "not reported"
fi

case "$CONDITION" in
  Normal|Good)
    row "$OK_MARK" "Condition:" "$CONDITION"
    ;;
  *"Service"*|*"Recommended"*|*"Replace"*)
    row "$FAIL_MARK" "Condition:" "$CONDITION"
    flag_fail "Battery condition is '$CONDITION' — Apple is telling you to replace it."
    ;;
  "")
    row "$NA_MARK" "Condition:" "not reported"
    ;;
  *)
    row "$INFO_MARK" "Condition:" "$CONDITION"
    ;;
esac

# Current power state — clean parse of pmset.
PMSET_RAW=$(pmset -g batt 2>/dev/null)
PMSET_SRC=$(echo "$PMSET_RAW"  | awk -F"'" '/Now drawing from/{print $2; exit}')
PMSET_PCT=$(echo "$PMSET_RAW"  | awk '/InternalBattery/{for(i=1;i<=NF;i++) if($i ~ /%/){print $i; exit}}' | tr -d '%;')
PMSET_STATE=$(echo "$PMSET_RAW" | awk -F';' '/InternalBattery/{gsub(/^ +| +$/,"",$2); print $2; exit}')
if [ -n "$PMSET_PCT" ]; then
  row "$INFO_MARK" "Right now:" "${PMSET_PCT}% — ${PMSET_STATE:-unknown} (source: ${PMSET_SRC:-unknown})"
fi

# ============================================================
# 6) MEMORY & SWAP
# ============================================================
section "Memory & swap"

# Total RAM (bytes -> GB) and type/speed
RAM_BYTES=$(sysctl -n hw.memsize 2>/dev/null)
RAM_GB=$(( ${RAM_BYTES:-0} / 1024 / 1024 / 1024 ))
RAM_TYPE=$(sp SPMemoryDataType | awk -F: '/Type:/{sub(/^[ ]+/,"",$2); print $2; exit}')
RAM_SPEED=$(sp SPMemoryDataType | awk -F: '/Speed:/{sub(/^[ ]+/,"",$2); print $2; exit}')
RAM_UPGRADABLE=$(sp SPMemoryDataType | awk -F: '/Upgradeable Memory/{sub(/^[ ]+/,"",$2); print $2; exit}')

row "$INFO_MARK" "Installed RAM:" "${RAM_GB} GB"
[ -n "$RAM_TYPE" ]  && row "$INFO_MARK" "Memory type:"  "$RAM_TYPE"
[ -n "$RAM_SPEED" ] && row "$INFO_MARK" "Memory speed:" "$RAM_SPEED"
if [ "$CHIP_FAMILY" = "apple_silicon" ]; then
  row "$INFO_MARK" "Upgradeable:" "No — soldered to SoC (this is normal for Apple Silicon)"
elif [ -n "$RAM_UPGRADABLE" ]; then
  row "$INFO_MARK" "Upgradeable:" "$RAM_UPGRADABLE"
fi

# Live usage from vm_stat. Page size is 16384 on Apple Silicon, 4096 on Intel.
VMSTAT=$(vm_stat 2>/dev/null)
PAGE_SIZE=$(echo "$VMSTAT" | awk '/page size of/{for(i=1;i<=NF;i++) if($i ~ /^[0-9]+$/){print $i; exit}}')
[ -z "$PAGE_SIZE" ] && PAGE_SIZE=16384
get_pages() { echo "$VMSTAT" | awk -F: -v k="$1" 'index($0,k){gsub(/[ .]/,"",$2); print $2; exit}'; }
PG_FREE=$(get_pages "Pages free")
PG_ACTIVE=$(get_pages "Pages active")
PG_INACTIVE=$(get_pages "Pages inactive")
PG_SPECULATIVE=$(get_pages "Pages speculative")
PG_WIRED=$(get_pages "Pages wired down")
PG_COMPRESSED=$(get_pages "Pages occupied by compressor")
PG_PURGEABLE=$(get_pages "Pages purgeable")

bytes_to_gb()   { awk -v b="$1" 'BEGIN{printf "%.1f", b/1024/1024/1024}'; }
pages_to_gb()   { awk -v p="${1:-0}" -v s="$PAGE_SIZE" 'BEGIN{printf "%.2f", p*s/1024/1024/1024}'; }

USED_GB=$(awk -v a="${PG_ACTIVE:-0}" -v w="${PG_WIRED:-0}" -v c="${PG_COMPRESSED:-0}" -v s="$PAGE_SIZE" \
  'BEGIN{printf "%.2f", (a+w+c)*s/1024/1024/1024}')
FREE_GB=$(awk -v f="${PG_FREE:-0}" -v sp="${PG_SPECULATIVE:-0}" -v p="${PG_PURGEABLE:-0}" -v s="$PAGE_SIZE" \
  'BEGIN{printf "%.2f", (f+sp+p)*s/1024/1024/1024}')
WIRED_GB=$(pages_to_gb "$PG_WIRED")
COMPRESSED_GB=$(pages_to_gb "$PG_COMPRESSED")
USED_PCT=$(awk -v u="$USED_GB" -v t="$RAM_GB" 'BEGIN{if(t>0) printf "%.0f", u*100/t; else print 0}')

if [ "$USED_PCT" -lt 70 ]; then
  row "$OK_MARK" "Used right now:" "${USED_GB} GB / ${RAM_GB} GB  (${USED_PCT}%)"
elif [ "$USED_PCT" -lt 90 ]; then
  row "$INFO_MARK" "Used right now:" "${USED_GB} GB / ${RAM_GB} GB  (${USED_PCT}%)"
else
  row "$WARN_MARK" "Used right now:" "${USED_GB} GB / ${RAM_GB} GB  (${USED_PCT}%)"
  flag_warn "Memory usage is ${USED_PCT}% — close shipping apps and re-run for a clean reading."
fi
row "$INFO_MARK" "Free / available:" "${FREE_GB} GB"
row "$INFO_MARK" "Wired (kernel):" "${WIRED_GB} GB"
row "$INFO_MARK" "Compressed:" "${COMPRESSED_GB} GB"

# Swap — heavy swap usage on a quiet system is a warning sign.
SWAP_USAGE=$(sysctl -n vm.swapusage 2>/dev/null)
if [ -n "$SWAP_USAGE" ]; then
  SWAP_USED=$(echo "$SWAP_USAGE" | awk '{for(i=1;i<=NF;i++) if($i=="used"){print $(i+2); exit}}')
  row "$INFO_MARK" "Swap used:" "${SWAP_USED:-unknown}"
fi

# Memory pressure (single sample). Skip if command unavailable.
if command -v memory_pressure >/dev/null 2>&1; then
  PRESS=$(memory_pressure 2>/dev/null | awk -F: '/System-wide memory free percentage/{sub(/^[ ]+/,"",$2); print $2; exit}')
  [ -n "$PRESS" ] && row "$INFO_MARK" "System free %:" "$PRESS"
fi

# Number of memory slots (Intel only; meaningless on Apple Silicon).
if [ "$CHIP_FAMILY" = "intel" ]; then
  SLOT_COUNT=$(sp SPMemoryDataType | grep -cE "BANK ?[0-9]+/DIMM ?[0-9]+|^      BANK" || true)
  [ "${SLOT_COUNT:-0}" -gt 0 ] && row "$INFO_MARK" "Memory slots in use:" "$SLOT_COUNT"
fi

# ============================================================
# 7) STORAGE
# ============================================================
section "Storage"

# Resolve from boot partition → synthesized container → physical disk.
BOOT_PART=$(df / 2>/dev/null | awk 'NR==2 {print $1}')
PHYS_DISK=$(diskutil info "$BOOT_PART" 2>/dev/null \
  | awk -F: '/APFS Physical Store/{sub(/^[ ]+/,"",$2); sub(/s[0-9]+$/,"",$2); print "/dev/" $2; exit}')
[ -z "$PHYS_DISK" ] && PHYS_DISK="/dev/disk0"
PHYS_INFO=$(diskutil info "$PHYS_DISK" 2>/dev/null)

DISK_MEDIA=$(echo "$PHYS_INFO" | awk -F: '/Device \/ Media Name/{sub(/^[ ]+/,"",$2); print $2; exit}')
DISK_SIZE=$(echo "$PHYS_INFO" | awk -F: '/Disk Size/{sub(/^[ ]+/,"",$2); sub(/ \(.*/,"",$2); print $2; exit}')
DISK_SMART=$(echo "$PHYS_INFO" | awk -F: '/SMART Status/{sub(/^[ ]+/,"",$2); print $2; exit}')
DISK_TRIM=$(echo "$PHYS_INFO" | awk -F: '/TRIM Support/{sub(/^[ ]+/,"",$2); print $2; exit}')
DISK_SOLID=$(echo "$PHYS_INFO" | awk -F: '/Solid State/{sub(/^[ ]+/,"",$2); print $2; exit}')
DISK_PROTO=$(echo "$PHYS_INFO" | awk -F: '/Device Protocol|Protocol/{sub(/^[ ]+/,"",$2); print $2; exit}')
DISK_REMOVABLE=$(echo "$PHYS_INFO" | awk -F: '/Removable Media/{sub(/^[ ]+/,"",$2); print $2; exit}')

row "$INFO_MARK" "Boot disk:"      "${PHYS_DISK:-unknown}"
row "$INFO_MARK" "Media:"          "${DISK_MEDIA:-unknown}"
row "$INFO_MARK" "Size:"           "${DISK_SIZE:-unknown}"

# SSD vs HDD vs Fusion — biggest perf signal for a buyer.
case "$DISK_SOLID" in
  Yes)
    row "$OK_MARK" "Drive type:" "SSD (solid-state)"
    ;;
  No)
    row "$WARN_MARK" "Drive type:" "HDD (spinning disk)"
    flag_warn "Boot drive is a spinning HDD — modern macOS feels slow on this. Worth far less than an SSD model."
    ;;
  "")
    # Apple Silicon's internal "Apple Fabric" device doesn't always report this.
    if echo "$DISK_MEDIA" | grep -qi "SSD\|NVMe\|Apple"; then
      row "$OK_MARK" "Drive type:" "SSD (inferred from media name)"
    else
      row "$INFO_MARK" "Drive type:" "not reported"
    fi
    ;;
  *)
    row "$INFO_MARK" "Drive type:" "$DISK_SOLID"
    ;;
esac

[ -n "$DISK_PROTO" ] && row "$INFO_MARK" "Interface:" "$DISK_PROTO"

# Free space on /
FREE=$(df -h / 2>/dev/null | awk 'NR==2 {print $4}')
USED_PCT=$(df / 2>/dev/null | awk 'NR==2 {gsub("%",""); print $5}')
if [ -n "$USED_PCT" ]; then
  if [ "$USED_PCT" -lt 80 ]; then
    row "$OK_MARK" "Free space:" "$FREE free (${USED_PCT}% used)"
  elif [ "$USED_PCT" -lt 95 ]; then
    row "$INFO_MARK" "Free space:" "$FREE free (${USED_PCT}% used)"
  else
    row "$WARN_MARK" "Free space:" "$FREE free (${USED_PCT}% used — nearly full)"
    flag_warn "Disk is ${USED_PCT}% full — barely room to wipe and reinstall."
  fi
fi

case "$DISK_SMART" in
  Verified|"Not Supported")
    if [ "$DISK_SMART" = "Verified" ]; then
      row "$OK_MARK" "SMART status:" "$DISK_SMART"
    else
      row "$NA_MARK" "SMART status:" "not supported (typical on Apple Silicon)"
    fi
    ;;
  Failing|*"Failed"*)
    row "$FAIL_MARK" "SMART status:" "$DISK_SMART"
    flag_fail "Storage SMART status is '$DISK_SMART' — the SSD is reporting hardware failure."
    ;;
  "")
    row "$NA_MARK" "SMART status:" "not reported"
    ;;
  *)
    row "$INFO_MARK" "SMART status:" "$DISK_SMART"
    ;;
esac

if [ -n "$DISK_TRIM" ]; then
  case "$DISK_TRIM" in
    Yes) row "$OK_MARK" "TRIM:" "enabled" ;;
    *)   row "$INFO_MARK" "TRIM:" "$DISK_TRIM" ;;
  esac
fi

# APFS snapshots that eat space
SNAP_COUNT=$(tmutil listlocalsnapshots / 2>/dev/null | grep -c "com.apple" || true)
if [ "${SNAP_COUNT:-0}" -gt 5 ]; then
  row "$INFO_MARK" "APFS snapshots:" "${SNAP_COUNT} (older snapshots may be using space)"
elif [ "${SNAP_COUNT:-0}" -gt 0 ]; then
  row "$OK_MARK" "APFS snapshots:" "${SNAP_COUNT}"
fi

# ============================================================
# 7b) GRAPHICS
# ============================================================
section "Graphics"

GPU_INFO=$(sp SPDisplaysDataType)
GPU_CHIPSET=$(echo "$GPU_INFO" | awk -F: '/Chipset Model/{sub(/^[ ]+/,"",$2); print $2; exit}')
GPU_VENDOR=$(echo "$GPU_INFO"  | awk -F: '/Vendor:/{sub(/^[ ]+/,"",$2); print $2; exit}')
GPU_CORES=$(echo "$GPU_INFO"   | awk -F: '/Total Number of Cores/{sub(/^[ ]+/,"",$2); print $2; exit}')
GPU_VRAM=$(echo "$GPU_INFO"    | awk -F: '/VRAM \(Total\)|VRAM \(Dynamic, Max\)/{sub(/^[ ]+/,"",$2); print $2; exit}')
GPU_METAL=$(echo "$GPU_INFO"   | awk -F: '/Metal Support|Metal:/{sub(/^[ ]+/,"",$2); print $2; exit}')
GPU_BUS=$(echo "$GPU_INFO"     | awk -F: '/Bus:/{sub(/^[ ]+/,"",$2); print $2; exit}')

[ -n "$GPU_CHIPSET" ] && row "$INFO_MARK" "GPU:" "$GPU_CHIPSET"
[ -n "$GPU_VENDOR" ]  && row "$INFO_MARK" "GPU vendor:" "$GPU_VENDOR"
[ -n "$GPU_CORES" ]   && row "$INFO_MARK" "GPU cores:" "$GPU_CORES"
[ -n "$GPU_VRAM" ]    && row "$INFO_MARK" "VRAM:" "$GPU_VRAM"
[ -n "$GPU_BUS" ]     && row "$INFO_MARK" "GPU bus:" "$GPU_BUS"
if [ -n "$GPU_METAL" ]; then
  if echo "$GPU_METAL" | grep -qi "Supported\|Metal 3\|Metal 4"; then
    row "$OK_MARK" "Metal support:" "$GPU_METAL"
  else
    row "$INFO_MARK" "Metal support:" "$GPU_METAL"
  fi
fi

# External display(s) currently connected.
EXT_DISPLAYS=$(echo "$GPU_INFO" | awk '
  /^        [^ ]/ { display=$0; sub(/^[ ]+/,"",display); sub(/:$/,"",display); current=display; show=0 }
  /Connection Type: USB-C|Connection Type: HDMI|Connection Type: DisplayPort|Connection Type: Thunderbolt/ { show=1 }
  /Built-In:/ && /Yes/ { show=0 }
  show && /Resolution:/ { sub(/^[ ]+/,"",$0); print current " (" $0 ")"; show=0 }')
if [ -n "$EXT_DISPLAYS" ]; then
  echo "$EXT_DISPLAYS" | while IFS= read -r line; do
    row "$INFO_MARK" "External display:" "$line"
  done
fi

# ============================================================
# 8) SYSTEM HEALTH
# ============================================================
section "System health"

# SIP
SIP=$(csrutil status 2>/dev/null | head -1)
if echo "$SIP" | grep -qi "enabled"; then
  row "$OK_MARK" "SIP:" "enabled"
elif echo "$SIP" | grep -qi "disabled"; then
  row "$WARN_MARK" "SIP:" "DISABLED"
  flag_warn "System Integrity Protection is DISABLED. Someone deliberately turned it off. Re-enable from Recovery (csrutil enable) and ask the seller why."
else
  row "$INFO_MARK" "SIP:" "${SIP:-unknown}"
fi

# Gatekeeper
GK=$(spctl --status 2>/dev/null)
case "$GK" in
  *"assessments enabled"*)   row "$OK_MARK" "Gatekeeper:" "enabled" ;;
  *"assessments disabled"*)  row "$WARN_MARK" "Gatekeeper:" "disabled"
                             flag_warn "Gatekeeper is disabled. Re-enable with: sudo spctl --master-enable" ;;
  *)                          row "$INFO_MARK" "Gatekeeper:" "${GK:-unknown}" ;;
esac

# Secure Boot (Apple Silicon only, needs sudo)
if [ "$CHIP_FAMILY" = "apple_silicon" ]; then
  if [ "$(id -u)" -eq 0 ] && command -v bputil >/dev/null 2>&1; then
    SB_POLICY=$(bputil --display-parameters 2>/dev/null | awk -F: '/Security Mode/{sub(/^ +/,"",$2); print $2; exit}')
    case "$SB_POLICY" in
      *Full*)
        row "$OK_MARK" "Secure Boot:" "Full security"
        ;;
      *Reduced*)
        row "$WARN_MARK" "Secure Boot:" "Reduced security"
        flag_warn "Secure Boot is in 'Reduced security' mode — someone lowered the security level. Investigate why."
        ;;
      *Permissive*)
        row "$FAIL_MARK" "Secure Boot:" "Permissive (kext loading allowed)"
        flag_fail "Secure Boot is 'Permissive' — third-party kernel extensions can load. This was deliberately weakened."
        ;;
      *)
        row "$INFO_MARK" "Secure Boot:" "${SB_POLICY:-unknown}"
        ;;
    esac
  else
    row "$INFO_MARK" "Secure Boot:" "skipped (re-run with sudo to check policy)"
  fi
fi

# Recent kernel panics (last 30 days)
PANIC_DIR_SYS="/Library/Logs/DiagnosticReports"
PANIC_COUNT=0
if [ -d "$PANIC_DIR_SYS" ]; then
  PANIC_COUNT=$(find "$PANIC_DIR_SYS" -type f \
    \( -name "*.panic" -o -name "*panic*.ips" \) -mtime -30 2>/dev/null | wc -l | tr -d ' ')
fi
case "$PANIC_COUNT" in
  0)   row "$OK_MARK"   "Kernel panics (30d):" "none" ;;
  1|2) row "$INFO_MARK" "Kernel panics (30d):" "$PANIC_COUNT" ;;
  3|4|5) row "$WARN_MARK" "Kernel panics (30d):" "$PANIC_COUNT"
          flag_warn "$PANIC_COUNT kernel panics in the last 30 days — possible hardware instability." ;;
  *)   row "$FAIL_MARK" "Kernel panics (30d):" "$PANIC_COUNT"
       flag_fail "$PANIC_COUNT kernel panics in the last 30 days — system is unstable." ;;
esac

# All recent crash reports
CRASH_COUNT_SYS=$(find "$PANIC_DIR_SYS" -type f -mtime -30 2>/dev/null | wc -l | tr -d ' ')
CRASH_COUNT_USR=$(find "$HOME/Library/Logs/DiagnosticReports" -type f -mtime -30 2>/dev/null | wc -l | tr -d ' ')
TOTAL_CRASH=$(( ${CRASH_COUNT_SYS:-0} + ${CRASH_COUNT_USR:-0} ))
if [ "$TOTAL_CRASH" -lt 20 ]; then
  row "$OK_MARK" "Crash reports (30d):" "$TOTAL_CRASH (sys: ${CRASH_COUNT_SYS:-0}, user: ${CRASH_COUNT_USR:-0})"
elif [ "$TOTAL_CRASH" -lt 100 ]; then
  row "$INFO_MARK" "Crash reports (30d):" "$TOTAL_CRASH"
else
  row "$WARN_MARK" "Crash reports (30d):" "$TOTAL_CRASH (very high)"
  flag_warn "$TOTAL_CRASH crash reports in 30 days — apps are failing often. Look in /Library/Logs/DiagnosticReports/ for the pattern."
fi

# Uptime
UPTIME_STR=$(uptime | sed -E 's/.*up ([^,]+, [^,]+).*/\1/')
row "$INFO_MARK" "Uptime:" "$UPTIME_STR"

# Original setup date (proxy for OS install age)
if [ -e /var/db/.AppleSetupDone ]; then
  SETUP_DATE=$(stat -f "%SB" -t "%Y-%m-%d" /var/db/.AppleSetupDone 2>/dev/null)
  if [ -n "$SETUP_DATE" ]; then
    row "$INFO_MARK" "Setup completed:" "$SETUP_DATE"
  fi
fi

# OS support window (very rough — 7-year window from model release year)
if [ -n "$MODEL_ID" ]; then
  MODEL_YEAR=""
  case "$MODEL_ID" in
    Mac15,*|MacBookPro18,*|MacBookAir10,*) MODEL_YEAR=2022 ;;
    Mac14,*) MODEL_YEAR=2023 ;;
    Mac16,*) MODEL_YEAR=2024 ;;
    MacBookPro17,*) MODEL_YEAR=2020 ;;
    MacBookPro16,*) MODEL_YEAR=2019 ;;
    MacBookPro15,*) MODEL_YEAR=2018 ;;
    MacBookPro14,*) MODEL_YEAR=2017 ;;
    MacBookPro13,*) MODEL_YEAR=2016 ;;
    MacBookPro12,*|MacBookPro11,*) MODEL_YEAR=2015 ;;
    MacBookAir9,*) MODEL_YEAR=2020 ;;
    MacBookAir8,*) MODEL_YEAR=2018 ;;
    MacBookAir7,*) MODEL_YEAR=2015 ;;
  esac
  if [ -n "$MODEL_YEAR" ]; then
    CURRENT_YEAR=$(date +%Y)
    SUPPORT_LEFT=$(( MODEL_YEAR + 7 - CURRENT_YEAR ))
    if [ "$SUPPORT_LEFT" -ge 4 ]; then
      row "$OK_MARK" "macOS support window:" "~$SUPPORT_LEFT years remaining (est.)"
    elif [ "$SUPPORT_LEFT" -ge 2 ]; then
      row "$INFO_MARK" "macOS support window:" "~$SUPPORT_LEFT years remaining (est.)"
    elif [ "$SUPPORT_LEFT" -ge 0 ]; then
      row "$WARN_MARK" "macOS support window:" "~$SUPPORT_LEFT years remaining (est.)"
      flag_warn "Model is close to the end of Apple's typical 7-year macOS support window."
    else
      row "$FAIL_MARK" "macOS support window:" "likely outside support window"
      flag_fail "Model is older than Apple's typical 7-year macOS support window. Future macOS releases will not run."
    fi
  fi
fi

# ============================================================
# 8) CONNECTIVITY & CHIPS
# ============================================================
section "Connectivity & chips"

# Wi-Fi
WIFI_CARD=$(sp SPAirPortDataType 2>/dev/null \
  | awk -F: '/Card Type/{sub(/^[ ]+/,"",$2); print $2; exit}')
WIFI_PHY=$(sp SPAirPortDataType 2>/dev/null \
  | awk -F: '/Supported PHY Modes/{sub(/^[ ]+/,"",$2); print $2; exit}')
[ -n "$WIFI_CARD" ] && row "$INFO_MARK" "Wi-Fi card:" "$WIFI_CARD"
[ -n "$WIFI_PHY" ] && row "$INFO_MARK" "Wi-Fi modes:" "$WIFI_PHY"

# Bluetooth
BT_CHIPSET=$(sp SPBluetoothDataType 2>/dev/null \
  | awk -F: '/Chipset/{sub(/^[ ]+/,"",$2); print $2; exit}')
BT_FW=$(sp SPBluetoothDataType 2>/dev/null \
  | awk -F: '/Firmware Version/{sub(/^[ ]+/,"",$2); print $2; exit}')
[ -n "$BT_CHIPSET" ] && row "$INFO_MARK" "Bluetooth chip:" "$BT_CHIPSET"
[ -n "$BT_FW" ] && row "$INFO_MARK" "Bluetooth FW:" "$BT_FW"

# Thunderbolt / USB ports
TB_COUNT=$(sp SPThunderboltDataType 2>/dev/null | grep -cE "^      Thunderbolt Bus:" || true)
USB_COUNT=$(sp SPUSBDataType 2>/dev/null | grep -cE "^    USB" || true)
[ "${TB_COUNT:-0}" -gt 0 ] && row "$INFO_MARK" "Thunderbolt buses:" "$TB_COUNT"
[ "${USB_COUNT:-0}" -gt 0 ] && row "$INFO_MARK" "USB buses:" "$USB_COUNT"

# Camera
CAM=$(sp SPCameraDataType 2>/dev/null | awk -F: '/Model ID|Camera/{sub(/^[ ]+/,"",$2); print $2; exit}')
if [ -n "$CAM" ]; then
  row "$OK_MARK" "Camera:" "$CAM"
else
  CAM_PRESENT=$(ioreg 2>/dev/null | grep -ci "AppleH13CamIn\|FaceTime\|isight")
  if [ "${CAM_PRESENT:-0}" -gt 0 ]; then
    row "$OK_MARK" "Camera:" "present"
  else
    row "$WARN_MARK" "Camera:" "not detected"
    flag_warn "Built-in camera not detected. May be disabled or hardware-damaged."
  fi
fi

# Audio output / speakers
AUDIO_OUT=$(sp SPAudioDataType 2>/dev/null \
  | awk -F: '/Default Output Device|Output Source/{sub(/^[ ]+/,"",$2); print $2; exit}')
[ -n "$AUDIO_OUT" ] && row "$INFO_MARK" "Default audio out:" "$AUDIO_OUT"

# ============================================================
# VERDICT
# ============================================================
echo
echo "${C_BOLD}================================================${C_RESET}"
if [ "$FAIL_COUNT" -gt 0 ]; then
  echo "${C_BOLD}  VERDICT:  ${C_RED}AVOID${C_RESET}${C_BOLD}  ($FAIL_COUNT hard reason(s), $WARN_COUNT caution(s))${C_RESET}"
  EXIT_CODE=2
elif [ "$WARN_COUNT" -gt 1 ]; then
  echo "${C_BOLD}  VERDICT:  ${C_YELLOW}CAUTION${C_RESET}${C_BOLD}  ($WARN_COUNT caution(s))${C_RESET}"
  EXIT_CODE=1
else
  echo "${C_BOLD}  VERDICT:  ${C_GREEN}BUY${C_RESET}${C_BOLD}  (clean — $WARN_COUNT caution(s), no hard reasons)${C_RESET}"
  EXIT_CODE=0
fi
echo "${C_BOLD}================================================${C_RESET}"

if [ "$FAIL_COUNT" -gt 0 ]; then
  echo
  echo "  ${C_BOLD}${C_RED}Hard reasons (do not pay until resolved):${C_RESET}"
  i=1
  for msg in "${FAILS[@]}"; do
    echo "   $i. $msg"
    i=$((i+1))
  done
fi

if [ "$WARN_COUNT" -gt 0 ]; then
  echo
  echo "  ${C_BOLD}${C_YELLOW}Cautions (use to negotiate the price):${C_RESET}"
  i=1
  for msg in "${WARNS[@]}"; do
    echo "   $i. $msg"
    i=$((i+1))
  done
fi

# ============================================================
# MANUAL CHECKS REMINDER
# ============================================================
if [ "$QUIET" -eq 0 ]; then
  cat <<'EOF'

------------------------------------------------------------
Things software CAN'T verify — inspect by hand before paying:
------------------------------------------------------------
  Display
    □ Look for dead pixels (open a full-white and full-black image)
    □ Look for backlight bleed in the corners
    □ Look for screen burn-in / image retention (run a solid colour
      for 30s, check for ghosting when you switch)
    □ Check brightness across the whole range
    □ Hinge: does it stay open at any angle? wobble?

  Keyboard & trackpad
    □ Open Notes (or System Settings → Keyboard → Keyboard Viewer)
      and press every single key, including arrows, fn, esc
    □ Force-click the trackpad in all four corners and the middle
    □ Two/three/four-finger gestures responsive?
    □ Touch ID button responds to touch (settings will prompt to add)

  Ports — bring a known-good USB-C cable + a thumb drive
    □ Every Thunderbolt/USB-C port (try the cable both orientations)
    □ MagSafe charges (LED should be amber→green, on models with it)
    □ HDMI to a TV/monitor if the model has it
    □ SD card slot reads a known-good card
    □ 3.5 mm headphone jack outputs sound on both channels

  Audio
    □ Play stereo audio — confirm left/right balance is even, no buzz
    □ Open Voice Memos — record and play back, all built-in mics
    □ FaceTime / Photo Booth — test camera at multiple angles & lighting

  Cosmetic & physical
    □ Inspect chassis for dents, scratches, lifting feet
    □ Check screen bezel for gaps (suggests a screen replacement)
    □ Sniff for burnt-electronics smell near vents
    □ Check that the bottom screws are present and untampered
    □ Weigh the laptop — counterfeits and "frankenmacs" often weigh wrong

  Power / charging
    □ Plug in the original charger and confirm "Power Source: AC Power"
    □ Disconnect — does it stay on under battery? does it sleep cleanly?
    □ Reboot once with you watching — clean boot, no recovery prompts
EOF
fi

exit "${EXIT_CODE:-0}"
