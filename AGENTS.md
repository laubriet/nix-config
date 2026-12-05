# AGENTS.md

Guide pour les agents (Claude Code, Codex, Cursor...) qui travaillent sur ce repo.
Le README s'adresse à l'humain (concepts, procédure d'installation) ; ce fichier donne le
contexte, les conventions et les pièges déjà rencontrés.

## Contexte

- Config NixOS (flake) d'un seul poste : **Dell Latitude 5530**, i7-1265U (Alder Lake-P, 12 threads),
  32 Go RAM, NVMe Samsung PM9A1, Intel Iris Xe, TPM2, pas de lecteur d'empreintes.
- Hôte unique `latitude` (`nixosConfigurations.latitude`), utilisateur unique `laubriet`, shell fish.
- Bureau **KDE Plasma 6** sous Wayland (Plasma ≥ 6.8 n'a plus de session X11).
- Usage : dev + ops (Go, Python, Kubernetes, OpenTofu, Teleport), géomatique, YubiKey (2 clés).
- **NixOS n'est pas encore installé.** La machine tourne sous Ubuntu 26.04 avec Nix installé :
  on peut évaluer et construire, mais **pas** `nixos-rebuild switch` / `nh os switch`.
- Le propriétaire écrit en français : répondre, commenter et documenter en **français**.

## Structure

```
flake.nix                                  inputs + nixosConfigurations.latitude (liste des modules)
flake.lock                                 versions figées (à committer)
hosts/latitude/configuration.nix           système : boot/Secure Boot, zram, btrfs (scrub, snapper),
                                           réseau, locale, Plasma, Stylix, son, YubiKey, utilisateur,
                                           nix-ld, podman, incus, nix, nh
hosts/latitude/disko.nix                   partitionnement déclaratif (ESP, LUKS2, btrfs, swapfile)
hosts/latitude/hardware-configuration.nix  PLACEHOLDER, remplacé à l'installation (voir Pièges)
home/laubriet.nix                          home-manager : paquets perso, git, fish, starship, nix-index,
                                           Ghostty, plasma-manager
README.md                                  doc humaine + procédure d'installation (Secure Boot, TPM, YubiKey)
```

Où mettre quoi :
- Besoin de root, service système, matériel, groupe, pare-feu -> `configuration.nix`.
- Paquet ou réglage propre à l'utilisateur -> `home/laubriet.nix`. Préférer un module
  `programs.<x>.enable` à `home.packages` quand il existe (configuration + thème Stylix appliqué).
- `environment.systemPackages` reste minimal (git, vim, wget, curl, sbctl).

## Inputs du flake

| Input | Branche/version | Rôle |
|---|---|---|
| nixpkgs | `nixos-26.11` | paquets + modules NixOS |
| home-manager | `release-26.11` (follows nixpkgs) | config utilisateur, intégré comme module NixOS |
| nixos-hardware | `master` | `common-cpu-intel`, `common-pc-laptop`, `common-pc-ssd` (pas de module Latitude 5530) |
| disko | tag `v1.13.0` (follows nixpkgs) | partitionnement + génération de fileSystems/LUKS/swap |
| lanzaboote | tag `v1.2.0` (follows nixpkgs) | Secure Boot |
| plasma-manager | `trunk` (follows nixpkgs + home-manager) | config KDE déclarative |
| stylix | `release-26.11` (follows nixpkgs) | thème unifié |
| nix-index-database | `main` (follows nixpkgs) | `nix-locate`, comma, command-not-found |

`nixos-hardware` garde son propre nixpkgs dans le lock (sert seulement à ses tests, sans effet).
Modules home-manager partagés : `home-manager.sharedModules` dans `flake.nix` (plasma-manager,
nix-index-database). Le module HM de Stylix est importé automatiquement par son module NixOS.

## Vérifier un changement

Un flake ne voit que les fichiers suivis par git : `git add` tout nouveau fichier avant d'évaluer
(les fichiers déjà suivis et modifiés sont vus sans `git add`).

```bash
# Évaluation complète (types, assertions, warnings) — le test minimal obligatoire
nix eval .#nixosConfigurations.latitude.config.system.build.toplevel.drvPath

# Warnings système et home-manager (doivent rester vides)
nix eval --json .#nixosConfigurations.latitude.config.warnings
nix eval --json .#nixosConfigurations.latitude.config.home-manager.users.laubriet.warnings

# Lire une valeur de config
nix eval .#nixosConfigurations.latitude.config.programs.nh.enable

# Vérifier qu'un paquet existe (et sa version) dans le nixpkgs verrouillé
nix eval --raw .#nixosConfigurations.latitude.pkgs.ghostty.version

# Construire un seul fichier généré plutôt que tout le système
nix build --no-link --print-out-paths \
  '.#nixosConfigurations.latitude.config.home-manager.users.laubriet.xdg.configFile."ghostty/config".source'

# Script de formatage disko (lecture seule, ne lance rien) : vérifier l'ordre des opérations
nix build --no-link --print-out-paths .#nixosConfigurations.latitude.config.system.build.formatScript

# Estimer ce qu'un build complet téléchargerait/compilerait (le build complet = plusieurs Go)
nix build --dry-run .#nixosConfigurations.latitude.config.system.build.toplevel
```

Sources des inputs (pour lire options et code) :
`nix eval --raw --impure --expr '(builtins.getFlake (toString ./.)).inputs.<input>.outPath'`.
Toujours vérifier qu'une option existe dans la version verrouillée avant de l'utiliser :
plusieurs options courantes ont été supprimées ou renommées dans 26.11 (voir Pièges).

## Décisions déjà prises (ne pas défaire sans demander)

- **Démarrage** : lanzaboote remplace systemd-boot (`boot.loader.systemd-boot` n'est pas activé).
  `autoGenerateKeys.enable = true` -> clés créées au 1er boot dans `/var/lib/sbctl`, artefacts non
  signés acceptés avant. Clés enrôlées à la main (`sbctl enroll-keys --microsoft`), pas d'auto-enroll.
- **Chiffrement** : LUKS2. Déverrouillage TPM2 (PCR 7), puis YubiKey FIDO2 (2 clés, enrôlées
  **sans PIN** : le TPM déverrouille déjà sans interaction, un PIN n'ajouterait presque rien et
  serait demandé même sans clé branchée), puis mot de passe. Enrôlement manuel par
  `systemd-cryptenroll` (README).
- **Disque** (disko.nix) : NVMe `/dev/nvme0n1`, GPT, ESP 1 Go (`/boot`, `umask=0077`), LUKS2
  `cryptroot` (`allowDiscards`), btrfs `-L nixos` avec sous-volumes `/root` -> `/`, `/home`,
  `/home/.snapshots` (imbriqué, sans point de montage), `/nix`, `/swap`. Options `compress=zstd`,
  `noatime`. Labels de partition générés par disko : `disk-main-ESP`, `disk-main-luks`.
- **Swap / hibernation** : zram (priorité 5, utilisé en premier) + fichier swap btrfs de 40 Go dans
  `/swap` (priorité par défaut, plus basse) pour l'hibernation. Pas de `boot.resumeDevice` ni de
  `resume_offset` : systemd (≥ 255) écrit l'emplacement dans la variable EFI `HibernateLocation`
  et l'initrd systemd la lit. Le noyau NixOS n'active pas le lockdown sous Secure Boot, donc
  l'hibernation reste possible.
- **Snapshots** : snapper sur `/home` seulement (horaire, 24 h / 7 j / 4 sem., `persistentTimer`,
  `ALLOW_USERS = laubriet`). La racine n'est pas snapshotée (les générations NixOS suffisent).
  `services.btrfs.autoScrub` mensuel sur `/`.
- **GPU** : `hardware.intelgpu.vaapiDriver = "intel-media-driver"` (option de nixos-hardware) ;
  ne pas ajouter les pilotes à la main dans `hardware.graphics.extraPackages`.
- **Énergie** : power-profiles-daemon + thermald (pas TLP / auto-cpufreq).
- **Nettoyage Nix** : `programs.nh.clean` (`--keep-since 14d --keep 5`). Ne pas réactiver `nix.gc`
  (conflit avec nh). Abréviations fish : `rebuild` = `nh os switch`, `update` = `nh os switch --update`.
- **Conteneurs** : Podman (`dockerCompat`, DNS du réseau par défaut) + `podman-compose` à la place
  de Docker. Pas de groupe `docker`. Incus est aussi activé (nécessite nftables).
- **Wayland** : `NIXOS_OZONE_WL=1` pour les apps Chromium/Electron. Si une app Electron a des
  problèmes d'affichage, c'est le premier suspect.
- **Thème** : Stylix, palette `catppuccin-mocha` (sombre), polices Noto Sans 10 (interface) et
  JetBrainsMono Nerd Font 11 (terminal, requise par les icônes eza/starship). Pas d'image de fond.
- **Terminal** : Ghostty (module HM, intégration fish), terminal par défaut de KDE, Ctrl+Alt+T
  (retiré à Konsole).
- **KDE** : plasma-manager avec `overrideConfig = true`.
- **Dev par projet** : les outils propres à un projet (nodejs, postgresql, gdal...) vont dans un
  `devShell` du projet chargé par direnv/nix-direnv, pas dans la config globale.
- **Navigateur** : Firefox (module système) + Chromium ; Zen Browser via Flatpak (Flathub ajouté à la main).

## Pièges connus

- **`hardware-configuration.nix` est factice** et sera remplacé par celui généré avec
  `nixos-generate-config --no-filesystems`. Il ne doit **jamais** contenir `fileSystems`,
  `boot.initrd.luks` ni `swapDevices` : disko les génère depuis `disko.nix` (doublon = conflit).
- **disko après l'installation** : modifier `disko.nix` ne reformate rien, seuls les montages
  changent. Un nouveau sous-volume doit aussi être créé à la main (`btrfs subvolume create`).
  Ne jamais lancer disko en mode `destroy`/`format` sur la machine installée.
- **Déverrouillage LUKS** : aucune option crypttab n'est nécessaire. Sans `tpm2-device=` ni
  `fido2-device=`, systemd-cryptsetup essaie lui-même tous les jetons de l'en-tête LUKS2 (TPM2,
  FIDO2), puis demande le mot de passe. Les plugins TPM2 et FIDO2 sont dans l'initrd par défaut
  (`boot.initrd.systemd.{tpm2,fido2}.enable` = true). Ajouter `fido2-device=auto` ferait passer
  la YubiKey **avant** le TPM.
- **Fichier swap btrfs** : doit rester dans un sous-volume dédié jamais snapshoté (`/swap`),
  NOCOW et sans compression (disko utilise `btrfs filesystem mkswapfile`).
- **Snapshots et gros volumes** : un snapshot n'inclut pas les sous-volumes imbriqués. Les
  données qui changent beaucoup dans `/home` (images Podman dans `~/.local/share/containers`,
  `~/.cache`) sont conservées par les snapshots jusqu'à 4 semaines ; si la place devient un
  problème, en faire des sous-volumes imbriqués (appartenant à l'utilisateur).
- **26.11 : initrd systemd par défaut.** `boot.initrd.systemd.enable = true` déclenche une assertion
  (« Scripted initrd has been removed »). Ne pas l'ajouter.
- **Stylix + Plasma** : la cible `qt` est désactivée (dans `configuration.nix` **et** dans
  `home/laubriet.nix`), sinon warning « platform other than 'qtct' unsupported ». Les apps Qt
  suivent le thème via la cible `kde`.
- **Stylix (cible kde)** écrit ses réglages dans `XDG_CONFIG_DIRS` avec des clés immuables
  (`[$i]` : polices, `LookAndFeelPackage`, `ColorScheme`). Ne pas définir couleurs, polices ou
  look-and-feel via plasma-manager : ce serait ignoré ou en conflit. Changer le thème -> options `stylix.*`.
- **Les cibles Stylix ne s'appliquent qu'aux modules HM `programs.*`.** Un paquet ajouté dans
  `home.packages` n'est pas thémé (c'est pour ça que btop passe par `programs.btop`).
  VSCodium reste volontairement dans `home.packages` : `programs.vscode` + Stylix rendrait
  `settings.json` en lecture seule.
- **plasma-manager `overrideConfig`** : à chaque activation, supprime `kdeglobals`, `kwinrc`,
  `kglobalshortcutsrc`, `kcminputrc`, `kxkbrc`, `powerdevilrc`, `plasma-localerc`, etc., puis les
  réécrit avec seulement ce qui est déclaré. Tout réglage fait dans Paramètres système est perdu
  au rebuild suivant -> le déclarer dans `programs.plasma`. Le fichier des panneaux/widgets
  (`plasma-org.kde.plasma.desktop-appletsrc`) n'est pas réinitialisé tant qu'on ne déclare pas
  `programs.plasma.panels`. `nix run github:nix-community/plasma-manager` (rc2nix) affiche la
  config KDE courante en Nix.
- **Raccourcis KDE** : un `.desktop` peut déclarer un raccourci par défaut (Konsole : Ctrl+Alt+T).
  Pour réattribuer une touche, vider l'ancien (`"services/<app>.desktop"._launch = [ ];`).
- **command-not-found** : désactivé de fait (pas de base de canaux avec les flakes). C'est
  nix-index (HM, `programs.nix-index`) qui fournit la suggestion dans fish. Ne pas activer
  `programs.command-not-found`.
- **Config Ghostty** : validée au build par `ghostty +validate-config` ; une clé invalide fait
  échouer le build HM.
- **Build complet** : lanzaboote est compilé localement (crates Rust, quelques minutes) ; xwayland
  aussi (variante NixOS avec chemin de polices, absente du cache). C'est normal.
- **Secure Boot avec nos clés** : les mises à jour BIOS via fwupd peuvent échouer (désactiver
  Secure Boot le temps de la mise à jour ou flasher via F12). Une mise à jour BIOS/dbx change la
  PCR 7 -> le TPM refuse, la YubiKey ou le mot de passe prennent le relais, puis réenrôler le TPM
  (`systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 <partition>`).
- **Suspend sur Alder Lake-P** : bug connu (écran noir ou blocage au réveil, VBT fournie par le
  fabricant incorrecte). Pas de correctif appliqué ; à traiter seulement si le problème apparaît
  (ArchWiki / NixOS Discourse « Freeze after wake from sleep/suspend with Intel Raptor Lake and Alder Lake-P »).

## Conventions

- Commentaires en français, concis, qui expliquent le **pourquoi** (beaucoup d'options sont
  commentées pour un débutant NixOS : garder ce niveau de pédagogie).
- Sections séparées par `# --- Titre ----...` ; aligner les commentaires de fin de ligne quand c'est lisible.
- Pas de nouveau fichier ou module sans raison : la config tient en 2 fichiers par choix.
  Si un fichier grossit trop, découper en modules importés (`imports = [ ./x.nix ];`) et les `git add`.
- Ne pas mettre de secrets ni l'email dans le repo (dépôt GitHub `laubriet/nix-config`). L'email git
  est un TODO, à gérer plus tard (sops-nix envisagé).
- Ne pas committer ni pousser sans demande explicite. Mettre à jour le README quand une
  commande quotidienne ou une étape d'installation change.
- `system.stateVersion` et `home.stateVersion` = `26.11` : ne jamais les changer.

## TODO / pistes non faites

- Email git (`home/laubriet.nix`), disposition clavier `us` ou `ca`.
- Palette Stylix définitive et fond d'écran (`stylix.image`).
- Hibernation automatique (`HandleLidSwitch = "suspend-then-hibernate"`, délai NixOS par défaut 1 h) :
  possible, pas activée.
- Proposés, pas appliqués : sops-nix ou agenix, outils CLI (uv, delta/difftastic, lazygit, atuin, just,
  k9s, kubectx, stern, kubecolor, helm, jujutsu), devenv, YubiKey pour sudo (`security.pam.u2f`),
  clés SSH `ed25519-sk`, Yubico Authenticator (`yubioath-flutter`), QGIS.
