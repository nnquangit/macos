#!/bin/bash
#
# mac-check.sh — Kiểm tra MDM/DEP + tình trạng chung của MacBook
# Dùng khi mua máy cũ hoặc muốn biết máy có bị công ty/tổ chức quản lý không.
#
# Cách chạy:
#   chmod +x mac-check.sh
#   sudo ./mac-check.sh     # nên chạy sudo + có internet để check DEP đầy đủ
#
# Tương thích bash 3.2 (bash mặc định của macOS).

# ---------- màu ----------
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

FLAGS=0
ISSUES=""

header() { printf "\n${BLUE}${BOLD}==> %s${NC}\n" "$1"; }
ok()     { printf "  ${GREEN}[OK]${NC}   %s\n" "$1"; }
warn()   { printf "  ${YELLOW}[WARN]${NC} %s\n" "$1"; }
bad()    { printf "  ${RED}[FLAG]${NC} %s\n" "$1"; FLAGS=$((FLAGS+1)); ISSUES="${ISSUES}\n  - $1"; }
info()   { printf "  %s\n" "$1"; }

# ---------- môi trường ----------
if [ "$(uname)" != "Darwin" ]; then
  echo "Script này chỉ chạy trên macOS." >&2
  exit 1
fi

IS_ROOT=false
[ "$(id -u)" -eq 0 ] && IS_ROOT=true

