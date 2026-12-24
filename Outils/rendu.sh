# rendu.sh textures | rendu.sh vue sortie.png LxH "az=..&el=.."
cd "$(dirname "$0")"; E="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"; D="$(pwd -W)"; U="file:///${D// /%20}"
shot(){ "$E" --headless=new --disable-gpu-sandbox --allow-file-access-from-files --hide-scrollbars --force-device-scale-factor=1 --user-data-dir="$(cygpath -w "${TMPDIR:-/tmp}")\\edge-routez-$$" --no-first-run --virtual-time-budget=20000 --window-size=$((${2%x*}+100)),$((${2#*x}+300)) --screenshot="$(cygpath -w "$(realpath -m "$1")")" "$U/$3&w=${2%x*}&h=${2#*x}" >/dev/null 2>&1; powershell -NoProfile -Command "Add-Type -A System.Drawing; \$p='$(cygpath -w "$(realpath -m "$1")")'; \$b=[Drawing.Bitmap]::FromFile(\$p); \$c=\$b.Clone([Drawing.Rectangle]::new(0,0,${2%x*},${2#*x}),[Drawing.Imaging.PixelFormat]::Format24bppRgb); \$b.Dispose(); \$c.Save(\$p)"; ls -la "$1"; }
if [ "$1" = textures ]; then R=../Resources; mkdir -p $R
 for t in reservoir:3072x1844 carenage:3072x1844 pneu:4096x1024 compteur:1280x600 plaque:680x448 carbone:256x256 etiquette:800x400 fourreau:512x1024 radiateur:256x256 studio:1024x512; do shot $R/${t%%:*}.png ${t##*:} "textures/dessin.html?n=${t%%:*}"; done
elif [ "$1" = une ]; then shot ../Resources/$2.png $3 "textures/dessin.html?n=$2"
else shot "$1" "$2" "apercu.html?$3"; fi
