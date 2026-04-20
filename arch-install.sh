#!/usr/bin/env bash
# =============================================================================
#  Arch Linux — Instalador Personalizado
#  Lenovo V15 G2 ALC | AMD Ryzen | nvme0n1 | Lima, Perú
#  Autor: william
#  Uso: Ejecutar desde la ISO de Arch Linux en modo live
# =============================================================================

set -e  # Detener si hay error

# ─────────────────────────────────────────────────────────────────────────────
#  VARIABLES — Edita esto antes de ejecutar
# ─────────────────────────────────────────────────────────────────────────────

HOSTNAME="archbook"              # Nombre del equipo
USERNAME="william"               # Nombre de usuario
DISK="/dev/nvme0n1"              # Disco principal (verifica con lsblk)
TIMEZONE="America/Lima"          # Zona horaria
LOCALE="en_US.UTF-8"             # Idioma del sistema
KEYMAP="us"                      # Distribución del teclado
WIFI_SSID=""                     # Nombre de tu red WiFi (dejar vacío si usas ethernet)
WIFI_PASS=""                     # Contraseña WiFi

# Contraseñas (cámbialas)
ROOT_PASSWORD="archroot123"
USER_PASSWORD="archuser123"

# ─────────────────────────────────────────────────────────────────────────────
#  PAQUETES BASE — Agrega o quita según necesites
# ─────────────────────────────────────────────────────────────────────────────

BASE_PACKAGES=(
    # Sistema base
    base
    linux
    linux-lts
    linux-firmware
    amd-ucode          # Microcódigo AMD (Ryzen)
    base-devel

    # Herramientas esenciales
    sudo
    nano
    vim
    git
    curl
    wget
    zip
    unzip

    # Red
    networkmanager
    network-manager-applet

    # Audio (pipewire)
    pipewire
    pipewire-alsa
    pipewire-pulse
    pipewire-jack
    wireplumber

    # Bluetooth
    bluez
    bluez-utils

    # Fuentes
    ttf-jetbrains-mono-nerd
    noto-fonts
    noto-fonts-emoji

    # Utils del sistema
    htop
    neofetch
    man-db
    bash-completion
)

# Paquetes adicionales opcionales — descomenta los que quieras
EXTRA_PACKAGES=(
    # thunar          # Gestor de archivos
    # firefox         # Navegador
    # alacritty       # Terminal
    # code            # VS Code (AUR)
    # docker          # Contenedores
    # python          # Python 3
    # nodejs npm      # Node.js
    # discord         # Discord (AUR)
    # spotify         # Spotify (AUR)
)

