# nix-config

Configuration NixOS pour mon Dell Latitude 5530 (i7-1265U, Intel Iris Xe), bureau GNOME.

## Structure

```
flake.nix                                  Point d'entrée : dépendances (inputs) + machine "latitude" (outputs)
flake.lock                                 Versions exactes figées des inputs (généré, à committer)
hosts/latitude/configuration.nix           Config système : Secure Boot, réseau, GNOME, thème, son, utilisateur, podman...
hosts/latitude/disko.nix                   Partitionnement : ESP + LUKS2 + btrfs (sous-volumes, swap/hibernation)
hosts/latitude/hardware-configuration.nix  Modules noyau/matériel — généré à l'installation (--no-filesystems)
home/laubriet.nix                          Config utilisateur (home-manager) : paquets, git, fish, Ghostty, réglages GNOME (dconf)
home/mapgears.nix                          Travail Mapgears : devenv, outils Kubernetes, tshssh, khronos, arcanist
pkgs/khronos.nix                           Construction de khronos-go (feuilles de temps Mapgears)
AGENTS.md                                  Contexte, décisions et pièges pour les agents IA (Claude Code...)
```

## Concepts clés NixOS

- **Déclaratif** : on ne fait plus `apt install`. On ajoute le paquet dans un fichier `.nix`, puis on reconstruit.
  Le système = exactement ce qui est décrit dans ce repo.
- **Générations** : chaque `nixos-rebuild switch` crée une nouvelle génération. L'ancienne reste disponible
  dans le menu de démarrage -> rollback trivial si quelque chose casse.
- **Flake** : `flake.lock` fige les versions de nixpkgs/home-manager -> reproductible.
- **home-manager** : gère `~` (dotfiles, paquets perso) de façon déclarative. Ici intégré au système,
  donc une seule commande applique tout.
- **/nix/store** : tous les paquets vivent là, isolés par hash. Plusieurs versions cohabitent sans conflit.

## Commandes du quotidien

```bash
# Appliquer la config (abréviation fish : rebuild) — affiche le diff des paquets avant
nh os switch

# Tester sans rendre permanent (perdu au reboot)
nh os test

# Mettre à jour les versions (flake.lock) puis appliquer (abréviation fish : update)
nh os switch --update

# Revenir à la génération précédente
sudo nixos-rebuild switch --rollback

# Lister les générations
nixos-rebuild list-generations

# Lancer un programme sans l'installer (comma)
, cowsay hello

# Quel paquet fournit ce fichier ?
nix-locate bin/ffmpeg

# Chercher un paquet
nix search nixpkgs ripgrep     # ou https://search.nixos.org
```

Les nouveaux fichiers doivent être `git add` avant un rebuild (un flake ne voit que les fichiers suivis par git).

Réglages du bureau GNOME : app Paramètres, sauf quelques clés déclarées dans `dconf.settings`
(`home/laubriet.nix`) : extensions activées, disposition clavier, Super+T -> Ghostty. Une clé déclarée
est réécrite à chaque rebuild. Pour trouver le nom d'une clé à déclarer : lancer `dconf watch /`,
puis changer le réglage dans Paramètres. Extensions installées : Paramètres -> app « Extensions ».

## Installation (plus tard)

Disque : LUKS2 déverrouillé automatiquement par le TPM2 (si Secure Boot est intact), sinon par la
clé de récupération (pas de mot de passe).

### 1. Avant

- Sauvegarder `~` (ssh, gnupg, kube, Repos, Documents...).
- BIOS Dell (F2) : définir un **mot de passe administrateur BIOS** (sinon n'importe qui peut
  désactiver Secure Boot ou changer les clés). Désactiver Secure Boot le temps de l'installation.

### 2. Installer