# User đang login thật sự (kể cả khi chạy sudo)
CONSOLE_USER=$(stat -f%Su /dev/console 2>/dev/null)
USER_HOME=$(dscl . -read "/Users/$CONSOLE_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
[ -z "$USER_HOME" ] && USER_HOME="$HOME"

ARCH=$(uname -m)

printf "${BOLD}MacBook Check — %s${NC}\n" "$(date '+%Y-%m-%d %H:%M')"
if ! $IS_ROOT; then
  warn "Đang chạy KHÔNG có sudo — sẽ bỏ qua check DEP server, profile hệ thống, firmware password."
  warn "Chạy đầy đủ: sudo ./mac-check.sh"
fi

# ---------- 1. Thông tin phần cứng ----------
header "Thông tin máy"
HW=$(system_profiler SPHardwareDataType 2>/dev/null)
echo "$HW" | grep -E "Model Name|Model Identifier|Chip|Processor Name|Memory|Serial Number" | sed 's/^ *//' | sed 's/^/  /'
sw_vers 2>/dev/null | sed 's/^/  /'
SERIAL=$(echo "$HW" | awk -F': ' '/Serial Number/{print $2; exit}')

# ---------- 2. MDM enrollment (trạng thái local) ----------
header "MDM enrollment (trạng thái trên máy)"
ENROLL=$(profiles status -type enrollment 2>/dev/null)
if [ -n "$ENROLL" ]; then
  echo "$ENROLL" | sed 's/^/  /'
  if echo "$ENROLL" | grep -q "MDM enrollment: Yes"; then
    bad "Máy ĐANG enroll vào một MDM server"
  else
    ok "Máy hiện không enroll MDM"
  fi
  if echo "$ENROLL" | grep -q "Enrolled via DEP: Yes"; then
    bad "Enroll qua DEP/ABM — máy thuộc sở hữu tổ chức"
  fi
else
  warn "Không chạy được 'profiles status' (macOS quá cũ?)"
fi

# ---------- 3. Check DEP/ABM với server Apple (quan trọng nhất khi mua máy cũ) ----------
header "Check DEP/ABM với server Apple (cần sudo + internet)"
if $IS_ROOT; then
  DEP_OUT=$(profiles show -type enrollment 2>&1)
  if echo "$DEP_OUT" | grep -qiE "ConfigurationURL|OrganizationName|AnchorCertificates"; then
    bad "SERIAL MÁY NẰM TRONG DEP/ABM của một tổ chức — dù xoá sạch ổ cứng, máy vẫn sẽ bị ép enroll lại khi setup!"
    echo "$DEP_OUT" | grep -iE "OrganizationName|OrganizationDepartment|ConfigurationURL" | sed 's/^ *//' | sed 's/^/  /'
  elif echo "$DEP_OUT" | grep -qiE "not DEP enabled|34011|NoActivationRecord|no record"; then
    ok "Serial KHÔNG nằm trong DEP/ABM — sạch"
  else
    warn "Không xác định được (mất mạng / lỗi khác). Output đầu:"
    echo "$DEP_OUT" | head -4 | sed 's/^/    /'
  fi
else
  warn "Bỏ qua — cần chạy: sudo profiles show -type enrollment"
fi

# ---------- 4. File cờ DEP đã cache trên máy (check offline) ----------
header "Dấu vết DEP cache trên máy (offline)"
CFG_DIR="/private/var/db/ConfigurationProfiles/Settings"
if $IS_ROOT && [ -d "$CFG_DIR" ]; then
  HIT=false
  [ -f "$CFG_DIR/.cloudConfigHasActivationRecord" ] && bad "Có .cloudConfigHasActivationRecord — máy từng có record DEP" && HIT=true
  [ -f "$CFG_DIR/.cloudConfigRecordFound" ]        && bad "Có .cloudConfigRecordFound — Apple từng trả về record DEP cho máy này" && HIT=true
  [ -f "$CFG_DIR/.cloudConfigProfileInstalled" ]   && bad "Có .cloudConfigProfileInstalled — profile DEP đã từng được cài" && HIT=true
  if ! $HIT; then
    if [ -f "$CFG_DIR/.cloudConfigNoActivationRecord" ] || [ -f "$CFG_DIR/.cloudConfigRecordNotFound" ]; then
      ok "Máy đã check với Apple trước đây và KHÔNG có record DEP"
    else
      info "Không có file cờ nào (máy có thể chưa từng check DEP)"
    fi
  fi
else
  $IS_ROOT || warn "Bỏ qua — cần sudo để đọc $CFG_DIR"
fi

# ---------- 5. Configuration profiles đã cài ----------
header "Configuration profiles"
if $IS_ROOT; then
  P_OUT=$(profiles -P 2>&1)
else
  P_OUT=$(profiles list 2>&1)
fi
if echo "$P_OUT" | grep -qi "no configuration profiles"; then
  ok "Không có profile nào được cài"
elif [ -n "$P_OUT" ]; then
  warn "Có profile trên máy (xem kỹ có phải của MDM không):"
  echo "$P_OUT" | sed 's/^/    /'
  echo "$P_OUT" | grep -qiE "mdm|jamf|kandji|mosyle|intune|airwatch|workspace" && bad "Tên profile có dấu hiệu MDM"
fi

# ---------- 6. Quét agent MDM phổ biến ----------
header "Quét agent MDM phổ biến (Jamf, Kandji, Intune, Mosyle...)"
AGENT_FOUND=false

check_path() {
  if [ -e "$1" ]; then
    bad "Phát hiện $2 tại: $1"
    AGENT_FOUND=true
  fi
}
check_path "/usr/local/bin/jamf"                                  "Jamf Pro"
check_path "/usr/local/jamf"                                      "Jamf Pro"
check_path "/Library/Application Support/JAMF"                    "Jamf Pro"
check_path "/Applications/Self Service.app"                       "Jamf Self Service"
check_path "/Library/Kandji"                                      "Kandji"
check_path "/Applications/Kandji Self Service.app"                "Kandji Self Service"
check_path "/Library/Addigy"                                      "Addigy"
check_path "/Library/Intune"                                      "Microsoft Intune"
check_path "/Applications/Company Portal.app"                     "Microsoft Intune (Company Portal)"
check_path "/Applications/Workspace ONE Intelligent Hub.app"      "VMware Workspace ONE"
check_path "/Library/Application Support/AirWatch"                "Workspace ONE / AirWatch"
check_path "/Applications/Meraki Systems Manager.app"             "Cisco Meraki SM"
check_path "/opt/orbit"                                           "Fleet (orbit)"
check_path "/usr/local/sbin/FileWave"                             "FileWave"

# LaunchDaemons / LaunchAgents
LD=$(ls /Library/LaunchDaemons /Library/LaunchAgents 2>/dev/null | \
     grep -iE "jamf|jss|kandji|mosyle|airwatch|awagent|ws1|intune|companyportal|addigy|filewave|hexnode|meraki|simplemdm|fleetdm|orbit|manageengine|scalefusion|jumpcloud|mdm" | \
     grep -v "^com.apple." | sort -u)
if [ -n "$LD" ]; then
  bad "LaunchDaemon/Agent nghi là của MDM:"
  echo "$LD" | sed 's/^/    - /'
  AGENT_FOUND=true
fi

# Process đang chạy
PROCS=$(ps aux 2>/dev/null | grep -iE "jamf|kandji|mosyle|addigy|filewave|hexnode|awagent|orbit" | grep -v grep | awk '{print $NF}' | sort -u)
if [ -n "$PROCS" ]; then
  bad "Process MDM đang chạy:"
  echo "$PROCS" | sed 's/^/    - /'
  AGENT_FOUND=true
fi

$AGENT_FOUND || ok "Không tìm thấy agent MDM nào"

# ---------- 7. Activation Lock ----------
header "Activation Lock"
AL=$(echo "$HW" | grep -i "Activation Lock" | awk -F': ' '{print $2; exit}')
case "$AL" in
  *Enabled*)  bad "Activation Lock: ENABLED — máy đang khoá với iCloud của người khác" ;;
  *Disabled*) ok  "Activation Lock: Disabled" ;;
  *)          warn "Không đọc được trạng thái Activation Lock (macOS cũ không hiển thị)" ;;
