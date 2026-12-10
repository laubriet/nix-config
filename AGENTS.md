# AGENTS.md

Guide pour les agents (Claude Code, Codex, Cursor...) qui travaillent sur ce repo.
Le README s'adresse à l'humain (concepts, procédure d'installation) ; ce fichier donne le
contexte, les conventions et les pièges déjà rencontrés.

## Contexte

- Config NixOS (flake) d'un seul poste : **Dell Latitude 5530**, i7-1265U (Alder Lake-P, 12 threads),
  32 Go RAM, NVMe Samsung PM9A1, Intel Iris Xe, TPM2, pas de lecteur d'empreintes.
- Hôte unique `latitude` (`nixosConfigurations.latitude`), utilisateur unique `laubriet`, shell fish.
- Bureau **GNOME** (Wayland, GDM, XWayland pour les applis X11).
- Usage : dev + ops (Go, Python, Kubernetes, OpenTofu, Teleport), géomatique, YubiKey (2 clés).
- **NixOS est installé** (26.11) sur la machine : on peut évaluer, construire et appliquer
  (`nh os switch`, abréviation fish `rebuild`). Ne lancer un switch que sur demande du propriétaire.
- Le propriétaire écrit en français : répondre, commenter et documenter en **français**.

## Structure

```
flake.nix                                  inputs + nixosConfigurations.latitude (liste des modules)
flake.lock                                 versions figées (à committer)
hosts/latitude/configuration.nix           système : boot/Secure Boot, zram, btrfs (scrub, snapper),
                                           réseau, locale, GNOME, Stylix, son, YubiKey, utilisateur,
                                           nix-ld, podman, incus, nix, nh
hosts/latitude/disko.nix                   partitionnement déclaratif (ESP, LUKS2, btrfs, swapfile)
hosts/latitude/hardware-configuration.nix  généré à l'installation (--no-filesystems, voir Pièges)
home/laubriet.nix                          home-manager : paquets perso, Flatpaks, git, fish, starship, nix-index,
                                           Ghostty, bureau GNOME (applis, dconf) ; importe home/mapgears.nix
home/mapgears.nix                          home-manager : travail Mapgears (devenv,
                                           helm/k9s/kubectx/argocd, variables Teleport/Jenkins, tshssh)
pkgs/khronos.nix                           dérivation Go de khronos-go (utilisée par home/mapgears.nix)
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
| stylix | `release-26.11` (follows nixpkgs) | thème unifié |
| nix-index-database | `main` (follows nixpkgs) | `nix-locate`, comma, command-not-found |
| nix-flatpak | tag `v0.8.0` | Flatpaks déclaratifs (module home-manager) |
| khronos-go | Phabricator Mapgears en `git+ssh` (`flake = false`, privé) | sources de khronos (`pkgs/khronos.nix`) ; accès par la clé SSH de l'utilisateur |

`nixos-hardware` garde son propre nixpkgs dans le lock (sert seulement à ses tests, sans effet).
Modules home-manager partagés : `home-manager.sharedModules` dans `flake.nix` (nix-index-database, nix-flatpak). Le module HM de Stylix est importé automatiquement par son module NixOS.
Les inputs sont passés aux modules home-manager par `home-manager.extraSpecialArgs` (`inputs`).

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
- **Chiffrement** : LUKS2. Déverrouillage par **TPM2 seul** (PCR 7, sans PIN) ; pas de YubiKey
  FIDO2 pour LUKS (choix du propriétaire). Secours : **clé de récupération seule**
  (`--recovery-key`) ; le mot de passe saisi au formatage disko est provisoire et supprimé
  (`--wipe-slot=password`) une fois la clé testée. Ne jamais retirer la clé de récupération.
  Enrôlement manuel par `systemd-cryptenroll` (README).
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
- **Énergie** : power-profiles-daemon + thermald (pas TLP / auto-cpufreq). Service
  `power-profile-auto` (udev + démarrage + réveil) : secteur = `performance` + turbo,
  batterie = `power-saver` + `intel_pstate/no_turbo=1`.
  Le service est `wantedBy graphical.target` (pas `multi-user.target` : ppd démarre après
  `multi-user.target`, ce qui créerait un cycle d'ordre et ferait échouer le switch).
- **Nettoyage Nix** : `programs.nh.clean` (`--keep-since 14d --keep 5`). Ne pas réactiver `nix.gc`
  (conflit avec nh). Abréviations fish : `rebuild` = `nh os switch`, `update` = `nh os switch --update`.
- **Conteneurs** : Podman (`dockerCompat`, DNS du réseau par défaut) + `podman-compose` à la place
  de Docker. Pas de groupe `docker`. Incus est aussi activé (nécessite nftables).
  Noms d'image courts -> `docker.io` (`registries.settings.unqualified-search-registries` ;
  `registries.search` est supprimée en 26.11). Identifiants des registres dans
  `~/.config/containers/auth.json` (`REGISTRY_AUTH_FILE`, `home/laubriet.nix`) pour survivre au reboot.
- **Wayland** : `NIXOS_OZONE_WL=1` pour les apps Chromium/Electron. Si une app Electron a des
  problèmes d'affichage, c'est le premier suspect.
  Portail XDG GlobalShortcuts désactivé (`xdg.portal.config.gnome`, valeur `none`) : sinon GNOME
  demande « Ajouter un raccourci » à chaque focus des apps Electron (Bruno). Ce fichier remplace
  celui de GNOME : garder les lignes `default` et `Secret` recopiées.
- **Thème** : Stylix, palette `catppuccin-mocha` (sombre), polices Noto Sans 10 (interface) et
  JetBrainsMono Nerd Font 11 (terminal, requise par les icônes eza/starship). Pas d'image de fond.
- **Terminal** : Ghostty (module HM, intégration fish), ouvert par Super+T (raccourci déclaré en
  dconf). Pas d'autre terminal installé (gnome-console exclu avec `core-apps`).
- **Bureau** : GNOME (`services.desktopManager.gnome` + `services.displayManager.gdm`), remplace
  COSMIC (lui-même successeur de KDE Plasma). Installation **minimale** :
  `services.gnome.core-apps.enable = false`, `gnome-tour` exclu ; les applis voulues (nautilus,
  loupe, papers, éditeur, calculatrice, file-roller, baobab) sont dans `home.packages`
  (`home/laubriet.nix`), Disques via `programs.gnome-disks`. Extension : appindicator.
- **Réglages GNOME** : toute la conf GNOME est déclarée dans `dconf.settings` (`home/laubriet.nix`) :
  extensions, applis épinglées (`favorite-apps`), boutons de fenêtre, batterie en %, nettoyage
  corbeille, raccourcis, disposition clavier. Un nouveau réglage s'ajoute là (clé trouvée avec
  `dconf watch /`), pas seulement dans Paramètres.
- **Extensions GNOME** : appindicator, clipboard-indicator, tiling-shell, dash-to-dock (à gauche),
  weather-or-not (requiert `gnome-weather`, aussi dans `home.packages`) ; GSConnect via `programs.kdeconnect` (système, ouvre les ports 1714-1764).
  Toute extension doit aussi figurer dans `enabled-extensions` (sinon installée mais inactive).
- **Raccourcis** : Super+1..9 = applis épinglées, Ctrl+Alt+1..4 = changer d'espace de travail,
  Super+Maj+1..4 = y envoyer la fenêtre, Super+Q = fermer, Super+E = Fichiers, Super+T = Ghostty,
  Alt+Tab = par fenêtre (Super+Tab = par appli). Dash to Dock prend Super+Q et Super+Maj+N par
  défaut : ses clés `shortcut` et `app-shift-hotkey-N` sont vidées.
- **Clavier** : QWERTY `us`, Caps Lock = touche Compose (`compose:caps`) pour les accents
  (Caps ' e -> é). Déclaré dans dconf (`xkb-options`, session) et `services.xserver.xkb.options` (GDM).
- **Claude Code** : `programs.claude-code.enable` (HM, paquet nixpkgs) **sans** `settings` : déclarer
  des réglages rendrait `~/.claude/settings.json` en lecture seule.
  Les commandes `tsh` demandent toujours une confirmation (règle `ask` + hook `PreToolUse`
  qui attrape `tsh` dans `bash -c`, pipes...) : fusionnées dans `settings.json` par
  `home.activation.claudeAskTsh` (`home/mapgears.nix`), le reste du fichier reste libre.
- **Dev par projet** : les outils propres à un projet (nodejs, postgresql, gdal...) vont dans un
  `devShell` du projet chargé par direnv/nix-direnv, pas dans la config globale.
- **Identité git** : `user.name` dans `programs.git.settings` ; les emails sont hors du repo, dans
  `~/.config/git/identity` (perso) et `~/.config/git/identity-mapgears` (inclus si un remote pointe
  vers `proj.mapgears.com`), créés à la main (README). Ne pas mettre d'email dans le repo.
- **Navigateur** : ungoogled-chromium (par défaut) + Firefox (module système) ; Zen Browser via Flatpak.
  Le navigateur par défaut est réglé à la main (`xdg-settings set default-web-browser
  chromium-browser.desktop`), pas par `xdg.mimeApps` : ce module rendrait `~/.config/mimeapps.list`
  en lecture seule, alors que Slack, Bruno et Claude Code y enregistrent leurs liens.
- **Flatpak** : déclaratif avec nix-flatpak (module HM) : `services.flatpak.packages` dans
  `home/laubriet.nix` (installation `--user`, remote flathub ajouté par le module, mise à jour
  auto hebdomadaire). Spotify, Zen et Obsidian passent par là (Obsidian : le paquet nixpkgs
  tourne sur l'Electron de nixpkgs et plante au démarrage, voir le commentaire). `uninstallUnmanaged` reste à `false`
  (ne pas supprimer les Flatpaks installés à la main). `services.flatpak.enable` reste côté système.

## Pièges connus

- **`hardware-configuration.nix`** a été généré avec `nixos-generate-config --no-filesystems`.
  S'il est régénéré, garder `--no-filesystems` : il ne doit **jamais** contenir `fileSystems`,
  `boot.initrd.luks` ni `swapDevices` : disko les génère depuis `disko.nix` (doublon = conflit).
- **disko après l'installation** : modifier `disko.nix` ne reformate rien, seuls les montages
  changent. Un nouveau sous-volume doit aussi être créé à la main (`btrfs subvolume create`).
  Ne jamais lancer disko en mode `destroy`/`format` sur la machine installée.
- **Déverrouillage LUKS** : aucune option crypttab n'est nécessaire. Sans `tpm2-device=`,
  systemd-cryptsetup essaie lui-même les jetons de l'en-tête LUKS2 (TPM2), puis demande le mot
  de passe. Le plugin TPM2 est dans l'initrd par défaut (`boot.initrd.systemd.tpm2.enable` = true).
- **Fichier swap btrfs** : doit rester dans un sous-volume dédié jamais snapshoté (`/swap`),
  NOCOW et sans compression (disko utilise `btrfs filesystem mkswapfile`).
- **Snapshots et gros volumes** : un snapshot n'inclut pas les sous-volumes imbriqués. Les
  données qui changent beaucoup dans `/home` (images Podman dans `~/.local/share/containers`,
  `~/.cache`) sont conservées par les snapshots jusqu'à 4 semaines ; si la place devient un
  problème, en faire des sous-volumes imbriqués (appartenant à l'utilisateur).
- **26.11 : initrd systemd par défaut.** `boot.initrd.systemd.enable = true` déclenche une assertion
  (« Scripted initrd has been removed »). Ne pas l'ajouter.
- **Stylix + GNOME** : la cible `gnome` thème GNOME Shell et GDM (overlay qui patche gnome-shell :
  gnome-shell et gdm sont donc **compilés localement**, c'est normal), plus GTK et les programmes HM.
  Sous GNOME, Stylix choisit la plateforme Qt `gnome`, qu'il ne gère pas (warning) : d'où
  `stylix.targets.qt.platform = lib.mkForce "qtct"` dans `configuration.nix`.
  `stylix.targets.gtksourceview` est désactivé : il modifie gtksourceview, ce qui fait
  recompiler localement libspelling, papers... à chaque mise à jour. Pas d'image de fond
  tant que `stylix.image` n'est pas défini.
- **Les cibles Stylix ne s'appliquent qu'aux modules HM `programs.*`.** Un paquet ajouté dans
  `home.packages` n'est pas thémé (c'est pour ça que btop passe par `programs.btop`).
  VSCodium reste volontairement dans `home.packages` : `programs.vscode` + Stylix rendrait
  `settings.json` en lecture seule.
- **dconf.settings** : chaque switch réécrit les clés déclarées (un changement fait dans Paramètres
  sur ces clés est perdu) ; les autres clés restent libres. Trouver une clé : `dconf watch /`.
  Disposition clavier de la session = `org/gnome/desktop/input-sources` (dconf) ;
  `services.xserver.xkb.layout` ne sert qu'à la console et à GDM : garder les deux cohérents.
- **Agent SSH** : GNOME active `gcr-ssh-agent` (et gnome-keyring). Ne pas activer en plus
  `programs.ssh.startAgent` ni `services.ssh-agent` (HM).
- **command-not-found** : désactivé de fait (pas de base de canaux avec les flakes). C'est
  nix-index (HM, `programs.nix-index`) qui fournit la suggestion dans fish. Ne pas activer
  `programs.command-not-found`.
- **Input privé `khronos-go`** : `nix flake lock/update` (et donc `update`) a besoin de la clé SSH
  ayant accès à `proj.mapgears.com` (agent SSH chargé). L'URL est en `git+ssh` direct : la réécriture
  git https -> ssh de `home/laubriet.nix` n'existe qu'après un switch. Si les dépendances Go de
  khronos changent, recalculer `vendorHash` dans `pkgs/khronos.nix`.
- **Ghostty et `tsh ssh`** : `TERM=xterm-ghostty` est inconnu de beaucoup de VM (Backspace écrit
  un espace). Le wrapper fish `tsh` (`home/mapgears.nix`) envoie `xterm-256color` ; `tshssh` passe
  par lui (pas de `command tsh`).
- **Config Ghostty** : validée au build par `ghostty +validate-config` ; une clé invalide fait
  échouer le build HM.
- **Build complet** : lanzaboote est compilé localement (crates Rust, quelques minutes) ; xwayland
  aussi (variante NixOS avec chemin de polices, absente du cache). C'est normal.
- **Secure Boot avec nos clés** : les mises à jour BIOS via fwupd peuvent échouer (désactiver
  Secure Boot le temps de la mise à jour ou flasher via F12). Une mise à jour BIOS/dbx change la
  PCR 7 -> le TPM refuse, la clé de récupération prend le relais, puis réenrôler le TPM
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
- Ne pas mettre de secrets ni l'email dans le repo (dépôt GitHub `laubriet/nix-config`) ; les emails
  git sont dans des fichiers locaux (voir Identité git).
- Ne pas committer ni pousser sans demande explicite. Mettre à jour le README quand une
  commande quotidienne ou une étape d'installation change.
- `system.stateVersion` et `home.stateVersion` = `26.11` : ne jamais les changer.
- Ce qui est propre au travail Mapgears va dans `home/mapgears.nix`.

## TODO / pistes non faites

- Repris de la config d'un collègue, pas encore intégré (attend sops-nix) : jetons `JENKINS_API` et
  `CLICKUP_API_TOKEN`. Input `evbuildnix`
  non repris (URL inconnue).
- Palette Stylix définitive et fond d'écran (`stylix.image`).
- Hibernation automatique (`HandleLidSwitch = "suspend-then-hibernate"`, délai NixOS par défaut 1 h) :
  possible, pas activée.
- Proposés, pas appliqués : sops-nix ou agenix, outils CLI (uv, delta/difftastic, lazygit, atuin, just,
  stern, kubecolor, jujutsu), YubiKey pour sudo (`security.pam.u2f`),
  clés SSH `ed25519-sk`, Yubico Authenticator (`yubioath-flutter`), QGIS.
