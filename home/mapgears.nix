# =============================================================================
# Outils et réglages de travail Mapgears (module home-manager, importé par
# home/laubriet.nix). Teleport, kubectl et jq sont déjà dans home/laubriet.nix.
# =============================================================================
{ pkgs, lib, inputs, ... }:

let
  # Fenêtre native (WebKitGTK) ; ajouter `liteBuild = true;` pour la variante navigateur.
  khronos = pkgs.callPackage ../pkgs/khronos.nix { src = inputs.khronos-go; };

  khronosDesktopItem = pkgs.makeDesktopItem {
    name = "khronos";
    desktopName = "Khronos";
    comment = "Mapgears timesheet tracker";
    icon = "${inputs.khronos-go}/internal/icons/idle.png";
    # --open : un clic dans le menu affiche la fenêtre, que khronos soit à
    # lancer ou déjà présent dans la zone de notification.
    exec = "${khronos}/bin/khronos --open";
    # app_id Wayland / WM_CLASS de la fenêtre : la regroupe sous cette entrée.
    startupWMClass = "khronos-go";
    terminal = false;
    categories = [ "Office" "Utility" ];
  };

  # Lancement à l'ouverture de session : sans --open, khronos démarre dans la
  # zone de notification sans afficher sa fenêtre. Fichier à part (pas dans home.packages).
  khronosAutostart = pkgs.makeDesktopItem {
    name = "khronos-autostart";
    desktopName = "Khronos";
    icon = "${inputs.khronos-go}/internal/icons/idle.png";
    exec = "${khronos}/bin/khronos";
    terminal = false;
  };

  # Claude Code : toute commande tsh (Teleport, accès aux serveurs) demande une
  # confirmation, même en mode auto (une règle « ask » passe avant « allow »).
  claudeAskPatterns = [ "Bash(tsh)" "Bash(tsh *)" ];
  # La règle ne voit que le début de la commande : ce hook attrape tsh partout
  # (bash -c, nix-shell --run, pipes...). Recherche par mot : `echo tsh` demande
  # aussi, ça ne coûte qu'une confirmation de plus.
  claudeAskTshHook = pkgs.writeShellScript "claude-ask-tsh" ''
    if ${pkgs.jq}/bin/jq -r '.tool_input.command // ""' | ${pkgs.gnugrep}/bin/grep -qw tsh; then
      echo '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"commande tsh : toujours demander"}}'
    fi
  '';
in
{
  home.packages = with pkgs; [
    arcanist            # `arc` (Phabricator)
    devenv              # environnements de dev des projets Mapgears
    khronos             # feuilles de temps Mapgears
    khronosDesktopItem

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

  # Applis lancées à l'ouverture de session (voir aussi home/laubriet.nix).
  xdg.autostart = {
    enable = true;
    entries = [
      "${pkgs.slack}/share/applications/slack.desktop"
      "${khronosAutostart}/share/applications/khronos-autostart.desktop"
    ];
  };

  # Ghostty annonce TERM=xterm-ghostty, que beaucoup de VM ne connaissent pas
  # (pas d'entrée terminfo) : Backspace y écrit un espace, l'affichage casse.
  # L'intégration ssh de Ghostty corrige ça pour `ssh`, pas pour `tsh ssh` :
  # on envoie xterm-256color, connu partout.
  programs.fish.functions.tsh = ''
    if test "$TERM" = xterm-ghostty
      TERM=xterm-256color command tsh $argv
    else
      command tsh $argv
    end
  '';

  # `tshssh` : choisir un serveur Teleport avec fzf, puis s'y connecter.
  programs.fish.functions.tshssh = ''
    set -l nodes (command tsh --proxy=tsh1.mapgears.com ls --format=names)
    or return $status

    if test (count $nodes) -gt 0
      set -l host (printf '%s\n' $nodes | ${pkgs.fzf}/bin/fzf)

      if test -n "$host"
        tsh --proxy=tsh1.mapgears.com ssh "$host"   # passe par le wrapper ci-dessus (TERM)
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

  # Fusionne règles et hook dans ~/.claude/settings.json à chaque switch, sans
  # toucher au reste : le fichier reste modifiable par Claude Code (pas de
  # programs.claude-code.settings, voir home/laubriet.nix). L'ancien hook (chemin
  # du store d'une génération précédente) est retiré avant d'ajouter le nouveau.
  home.activation.claudeAskTsh = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="$HOME/.claude/settings.json"
    run mkdir -p "$HOME/.claude"
    [ -f "$settings" ] || run sh -c 'echo "{}" > "$1"' _ "$settings"
    ${pkgs.jq}/bin/jq \
      --argjson ask '${builtins.toJSON claudeAskPatterns}' \
      '.permissions.ask = ((.permissions.ask // []) + $ask | unique)
       | .hooks.PreToolUse = ([(.hooks.PreToolUse // [])[] | select(tostring | test("claude-ask-tsh") | not)]
           + [{matcher: "Bash", hooks: [{type: "command", command: "${claudeAskTshHook}"}]}])' \
      "$settings" > "$settings.tmp"
    if cmp -s "$settings" "$settings.tmp"; then rm "$settings.tmp"; else run mv "$settings.tmp" "$settings"; fi
  '';

  # Pas repris de la config d'origine (à faire avec sops-nix) :
  #  - jetons JENKINS_API et CLICKUP_API_TOKEN (secrets sops) ;
  #  - identité git de travail (includeIf avec l'email Mapgears : pas d'email dans le repo).
}
