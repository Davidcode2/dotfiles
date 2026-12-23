{ config, lib, pkgs, nixpkgs-unstable, ... }:
let
  browserPkgs = nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system};
  chromium =
    if config.targets.genericLinux.enable then
      config.lib.nixGL.wrap browserPkgs.chromium
    else
      browserPkgs.chromium;

  workBrowser = pkgs.writeShellApplication {
    name = "work-browser";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      url_pattern='^https?://[^/?#[:space:][:cntrl:]]+([/?#][^[:space:][:cntrl:]]*)?$'
      if [[ $# -ne 1 || ! $1 =~ $url_pattern ]]; then
        printf 'Usage: work-browser <http-or-https-url>\n' >&2
        exit 2
      fi

      profile_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/work-browser/chromium"
      umask 077
      mkdir -p -- "$profile_dir"

      exec "${chromium}/bin/chromium" "--user-data-dir=$profile_dir" "--app=$1"
    '';
  };
in
{
  config = lib.mkIf (pkgs.stdenv.hostPlatform.isLinux && config.dotfiles.workstation.enable) {
    home.packages = [ workBrowser ];
  };
}