Le disque est **entièrement effacé** puis partitionné par disko selon `hosts/latitude/disko.nix` :
ESP 1 Go + LUKS2 (`cryptroot`) contenant un btrfs (sous-volumes `/`, `/home`, `/nix`, `/swap` avec
un fichier swap de 40 Go pour l'hibernation). Pas besoin de l'installeur graphique.

1. Booter l'ISO NixOS 26.11 (minimale ou graphique), se connecter au réseau
   (`nmtui` sur l'ISO minimale), puis :
   ```bash
   sudo -i
   nix-shell -p git gh
   git clone https://github.com/laubriet/nix-config /tmp/nix-config
   # (repo privé : `gh auth login` puis `gh repo clone laubriet/nix-config /tmp/nix-config`)
   ```
2. Partitionner, chiffrer, formater et monter dans `/mnt`. **Efface tout le disque.**
   disko demande un mot de passe LUKS **provisoire** (sert jusqu'à l'étape 4, puis supprimé) :
   ```bash
   nix --extra-experimental-features 'nix-command flakes' \
     run github:nix-community/disko/v1.13.0 -- \
     --mode destroy,format,mount --flake /tmp/nix-config#latitude
   ```
3. Générer la config matérielle **sans** les systèmes de fichiers (disko les fournit) :
   ```bash
   nixos-generate-config --no-filesystems --root /mnt
   cp /mnt/etc/nixos/hardware-configuration.nix /tmp/nix-config/hosts/latitude/
   git -C /tmp/nix-config add -A
   ```
4. Installer, définir le mot de passe utilisateur, copier le repo :
   ```bash
   nixos-install --flake /tmp/nix-config#latitude --no-root-passwd
   nixos-enter --root /mnt -c 'passwd laubriet'
   mkdir -p /mnt/home/laubriet/Repos
   cp -r /tmp/nix-config /mnt/home/laubriet/Repos/nix-config
   nixos-enter --root /mnt -c 'chown -R laubriet:users /home/laubriet/Repos'
   reboot
   ```
5. Au premier boot (mot de passe LUKS demandé) : committer et pousser le nouveau
   `hardware-configuration.nix`. Les Flatpaks (Zen Browser, Spotify) s'installent
   seuls depuis Flathub à l'ouverture de session (nix-flatpak, `home/laubriet.nix`) ;
   suivre l'avancement : `journalctl --user -u flatpak-managed-install -f`.

### 3. Secure Boot (lanzaboote)

Les clés sont créées automatiquement dans `/var/lib/sbctl` au boot suivant.

1. Redémarrer, puis `nh os switch` (signe le noyau/initrd avec les clés maintenant présentes).
   `sudo sbctl verify` : tout doit être signé (sauf les fichiers `kernel-*`, c'est normal).
2. BIOS (F2) -> Secure Boot -> activer Secure Boot -> Expert Key Management : activer le mode
   personnalisé et **supprimer seulement la clé PK** (passe le firmware en *Setup Mode*).
   Ne pas tout effacer (on perdrait la liste de révocation dbx). Les libellés varient selon la version du BIOS.
3. De retour sous NixOS :
   ```bash
   sudo sbctl enroll-keys --microsoft   # nos clés + celles de Microsoft (firmware, cartes)
   ```
4. Redémarrer. `bootctl status` doit afficher `Secure Boot: enabled (user)`.

### 4. Déverrouillage TPM2 + clé de récupération

Résultat voulu : TPM2 (automatique) + clé de récupération (secours), **plus de mot de passe**.
Le mot de passe provisoire saisi à l'installation n'est supprimé qu'**après** avoir vérifié la clé
de récupération : sans elle, un TPM qui refuse (mise à jour BIOS/dbx) rend le disque illisible.
La partition LUKS a un label fixe (défini par disko) : `/dev/disk/by-partlabel/disk-main-luks`.

```bash
# 1. TPM2, lié à l'état Secure Boot (PCR 7) : seul NOTRE NixOS signé peut déverrouiller
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-main-luks

# 2. Clé de récupération générée et affichée une seule fois. La noter HORS de l'ordinateur
#    (gestionnaire de mots de passe + papier). Ses caractères (modhex) se tapent pareil en
#    QWERTY, AZERTY ou clavier canadien : utile à l'invite du boot.
sudo systemd-cryptenroll --recovery-key /dev/disk/by-partlabel/disk-main-luks

# 3. Tester la clé notée (la retaper, ne pas la coller) : doit répondre « OK »
sudo cryptsetup open --test-passphrase /dev/disk/by-partlabel/disk-main-luks && echo OK

# 4. Supprimer le mot de passe provisoire
sudo systemd-cryptenroll --wipe-slot=password /dev/disk/by-partlabel/disk-main-luks

# 5. Vérifier : il ne reste que tpm2 et recovery
sudo systemd-cryptenroll /dev/disk/by-partlabel/disk-main-luks
```

Au boot : TPM OK -> rien à faire. TPM refuse (Secure Boot désactivé, clés changées, mise à jour
BIOS/dbx) -> l'invite demande une phrase de passe : taper la clé de récupération (avec les tirets).
Puis réautoriser le TPM (la commande demande la clé de récupération) :

```bash
sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 /dev/disk/by-partlabel/disk-main-luks
```

Nouvelle clé de récupération (perdue ou compromise) : `--wipe-slot=recovery --recovery-key`,
puis la tester avant de jeter l'ancienne note.

### 5. Disque au quotidien

```bash
snapper -c home list                       # snapshots de /home (un par heure, rotation 24 h / 7 j / 4 sem.)
ls /home/.snapshots/<n>/snapshot/          # récupérer un fichier : le copier depuis là
sudo btrfs filesystem usage /              # place réelle (df est approximatif avec btrfs)
sudo compsize -x /                         # gain de la compression zstd (nix-shell -p compsize)
systemctl hibernate                        # hibernation
```

Mises à jour BIOS par `fwupd` : avec nos propres clés Secure Boot, elles peuvent échouer. Désactiver
Secure Boot le temps de la mise à jour, ou flasher depuis le BIOS (F12 -> BIOS Flash Update).

Identité git : l'email n'est pas dans le repo. Le créer une fois à la main (fichiers inclus par
`programs.git.includes` dans `home/laubriet.nix`) :

```bash
git config -f ~/.config/git/identity           user.email <email perso>
git config -f ~/.config/git/identity-mapgears  user.email <email Mapgears>   # dépôts proj.mapgears.com
git config user.email                          # vérifier dans un dépôt
```

## TODO

- Disposition clavier (`us` ou `ca`) dans `configuration.nix`
- Thème : palette Stylix (`stylix.base16Scheme`) et fond d'écran (`stylix.image`) dans `configuration.nix`
