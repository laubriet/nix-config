# =============================================================================
# Outils et réglages de travail Mapgears (module home-manager, importé par
# home/laubriet.nix). Teleport, kubectl et jq sont déjà dans home/laubriet.nix.
# =============================================================================
{ pkgs, inputs, ... }:

# khronos et arcanist (proj.mapgears.com) DÉSACTIVÉS pour le moment. Pour les
# réactiver : décommenter ce bloc, les paquets plus bas et l'input khronos-go de flake.nix.
# let
#   # Fenêtre native (WebKitGTK) ; ajouter `liteBuild = true;` pour la variante navigateur.
#   khronos = pkgs.callPackage ../pkgs/khronos.nix { src = inputs.khronos-go; };
#
#   khronosDesktopItem = pkgs.makeDesktopItem {
#     name = "khronos";
#     desktopName = "Khronos";
#     comment = "Mapgears timesheet tracker";
#     icon = "${inputs.khronos-go}/internal/icons/idle.png";
#     # --open : un clic dans le menu affiche la fenêtre, que khronos soit à
#     # lancer ou déjà présent dans la zone de notification.
#     exec = "${khronos}/bin/khronos --open";
#     # app_id Wayland / WM_CLASS de la fenêtre : la regroupe sous cette entrée.
#     startupWMClass = "khronos-go";
#     terminal = false;
#     categories = [ "Office" "Utility" ];
#   };
# in
{
  home.packages = with pkgs; [
    # arcanist          # `arc` (Phabricator) — désactivé
    devenv              # environnements de dev des projets Mapgears
    # khronos           # désactivé
    # khronosDesktopItem

    teleport            # tsh + Teleport Connect
    bruno
    bitwarden-desktop
    slack

    # Kubernetes (clusters managés OVH, kubeconfigs dans ~/.kube)
    kubernetes-helm
    kubectx             # fournit aussi kubens
    k9s
    argocd
    kubectl
    opentofu
  ];

  # Valeurs par défaut de tsh et des scripts Jenkins.
  home.sessionVariables = {
    TELEPORT_USER = "laubriet";
    TELEPORT_LOGIN = "laubriet";
    TELEPORT_PROXY = "tsh1.mapgears.com";
    JENKINS_USER = "laubriet";
  };

  xdg.autostart = {
    enable = true;
    entries = [ "${pkgs.slack}/share/applications/slack.desktop" ];
  };
  
  # `tshssh` : choisir un serveur Teleport avec fzf, puis s'y connecter.
  programs.fish.functions.tshssh = ''
    set -l nodes (command tsh --proxy=tsh1.mapgears.com ls --format=names)
    or return $status

    if test (count $nodes) -gt 0
      set -l host (printf '%s\n' $nodes | ${pkgs.fzf}/bin/fzf)

      if test -n "$host"
        command tsh --proxy=tsh1.mapgears.com ssh "$host"
      end
    end
  '';

  # Dans interactiveShellInit (et pas programs.fish.functions) : un gestionnaire
  # d'événement --on-variable doit être défini au démarrage pour être actif.
  programs.fish.interactiveShellInit = ''
    # Charge nix/completions/mx.fish quand l'environnement devenv du projet est actif (direnv).
    function __mx_load --on-variable DEVENV_ROOT
      test -r "$DEVENV_ROOT/nix/completions/mx.fish"; and source $DEVENV_ROOT/nix/completions/mx.fish
    end
    # Déjà défini au démarrage de fish (tmux, devenv shell) : l'événement ne se déclenchera pas.
    set -q DEVENV_ROOT; and __mx_load

    # Kubernetes : fusionne chaque fichier de cluster déposé dans ~/.kube (ex. jura-dev.yaml)
    # avec la config par défaut ; un nouveau cluster = copier son kubeconfig là.
    # (`set` tolère un glob sans correspondance, les autres commandes échoueraient.)
    set -l __kubeconfigs ~/.kube/config ~/.kube/*.yaml ~/.kube/*.yml
    set -gx KUBECONFIG (string join : $__kubeconfigs)
  '';

  # Pas repris de la config d'origine (à faire avec sops-nix) :
  #  - jetons JENKINS_API et CLICKUP_API_TOKEN (secrets sops) ;
  #  - identité git de travail (includeIf avec l'email Mapgears : pas d'email dans le repo).
}
