# =============================================================================
# PLACEHOLDER — À REMPLACER À L'INSTALLATION
#
# Ce fichier décrit le matériel (modules noyau, microcode...). Il est généré
# par l'installeur, SANS les systèmes de fichiers (disko.nix s'en charge) :
#
#   sudo nixos-generate-config --no-filesystems --root /mnt
#   cp /mnt/etc/nixos/hardware-configuration.nix hosts/latitude/
#
# Le contenu ci-dessous sert seulement à ce que le flake s'évalue avant
# l'installation. Ne pas y ajouter fileSystems, boot.initrd.luks ni swapDevices.
# =============================================================================
{ lib, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ "xhci_pci" "thunderbolt" "nvme" "usb_storage" "sd_mod" ];
  boot.kernelModules = [ "kvm-intel" ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
