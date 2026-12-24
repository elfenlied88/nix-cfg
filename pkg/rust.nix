{
  pkgs,
  lib,
  ...
}:

let
  # rustup hardcodes /nix/store paths (glibc, zlib, its ld wrapper) into the
  # toolchains it downloads to ~/.rustup. Nix can't see those references, so after
  # an upgrade + GC they dangle and cargo dies with "No such file or directory".
  # This points them at the current store paths again.
  rustupRepatch = pkgs.writeShellApplication {
    name = "rustup-repatch";
    runtimeInputs = with pkgs; [
      coreutils
      findutils
      gnused
      patchelf
    ];
    text = ''
      interp="${pkgs.stdenv.cc.bintools.dynamicLinker}"
      store='/nix/store/[a-z0-9]{32}'

      dirs=()
      for d in "''${RUSTUP_HOME:-$HOME/.rustup}/toolchains" "''${CARGO_HOME:-$HOME/.cargo}/bin"; do
        if [ -d "$d" ]; then dirs+=("$d"); fi
      done
      if [ ''${#dirs[@]} -eq 0 ]; then exit 0; fi

      while IFS= read -r -d "" f; do
        magic=$(head -c4 "$f" | od -An -tx1 | tr -d ' ')

        if [ "$magic" = 7f454c46 ]; then
          args=()
          old=$(patchelf --print-interpreter "$f" 2>/dev/null || true)
          if [[ "$old" == /nix/store/*-glibc-*/ld-linux-x86-64.so.2 && "$old" != "$interp" ]]; then
            args+=(--set-interpreter "$interp")
          fi
          old=$(patchelf --print-rpath "$f" 2>/dev/null || true)
          new=$(sed -E \
            -e "s#$store-zlib-[0-9.]+/lib#${lib.getLib pkgs.zlib}/lib#g" \
            -e "s#$store-glibc-[0-9.-]+/lib#${lib.getLib pkgs.glibc}/lib#g" \
            -e "s#$store-gcc-[0-9.]+-lib/lib#${lib.getLib pkgs.stdenv.cc.cc}/lib#g" \
            <<< "$old")
          if [ "$new" != "$old" ]; then args+=(--set-rpath "$new"); fi
          if [ ''${#args[@]} -gt 0 ]; then
            patchelf "''${args[@]}" "$f" || echo "rustup-repatch: could not patch $f" >&2
          fi
        elif [ "''${f##*/}" = ld.lld ]; then
          sed -i -E "s#$store-rustup-[0-9.]+/#${pkgs.rustup}/#g" "$f"
        fi
      done < <(find "''${dirs[@]}" -type f \( -perm -u+x -o -name '*.so*' \) -print0)
    '';
  };
in
{
  home.packages = [
    pkgs.rustup
    rustupRepatch
  ];

  home.sessionPath = [ "$HOME/.cargo/bin" ];

  home.activation.rustupRepatch = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${rustupRepatch}/bin/rustup-repatch || true
  '';
}
