#!/bin/bash
# Read-only host overview. See VISION.md and AGENTS.md.
# Usage: ./script.sh [--security]
#   --security  Opt in to SUID and file-capability checks (local filesystems only).
# Host findings are sensitive: nothing is transmitted, and outdata.txt is written
# only after the operator sees the report and explicitly confirms saving it.

set -euo pipefail
export LC_ALL=C

print_banner() {
    local banner_blue='' banner_reset=''
    if [ -t 1 ] && [ -z "${NO_COLOR+x}" ]; then
        banner_blue='\033[0;34m'
        banner_reset='\033[0m'
    fi

    printf '%b' "$banner_blue"
    cat << 'BANNER'
  ____            ___        __
 / ___| _   _ ___|_ _|_ __  / _| ___
 \___ \| | | / __|| || '_ \| |_ / _ \
  ___) | |_| \__ \| || | | |  _| (_) |
 |____/ \__, |___/___|_| |_|_|  \___/
        |___/
  Read-only Linux host overview
BANNER
    printf '%b\n' "$banner_reset"
}

print_banner

run_security=0
for arg in "$@"; do
    case "$arg" in
        --security)
            run_security=1
            ;;
        -h|--help)
            printf 'Usage: %s [--security]\n' "$0"
            exit 0
            ;;
        *)
            printf 'Okänt argument: %s (använd --security för säkerhetskontroller)\n' "$arg" >&2
            exit 2
            ;;
    esac
done

# =============================================================================
# DATA COLLECTION SECTION -- the single place where host data is gathered.
#
# Classification:
#   DISPLAY  = always displayed (read-only, minimal fields)
#   OPT-IN   = opt-in security check, only with --security
#   EXCLUDED = never collected, displayed, or saved
#
# Category           | Class   | Source command                            | Purpose
# -------------------+---------+-------------------------------------------+-------------------------------
# User info          | DISPLAY | ${USER} or id -un; date;                  | Current user/time; accounts
#                    |         | awk -F: '$7 ~ /sh$/' /etc/passwd          | with an active login shell
#                    |         |                                           | (name, uid, shell only)
# System info        | DISPLAY | uname -srm                                | Kernel name, release, arch
#                    |         |                                           | (hostname excluded)
# Hardware           | DISPLAY | lscpu; free -h (or free); uptime -p        | CPU model, RAM, uptime,
#                    |         | (or uptime); df -Ph /                     | root filesystem usage
# Network            | DISPLAY | ip -o -4 addr show scope global;          | Global IPv4 addresses and
#                    |         | ip -4 route show default                  | default route only
# Processes          | DISPLAY | ps -eo pid,user,pcpu,pmem,comm +          | Top 11 busy processes;
#                    |         | sort -k3,3nr | awk 'NR <= 11'             | argv/env excluded
# SUID files         | OPT-IN  | find / -xdev -perm -4000 -type f          | SUID on root local FS only
# File capabilities  | OPT-IN  | find / -xdev -type f -exec getcap {} +    | Capabilities on root local FS
#                    |         | (no getcap -r /, which crosses mounts)    | only (bounded by -xdev)
# Excluded           |EXCLUDED | /etc/passwd GECOS & home; process argv/   | No secrets/tokens/keys,
#                    |         | env; MAC/IPv6/full routes; remote mounts; | no remote/virtual FS scans,
#                    |         | whole-FS scans; credential material       | no writes, no escalation
#
# Optional tools (ip, getcap, lscpu, free, uptime, ps) are checked with
# command -v and report a clear fallback message when unavailable.
# Parsed commands run under LC_ALL=C; no GNU-only sed '\s' or find -path.
# Findings are shown on the terminal first and never transmitted; outdata.txt
# is written only after explicit user confirmation (default: do not save).
# =============================================================================

