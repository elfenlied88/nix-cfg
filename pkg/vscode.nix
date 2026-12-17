# /etc/nixos/pkg/vscode.nix
# Not in nixpkgs, install once from the Extensions view:
#   STM32:  STMicroelectronics "STM32 VS Code Extension"
#   ESP32:  espressif.esp-idf-extension
{ pkgs, lib, ... }:

let
  useFhs = true;
  ext = pkgs.vscode-extensions;
  # Pick extensions by "publisher.name". Names missing in nixpkgs are skipped.
  pick =
    names:
    lib.concatMap (
      n:
      let
        e = lib.attrByPath (lib.splitString "." n) null ext;
      in
      lib.optional (e != null) e
    ) names;

  extensions = pick [
    # general
    "mkhl.direnv"
    "jnoortheen.nix-ide"
    "eamodio.gitlens"
    "usernamehw.errorlens"
    "ms-vscode.hexeditor"
    "tamasfe.even-better-toml"
    # C / C++ / embedded
    "llvm-vs-code-extensions.vscode-clangd"
    "ms-vscode.cmake-tools"
    "ms-vscode.makefile-tools"
    "vadimcn.vscode-lldb"
    "ms-vscode.vscode-serial-monitor"
    # Python
    "ms-python.python"
    "ms-python.vscode-pylance"
    "ms-python.debugpy"
    "charliermarsh.ruff"
    # Rust
    "rust-lang.rust-analyzer"
    "fill-labs.dependi"
  ];

  settings = {
    "update.mode" = "none";
    "extensions.autoUpdate" = false;
    "extensions.autoCheckUpdates" = false;
    "telemetry.telemetryLevel" = "off";
    "window.restoreWindows" = "none";
    "editor.fontFamily" = "'FiraCode Nerd Font', monospace";
    "editor.fontLigatures" = true;

    # C / C++: tabs (width 4), same as your .clang-format
    "[c]" = {
      "editor.insertSpaces" = false;
      "editor.tabSize" = 4;
      "editor.detectIndentation" = false;
      "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
    };
    "[cpp]" = {
      "editor.insertSpaces" = false;
      "editor.tabSize" = 4;
      "editor.detectIndentation" = false;
      "editor.defaultFormatter" = "llvm-vs-code-extensions.vscode-clangd";
    };
    "clangd.arguments" = [
      "--background-index"
      "--clang-tidy"
      "--query-driver=/nix/store/*/bin/*gcc*,/nix/store/*/bin/*g++*"
    ];
    "C_Cpp.intelliSenseEngine" = "disabled"; # clangd does this job
    "cmake.useCMakePresets" = "auto";
    "cmake.configureOnOpen" = false;

    # Python
    "python.defaultInterpreterPath" = ".venv/bin/python";
    "[python]" = {
      "editor.defaultFormatter" = "charliermarsh.ruff";
      "editor.formatOnSave" = true;
    };

    # Rust
    "rust-analyzer.check.command" = "clippy";
    "[rust]" = {
      "editor.defaultFormatter" = "rust-lang.rust-analyzer";
      "editor.formatOnSave" = true;
    };
  };

  declaredSettings = pkgs.writeText "vscode-settings.json" (builtins.toJSON settings);
in
{
  programs.vscode = {
    enable = true;
    package =
      if useFhs then
        pkgs.vscode.fhsWithPackages (
          ps: with ps; [
            zstd
            brotli
            libusb1
          ]
        )
      else
        pkgs.vscode;
    mutableExtensionsDir = true; # works only while there are no named profiles
    profiles.default.extensions = extensions;
    # no userSettings here: that would be a read-only symlink (EROFS)
  };

  # Writable settings.json. Keys declared above are re-applied on every switch,
  # everything else you change in the VS Code UI is kept.
  home.activation.vscodeMutableSettings =
    lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ]
      ''
        dir="$HOME/.config/Code/User"; f="$dir/settings.json"
        mkdir -p "$dir"
        [ -L "$f" ] && rm -f "$f"
        [ -s "$f" ] || echo '{}' > "$f"
        if ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$f" ${declaredSettings} > "$f.tmp" 2>/dev/null; then
          mv "$f.tmp" "$f"
        else
          # file has comments/trailing commas: back it up and use declared settings
          rm -f "$f.tmp"; cp "$f" "$f.bak"; cp ${declaredSettings} "$f"
        fi
        chmod u+rw "$f"
      '';

  # Open the current folder inside the project's dev shell
  programs.zsh.shellAliases = {
    code-stm = "nix develop -c code ."; # inside a project with its own flake
    code-esp = "nix develop ~/devenvs#esp -c code .";
  };
}
