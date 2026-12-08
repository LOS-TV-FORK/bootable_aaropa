# LOS-TV: remove the data.img question from the installer.
#
# The dataimg module (show sequence, after partition) pops a QMessageBox
# "Would you like to create a EXT4 data.img instead?". We never want a
# data.img: gen-img keeps creating the /data directory + misc.img on the
# root filesystem (the behavior of answering the dialog with "No"), but
# without the dialog and the stage. Applied to the exported rootfs in
# 05-export.sh, so it survives every rebuild and re-applies on top of
# whatever the recipe image ships.
# Sourced by aaropa-prebuilt.sh.

aaropa_apply_no_dataimg() {
  local root="$1" settings genimg

  settings="${root}/etc/calamares/settings.conf"
  [[ -f "$settings" ]] || aaropa_die "no /etc/calamares/settings.conf in rootfs"

  # 1) Drop the dataimg step from the sequence (it only appears under show:).
  if grep -qE '^[[:space:]]*-[[:space:]]*dataimg[[:space:]]*$' "$settings"; then
    sed -i -E '/^[[:space:]]*-[[:space:]]*dataimg[[:space:]]*$/d' "$settings"
    aaropa_log "settings.conf: removed dataimg step"
  else
    aaropa_log "settings.conf: dataimg step already absent"
  fi
  grep -qE '^[[:space:]]*-[[:space:]]*dataimg[[:space:]]*$' "$settings" \
    && aaropa_die "dataimg still present in $settings"

  # 2) gen-img and gen-fstab both read globalstorage["dataimg"]; without the
  #    module the key is never set and they would crash on None. Default to
  #    disabled = no data.img (gen-fstab then writes the $FS/data entry).
  local mod
  for mod in gen-img gen-fstab; do
    local f="${root}/usr/lib/x86_64-linux-gnu/calamares/modules/${mod}/main.py"
    [[ -f "$f" ]] || aaropa_die "no ${mod} main.py in rootfs"
    python3 - "$f" <<'PY'
import sys
p = sys.argv[1]
old = 'data_img = libcalamares.globalstorage.value("dataimg")\n'
new = 'data_img = libcalamares.globalstorage.value("dataimg") or {"disabled": True}\n'
s = open(p, encoding="utf-8").read()
if old in s:
    open(p, "w", encoding="utf-8").write(s.replace(old, new))
elif new not in s:
    sys.exit(f"{p}: unexpected content, cannot apply no-dataimg patch")
PY
  done

  # 3) Drop the module leftovers; the page can never be shown anyway.
  rm -f "${root}/etc/calamares/modules/dataimg.conf"
  rm -rf "${root}/usr/lib/x86_64-linux-gnu/calamares/modules/dataimg"

  aaropa_log "dataimg dialog removed (gen-img keeps /data dir + misc.img)"
}