# ─────────────────────────────────────────────────────────────────────────────
#  FUNCIONES AUXILIARES
# ─────────────────────────────────────────────────────────────────────────────

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC}  $1"; }
success() { echo -e "${GREEN}[OK]${NC}    $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

confirm() {
    read -rp "${YELLOW}$1 [s/N]: ${NC}" response
    [[ "$response" =~ ^[sS]$ ]] || error "Instalación cancelada por el usuario."
}

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 0 — Validaciones iniciales
# ─────────────────────────────────────────────────────────────────────────────

info "Verificando entorno..."

[[ $EUID -ne 0 ]] && error "Ejecuta este script como root."

ls /sys/firmware/efi/efivars &>/dev/null || error "No estás en modo UEFI. Revisa la BIOS."

success "Sistema arrancado en modo UEFI."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 1 — WiFi (opcional)
# ─────────────────────────────────────────────────────────────────────────────

if [[ -n "$WIFI_SSID" ]]; then
    info "Conectando a WiFi: $WIFI_SSID"
    iwctl station wlan0 connect "$WIFI_SSID" --passphrase "$WIFI_PASS" || warn "No se pudo conectar al WiFi. Continúa manualmente."
fi

info "Verificando conexión a internet..."
ping -c 2 archlinux.org &>/dev/null || error "Sin conexión a internet. Conéctate manualmente y vuelve a ejecutar."
success "Conexión OK."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 2 — Reloj
# ─────────────────────────────────────────────────────────────────────────────

info "Sincronizando reloj..."
timedatectl set-ntp true
success "NTP activado."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 3 — Particionado
# ─────────────────────────────────────────────────────────────────────────────

info "Disco objetivo: $DISK"
lsblk "$DISK"
warn "Se BORRARÁ TODO el contenido de $DISK"
confirm "¿Confirmas que quieres continuar?"

info "Limpiando firmas previas..."
wipefs -af "$DISK"

info "Creando tabla de particiones GPT..."
parted -s "$DISK" \
    mklabel gpt \
    mkpart ESP fat32 1MiB 1025MiB \
    set 1 esp on \
    mkpart ROOT ext4 1025MiB 100%

EFI_PART="${DISK}p1"
ROOT_PART="${DISK}p2"

success "Particiones creadas: $EFI_PART (EFI) | $ROOT_PART (ROOT)"

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 4 — Formateo
# ─────────────────────────────────────────────────────────────────────────────

info "Formateando EFI ($EFI_PART) como FAT32..."
mkfs.fat -F32 "$EFI_PART"

info "Formateando ROOT ($ROOT_PART) como ext4..."
mkfs.ext4 -F "$ROOT_PART"

success "Formateo completo."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 5 — Montaje
# ─────────────────────────────────────────────────────────────────────────────

info "Montando particiones..."
mount "$ROOT_PART" /mnt
mkdir -p /mnt/boot/efi
mount "$EFI_PART" /mnt/boot/efi

success "Particiones montadas."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 6 — Instalación del sistema base
# ─────────────────────────────────────────────────────────────────────────────

info "Instalando sistema base (esto puede tardar varios minutos)..."
pacstrap -K /mnt "${BASE_PACKAGES[@]}"

success "Sistema base instalado."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 7 — fstab
# ─────────────────────────────────────────────────────────────────────────────

info "Generando fstab..."
genfstab -U /mnt >> /mnt/etc/fstab
success "fstab generado."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 8 — Configuración dentro del chroot
# ─────────────────────────────────────────────────────────────────────────────

info "Entrando al chroot para configurar el sistema..."

arch-chroot /mnt /bin/bash <<CHROOT

set -e

# Zona horaria
ln -sf /usr/share/zoneinfo/${TIMEZONE} /etc/localtime
hwclock --systohc

# Idioma
echo "${LOCALE} UTF-8" >> /etc/locale.gen
locale-gen
echo "LANG=${LOCALE}" > /etc/locale.conf
echo "KEYMAP=${KEYMAP}" > /etc/vconsole.conf

# Hostname
echo "${HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${HOSTNAME}.localdomain ${HOSTNAME}
EOF

# Red
systemctl enable NetworkManager
systemctl enable bluetooth

# Audio
systemctl --global enable pipewire
systemctl --global enable wireplumber

# Contraseña root
echo "root:${ROOT_PASSWORD}" | chpasswd

# Usuario
useradd -m -G wheel,audio,video,storage,optical -s /bin/bash ${USERNAME}
echo "${USERNAME}:${USER_PASSWORD}" | chpasswd

# Sudo para wheel
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

# GRUB
pacman -S --noconfirm grub efibootmgr
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=ARCH
grub-mkconfig -o /boot/grub/grub.cfg

echo "Chroot completado."
CHROOT

success "Configuración del sistema completada."

# ─────────────────────────────────────────────────────────────────────────────
#  FASE 9 — Finalizar
# ─────────────────────────────────────────────────────────────────────────────

info "Desmontando particiones..."
umount -R /mnt

echo ""
echo -e "${GREEN}╔═══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║   ¡Instalación completada exitosamente!   ║${NC}"
echo -e "${GREEN}╚═══════════════════════════════════════════╝${NC}"
echo ""
echo -e "  Usuario:   ${CYAN}${USERNAME}${NC}"
echo -e "  Hostname:  ${CYAN}${HOSTNAME}${NC}"
echo -e "  Timezone:  ${CYAN}${TIMEZONE}${NC}"
echo ""
echo -e "${YELLOW}Retira el USB y ejecuta: reboot${NC}"
echo ""