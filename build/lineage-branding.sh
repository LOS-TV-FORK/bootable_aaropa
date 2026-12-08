# LOS-TV: de-Bliss the installer's user-visible strings.
#
# Replaces "BlissOS" with "LineageOS x86" in the desktop shortcut, the JWM menu,
# the live-environment readme, the Calamares branding strings, the EFI
# bootloader id and the grub/rEFInd titles. The EFI id gets "LineageOSx86"
# (no space) because efiBootloaderId doubles as the /boot/efi/EFI/<id> directory
# name. Internal identifiers are deliberately left alone: the branding key and
# directory ("blissos"), componentName, the 10_blissos script path, the window
# class, /etc/bliss paths, hostname, wallpaper, and the ro.bliss.version grep
# (empty on LOS builds). Applied to the exported rootfs in 05-export.sh, so it
# survives every rebuild. Sourced by aaropa-prebuilt.sh.

lineage_branding_replace() {
  local file="$1" old="$2" new="$3"
  [[ -f "$file" ]] || aaropa_die "lineage-branding: missing file: $file"
  if grep -qF -- "$new" "$file"; then
    return 0
  fi
  grep -qF -- "$old" "$file" \
    || aaropa_die "lineage-branding: pattern not found in ${file}: ${old}"
  python3 - "$file" "$old" "$new" <<'PY'
import sys
path, old, new = sys.argv[1], sys.argv[2], sys.argv[3]
with open(path, encoding="utf-8") as fh:
    s = fh.read()
with open(path, "w", encoding="utf-8") as fh:
    fh.write(s.replace(old, new))
PY
  aaropa_log "lineage-branding: patched $(basename "$file")"
}

aaropa_apply_lineage_branding() {
  local root="$1" desc n

  # Desktop shortcut + JWM menu entry (recipe template).
  lineage_branding_replace "${root}/root/Desktop/calamares.desktop" \
    "Name=Install BlissOS" "Name=Install LineageOS x86"
  lineage_branding_replace "${root}/root/Desktop/calamares.desktop" \
    "GenericName=BlissOS Installer" "GenericName=LineageOS x86 Installer"
  lineage_branding_replace "${root}/root/.jwmrc" \
    'label="Install BlissOS"' 'label="Install LineageOS x86"'

  # Live-environment readme (opened from the desktop README icon).
  lineage_branding_replace "${root}/etc/bliss/readme.txt" \
    "Welcome to the new BlissOS installation environment!" \
    "Welcome to the new LineageOS x86 installation environment!"

  # Calamares branding strings (calamares-settings-blissos). Only the five
  # display fields change; componentName and the directory stay "blissos".
  desc="${root}/etc/calamares/branding/blissos/branding.desc"
  [[ -f "$desc" ]] || aaropa_die "lineage-branding: missing $desc"
  n="$(grep -c "BlissOS" "$desc" || true)"
  if [[ "$n" != "0" ]]; then
    [[ "$n" == "5" ]] || aaropa_die "lineage-branding: expected 5 BlissOS strings in branding.desc, found $n"
    sed -i -E 's/^(    (productName|shortProductName|versionedName|shortVersionedName|bootloaderEntryName):[[:space:]]+)BlissOS[[:space:]]*$/\1LineageOS x86/' "$desc"
    aaropa_log "lineage-branding: patched branding.desc (5 strings)"
  fi

  # EFI boot entry id (also the /boot/efi/EFI/<id> directory name: no space).
  lineage_branding_replace "${root}/etc/calamares/modules/bootloader.conf" \
    'efiBootloaderId: "BlissOS"' 'efiBootloaderId: "LineageOSx86"'

  # Installed-system grub menu title + rEFInd config title.
  lineage_branding_replace "${root}/etc/calamares/scripts/10_blissos" \
    'TITLE="BlissOS ' 'TITLE="LineageOS x86 '
  lineage_branding_replace "${root}/etc/calamares/scripts/refind-conf" \
    'TITLE="BlissOS ' 'TITLE="LineageOS x86 '

  # Final check: no user-visible "BlissOS" left in the patched files
  # (internal lowercase "blissos" identifiers do not match).
  local f bad=0
  for f in \
    "${root}/root/Desktop/calamares.desktop" \
    "${root}/root/.jwmrc" \
    "${root}/etc/bliss/readme.txt" \
    "$desc" \
    "${root}/etc/calamares/modules/bootloader.conf" \
    "${root}/etc/calamares/scripts/10_blissos" \
    "${root}/etc/calamares/scripts/refind-conf"
  do
    if grep -q "BlissOS" "$f"; then
      aaropa_log "lineage-branding: WARNING: BlissOS still in $f"
      bad=1
    fi
  done
  [[ "$bad" == "0" ]] || aaropa_die "lineage-branding: leftover BlissOS strings"

  aaropa_log "lineage-branding: LineageOS x86 branding applied"
}