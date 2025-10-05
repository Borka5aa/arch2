#!/usr/bin/env bash
set -euo pipefail

# ---------------------------
# Arch Linux Installer Script
# ---------------------------

# Ask user for variables
read -p "Please enter EFI partition (example /dev/sda1 or /dev/nvme0n1p1): " EFI
read -p "Please enter SWAP partition (example /dev/sda2): " SWAP
read -p "Please enter Root(/) partition (example /dev/sda3): " ROOT
read -p "Please enter your username: " USER
read -s -p "Please enter your password: " PASSWORD
echo
read -p "Please choose your desktop environment:
1. Gnome
2. KDE
3. XFCE
4. No Desktop
Choice: " DESKTOP
read -p "Please enter your timezone (example Europe/Sofia): " TIMEZONE

# ---------------------------
# Create Filesystems
# ---------------------------
echo -e "\nCreating Filesystems...\n"
mkfs.fat -F32 -n EFISYSTEMS "$EFI"
mkfs.ext4 -L ROOT "$ROOT"
mkswap "$SWAP"
swapon "$SWAP"

# ---------------------------
# Mount Partitions
# ---------------------------
mount "$ROOT" /mnt
mkdir -p /mnt/boot
mount "$EFI" /mnt/boot

# ---------------------------
# Install Base System
# ---------------------------
echo -e "\nInstalling Base System..."
pacstrap /mnt base base-devel linux linux-firmware --noconfirm --needed
pacstrap /mnt networkmanager network-manager-applet wireless_tools nano intel-ucode git --noconfirm --needed

# ---------------------------
# Generate fstab
# ---------------------------
genfstab -U /mnt >> /mnt/etc/fstab

# Add swap to fstab
echo "UUID=$(blkid -s UUID -o value $SWAP) none swap sw 0 0" >> /mnt/etc/fstab

# ---------------------------
# Bootloader
# ---------------------------
bootctl install --path /mnt/boot
echo "default arch" > /mnt/boot/loader/loader.conf

cat <<EOF > /mnt/boot/loader/entries/arch.conf
title   Arch Linux
linux   /vmlinuz-linux
initrd  /initramfs-linux.img
options root=UUID=$(blkid -s UUID -o value $ROOT) rw
EOF

# ---------------------------
# Chroot Configuration
# ---------------------------
cat <<CHROOTSCRIPT > /mnt/root/setup.sh
#!/usr/bin/env bash
set -euo pipefail

# User
useradd -m -G wheel,storage,power,audio $USER
echo "$USER:$PASSWORD" | chpasswd

# Sudoers
sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

# Locale and timezone
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

ln -sf /usr/share/zoneinfo/$TIMEZONE /etc/localtime
hwclock --systohc --utc

# Hostname
echo "arch" > /etc/hostname
cat <<HOSTS > /etc/hosts
127.0.0.1   localhost
::1         localhost
127.0.1.1   arch.localdomain arch
HOSTS

# Display & Audio Drivers
pacman -S xorg pulseaudio --noconfirm --needed

# Enable network
systemctl enable NetworkManager

# Desktop Environment
if [[ "$DESKTOP" == "1" ]]; then
    pacman -S gnome gdm --noconfirm --needed
    systemctl enable gdm
elif [[ "$DESKTOP" == "2" ]]; then
    pacman -S plasma sddm --noconfirm --needed
    systemctl enable sddm
elif [[ "$DESKTOP" == "3" ]]; then
    pacman -S xfce4 xfce4-goodies lightdm lightdm-gtk-greeter --noconfirm --needed
    systemctl enable lightdm
else
    echo "No Desktop Environment will be installed."
fi

echo "--------------------------------------------------"
echo "Arch Linux setup complete. You can reboot now!"
echo "--------------------------------------------------"
CHROOTSCRIPT

# Make script executable inside chroot
chmod +x /mnt/root/setup.sh

# ---------------------------
# Enter chroot and run setup
# ---------------------------
arch-chroot /mnt /root/setup.sh

# Clean up
rm /mnt/root/setup.sh

echo "------------------------------------------"
echo "Installation finished. You can reboot now."
echo "------------------------------------------"
