#!/bin/bash
exec > >(tee outdata.txt)
BLUE='\033[0;34m'
RESET='\033[0m'
clear
echo -e "${BLUE}"
cat << "EOF"
  ____            ___        __      
 / ___| _   _ ___|_ _|_ __  / _| ___ 
 \___ \| | | / __|| || '_ \| |_ / _ \
  ___) | |_| \__ \| || | | |  _| (_) |
 |____/ \__, |___/___|_| |_|_|  \___/ 
        |___/                         
EOF
echo -e "${RESET}"
echo ""
echo -e "${BLUE}[+] ANVÄNDARINFORMATION${RESET}"
echo "Aktuell användare: "
echo $USER
echo "Datum: $(date '+%Y-%m-%d %H:%M:%S')"
echo ""
echo -e "${BLUE} Användare med aktivt shell --- ${RESET}"
cat /etc/passwd | grep "sh$"
echo ""
echo -e "${BLUE}[+] SYTEMINFORMATION${RESET}"
uname -a
echo ""
echo -e "${BLUE}[+] HÅRDVARA ${RESET}"
lscpu | grep "Model name" | sed 's/Model name:\s*/CPU: /'
free -h | awk '/^Mem:/ {print "RAM: " $3 " använt av totalt " $2}'
echo "Drifttid: $(uptime -p)"
df -h / | awk 'NR==2 {print "Diskutrymme (/): " $3 " använt av " $2 " (" $5 " fullt)"}'
echo ""
echo -e "${BLUE}[+] NÄTVERK ${RESET}"
echo "Nätverksinterace och IP-adresser: "
ip a
echo ""
echo "Routingtabell: "
ip route
echo""
echo -e "${BLUE}[+] AKTIVA PROCESSER ${RESET}"
ps aux --sort=-%cpu | head -n12
echo ""
echo -e "${BLUE}[+] SÄKERHETSKONTROLLER ${RESET}"
echo ""
# Källa: LinPEAS - suid.sh.
# Kontrollerar filer med SUID aktiverat.
echo "SUID-filer:"
find / -perm -4000 -type f ! -path "/dev/*" 2>/dev/null
echo ""
# Källa: LinPEAS - linpeas.sh.
# Kontrollerar vilka filer som har tilldelats Linux capabilities.
echo "File capabilities:"
getcap -r / 2>/dev/null
