# =============================================================================
# Partitionnement du disque (disko).
#
# Ce fichier sert deux fois :
#  1. À l'installation, disko EFFACE le disque puis le partitionne, chiffre et
#     formate selon ce plan (commande dans le README).
#  2. Ensuite, il génère automatiquement fileSystems, boot.initrd.luks et
#     swapDevices : rien de tout ça ne doit être écrit ailleurs
#     (hardware-configuration.nix est généré avec --no-filesystems).
#
# Plan (NVMe 1 To) :
#   nvme0n1p1  1 Go     ESP (vfat)            -> /boot   (noyaux signés par lanzaboote)
#   nvme0n1p2  reste    LUKS2 "cryptroot"
#                         └─ btrfs, sous-volumes :
#                              /root            -> /
#                              /home            -> /home
#                              /home/.snapshots    (snapshots snapper de /home)
#                              /nix             -> /nix
#                              /swap            -> /swap  (fichier swap 40 Go, hibernation)
#
# Modifier ce fichier APRÈS l'installation ne reformate rien : seuls les points
# de montage changent. Ajouter un sous-volume = le créer à la main
# (`sudo btrfs subvolume create ...`) en plus de le déclarer ici.
# =============================================================================
{
  disko.devices.disk.main = {
    type = "disk";
    # Disque unique du portable. Utilisé seulement au formatage : les montages
    # passent ensuite par les labels de partition (disk-main-ESP, disk-main-luks).
    device = "/dev/nvme0n1";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";                          # large : plusieurs générations de noyau + initrd
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];    # lisible par root seul (seed aléatoire, clés)
          };
        };

        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";                 # -> /dev/mapper/cryptroot
            extraFormatArgs = [ "--type" "luks2" ];  # LUKS2 requis pour TPM2
            # Pas de passwordFile : disko demande un mot de passe provisoire au
            # formatage. Après l'installation : TPM2 + clé de récupération, puis
            # suppression du mot de passe (README).
            settings.allowDiscards = true;      # TRIM jusqu'au SSD (fuite mineure : blocs vides visibles)
            content = {
              type = "btrfs";
              extraArgs = [ "-f" "-L" "nixos" ];
              subvolumes =
                let
                  # compress=zstd : moins d'écritures et de place ; noatime : pas
                  # d'écriture à chaque lecture de fichier.
                  opts = [ "compress=zstd" "noatime" ];
                in
                {
                  "/root" = { mountpoint = "/"; mountOptions = opts; };
                  "/home" = { mountpoint = "/home"; mountOptions = opts; };
                  # Imbriqué dans /home : apparaît tout seul en /home/.snapshots.
                  # Un snapshot n'inclut pas les sous-volumes imbriqués (pas de récursion).
                  "/home/.snapshots" = { };
                  "/nix" = { mountpoint = "/nix"; mountOptions = opts; };
                  # Sous-volume dédié : un fichier swap btrfs ne peut pas être dans
                  # un sous-volume snapshoté. disko crée le fichier (NOCOW, sans
                  # compression) et l'ajoute à swapDevices. Taille >= RAM (32 Go)
                  # pour pouvoir hiberner même avec beaucoup de mémoire utilisée.
                  "/swap" = {
                    mountpoint = "/swap";
                    mountOptions = [ "noatime" ];
                    swap.swapfile.size = "40G";
                  };
                };
            };
          };
        };
      };
    };
  };
}