esac

# ---------- 8. Find My Mac ----------
header "Find My Mac"
if nvram -p 2>/dev/null | grep -q "fmm-mobileme-token-FMM"; then
  warn "Find My Mac đang BẬT — gắn với một tài khoản iCloud (mua máy cũ thì bắt người bán sign out)"
else
  ok "Find My Mac: tắt"
fi

# ---------- 9. iCloud ----------
header "Tài khoản iCloud"
ICLOUD=$(defaults read "$USER_HOME/Library/Preferences/MobileMeAccounts" Accounts 2>/dev/null | grep -m1 "AccountID" | sed 's/.*= "\(.*\)";/\1/')
if [ -n "$ICLOUD" ]; then
  warn "Đang đăng nhập iCloud: $ICLOUD"
else
  ok "Không có iCloud nào đăng nhập"
fi

# ---------- 10. FileVault ----------
header "FileVault"
FV=$(fdesetup status 2>/dev/null)
info "${FV:-Không đọc được}"
echo "$FV" | grep -qi "On" && warn "FileVault đang bật — mua máy cũ thì cần chắc chắn mình có quyền admin/mật khẩu"

# ---------- 11. SIP ----------
header "System Integrity Protection (SIP)"
SIP=$(csrutil status 2>/dev/null)
info "${SIP:-Không đọc được}"
echo "$SIP" | grep -qi "disabled" && warn "SIP đang TẮT — máy từng bị vọc sâu vào hệ thống"

# ---------- 12. Firmware password (chỉ Intel) ----------
if [ "$ARCH" = "x86_64" ]; then
  header "Firmware password (máy Intel)"
  if $IS_ROOT; then
    FW=$(firmwarepasswd -check 2>/dev/null)
    if echo "$FW" | grep -qi "Yes"; then
      bad "Firmware password đang BẬT — không có pass thì không boot được từ ổ khác / vào Recovery"
    else
      ok "Không có firmware password"
    fi
  else
    warn "Bỏ qua — cần sudo: sudo firmwarepasswd -check"
  fi
fi

# ---------- 13. Pin ----------
header "Pin"
BATT=$(system_profiler SPPowerDataType 2>/dev/null | grep -E "Cycle Count|Condition|Maximum Capacity")
if [ -n "$BATT" ]; then
  echo "$BATT" | sed 's/^ *//' | sed 's/^/  /'
else
  info "Không đọc được thông tin pin (Mac mini/desktop?)"
fi

# ---------- TỔNG KẾT ----------
header "TỔNG KẾT"
if [ "$FLAGS" -eq 0 ]; then
  printf "  ${GREEN}${BOLD}Sạch — không phát hiện MDM/DEP, Activation Lock hay khoá gì.${NC}\n"
else
  printf "  ${RED}${BOLD}Phát hiện %d vấn đề:${NC}${RED}${ISSUES}${NC}\n" "$FLAGS"
fi
if [ -n "$SERIAL" ]; then
  info ""
  info "Check bảo hành thủ công: https://checkcoverage.apple.com (serial: $SERIAL)"
fi
$IS_ROOT || { info ""; info "Lưu ý: chạy lại với sudo + có mạng để check DEP chính xác nhất."; }

exit 0