collect_report() {
    printf '%s\n' "[+] ANVÄNDARINFORMATION"
    printf 'Aktuell användare: %s\n' "${USER:-$(id -un 2>/dev/null || printf 'okänd')}"
    printf 'Datum: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    printf '%s\n' ""
    printf '%s\n' " Användare med aktivt shell ---"
    if [ -r /etc/passwd ]; then
        awk -F: '$7 ~ /sh$/ {printf "  %-16s uid=%-6s shell=%s\n", $1, $3, $7}' /etc/passwd
    else
        printf '%s\n' "  /etc/passwd kunde inte läsas"
    fi
    printf '%s\n' ""

    printf '%s\n' "[+] SYTEMINFORMATION"
    uname -srm
    printf '%s\n' ""

    printf '%s\n' "[+] HÅRDVARA"
    if command -v lscpu >/dev/null 2>&1; then
        cpu="$(lscpu | awk -F':[[:space:]]*' '/^Model name:/ {print $2}')"
        if [ -n "$cpu" ]; then
            printf 'CPU: %s\n' "$cpu"
        else
            printf '%s\n' "CPU: modellnamn saknas"
        fi
    else
        printf '%s\n' "CPU: lscpu saknas"
    fi
    if command -v free >/dev/null 2>&1; then
        if free_out="$(free -h 2>/dev/null)"; then
            printf '%s\n' "$free_out" | awk '/^Mem:/ {print "RAM: " $3 " använt av totalt " $2}'
        else
            printf '%s\n' "RAM: free -h saknas"
        fi
    else
        printf '%s\n' "RAM: free saknas"
    fi
    if command -v uptime >/dev/null 2>&1; then
        printf 'Drifttid: %s\n' "$(uptime -p 2>/dev/null || uptime)"
    else
        printf '%s\n' "Drifttid: uptime saknas"
    fi
    if df_out="$(df -Ph / 2>/dev/null)"; then
        printf '%s\n' "$df_out" | awk '$6 == "/" {print "Diskutrymme (/): " $3 " använt av " $2 " (" $5 " fullt)"}'
    else
        printf '%s\n' "Diskutrymme (/): df -Ph saknas"
    fi
    printf '%s\n' ""

    printf '%s\n' "[+] NÄTVERK"
    if command -v ip >/dev/null 2>&1; then
        printf '%s\n' "Nätverksinterfaces och globala IPv4-adresser:"
        addrs="$(ip -o -4 addr show scope global 2>/dev/null || true)"
        if [ -n "$addrs" ]; then
            printf '%s\n' "$addrs" | awk '{printf "  %s: %s\n", $2, $4}'
        else
            printf '%s\n' "  Inga globala IPv4-adresser hittades"
        fi
        printf '%s\n' ""
        printf '%s\n' "Standardroute:"
        routes="$(ip -4 route show default 2>/dev/null || true)"
        if [ -n "$routes" ]; then
            printf '%s\n' "$routes"
        else
            printf '%s\n' "  Ingen standardroute hittades"
        fi
    else
        printf '%s\n' "Nätverksinformation: ip saknas (iproute2)"
    fi
    printf '%s\n' ""

    printf '%s\n' "[+] AKTIVA PROCESSER"
    if command -v ps >/dev/null 2>&1; then
        printf '%-8s %-12s %-6s %-6s %s\n' "PID" "USER" "%CPU" "%MEM" "COMMAND"
        ps -eo pid,user,pcpu,pmem,comm |
            awk 'NR > 1' |
            sort -k3,3nr |
            awk 'NR <= 11'
    else
        printf '%s\n' "Aktiva processer: ps saknas"
    fi
    printf '%s\n' ""

    if [ "$run_security" -eq 1 ]; then
        printf '%s\n' "[+] SÄKERHETSKONTROLLER (opt-in, lokala filsystem)"
        printf '%s\n' "SUID-filer:"
        find / -xdev -perm -4000 -type f 2>/dev/null || true
        printf '%s\n' ""
        printf '%s\n' "File capabilities:"
        if command -v getcap >/dev/null 2>&1; then
            find / -xdev -type f -exec getcap {} + 2>/dev/null || true
        else
            printf '%s\n' "  getcap saknas (libcap-utils) - kapabilitetskontroll kunde inte köras"
        fi
    else
        printf '%s\n' "[+] SÄKERHETSKONTROLLER: hoppades över (använd --security för att aktivera)"
    fi
}

report="$(collect_report)"
printf '%s\n' "$report"

out_file="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)/outdata.txt"
save=no
if [ -t 0 ]; then
    printf 'Spara rapporten till outdata.txt? [y/N] '
    if IFS= read -r reply; then
        case "$reply" in
            [yY]|[yY][eE][sS]) save=yes ;;
        esac
    fi
fi
if [ "$save" = yes ]; then
    if [ -L "$out_file" ]; then
        printf 'Avbryter: %s är en symbolisk länk.\n' "$out_file" >&2
        exit 1
    fi
    if [ -e "$out_file" ] && [ ! -f "$out_file" ]; then
        printf 'Avbryter: %s är inte en vanlig fil.\n' "$out_file" >&2
        exit 1
    fi
    overwrite=yes
    if [ -f "$out_file" ]; then
        overwrite=no
        if [ -t 0 ]; then
            printf 'Filen %s finns redan. Skriv över? [y/N] ' "$out_file"
            if IFS= read -r reply_overwrite; then
                case "$reply_overwrite" in
                    [yY]|[yY][eE][sS]) overwrite=yes ;;
                esac
            fi
        fi
    fi
    if [ "$overwrite" = yes ]; then
        printf '%s\n' "$report" > "$out_file"
        printf 'Rapport sparad till %s\n' "$out_file"
    else
        printf '%s\n' "Rapporten sparades inte."
    fi
else
    printf '%s\n' "Rapporten sparades inte."
fi
