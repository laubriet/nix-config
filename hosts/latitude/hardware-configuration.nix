# =============================================================================
# PLACEHOLDER — À REMPLACER À L'INSTALLATION
#
# Ce fichier décrit le matériel : disques, partitions, LUKS, modules noyau.
# Il est généré automatiquement par l'installeur NixOS :
#
#   sudo nixos-generate-config --root /mnt
#   cp /mnt/etc/nixos/hardware-configuration.nix hosts/latitude/
#
# Le contenu ci-dessous sert seulement à ce que le flake s'évalue
# (`nix flake check`) avant l'installation. NE PAS DÉMARRER AVEC.
# =============================================================================
{ lib, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ "xhci_pci" "thunderbolt" "nvme" "usb_storage" "sd_mod" ];
  boot.kernelModules = [ "kvm-intel" ];

  # Exemple de disque chiffré (LUKS). Les UUID réels viendront du fichier généré.
  boot.initrd.luks.devices."cryptroot".device = "/dev/disk/by-uuid/REPLACE-ME-LUKS";

  fileSystems."/" = {
    device = "/dev/mapper/cryptroot";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-uuid/REPLACE-ME-EFI";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
