# shellcheck shell=sh
# Module description, compute and apply rich status line.
# Provides refresh_module_description() for boot-time and on-demand use.

refresh_module_description() {
  ksm_enforce_singleton >/dev/null

  detect_keystore_manager

  # Resolve the module root robustly. cfg.sh calls us with only MODULE_ROOT set,
  # while service.sh/action.sh set MODDIR; using a bare $MODDIR here made a WebUI
  # toggle read keybox_info.json from "/webroot/..." (wrong path) and paint a
  # false "No keybox" on the card. Prefer whichever is set.
  _desc_root="${MODDIR:-${MODULE_ROOT:-/data/adb/modules/krintegrity}}"

  # Keep the card LIVE and honest: regenerate the keybox verdict when it is stale,
  # so the status reflects the real state at boot and after any change — not only
  # after the Action/"Освятить" button (previously the sole refresher of this
  # JSON). --if-needed is a cheap no-op when the installed keybox is already fresh.
  #
  # BUT the interactive WebUI toggle path (cfg.sh) sets DESC_SKIP_KEYBOX_REFRESH=1:
  # a config toggle never changes the installed keybox, and for an unhealthy/AOSP
  # keybox --if-needed falls through to openssl + (possibly) network, which would
  # block the switch. So skip the regeneration there and just repaint from the
  # cached keybox_info.json below. Boot/action/scheduler/inotify do NOT set the
  # flag, so they keep the keybox verdict live.
  if [ "${DESC_SKIP_KEYBOX_REFRESH:-0}" != "1" ] && [ -f "$_desc_root/features/keybox_info.sh" ]; then
    sh "$_desc_root/features/keybox_info.sh" --if-needed >/dev/null 2>&1 || true
  fi

  _problems=""

  # Consecration-gated engine (owner's choice): before the first rite the card
  # invites consecration rather than flagging the engine as broken.
  if [ -n "${SPECTER_DIR:-}" ] && [ ! -f "$SPECTER_DIR/.consecrated" ]; then
    _problems="🔑 KRINTEGRITY · ожидает освящения — нажми «Освятить устройство»"
  elif [ "$KSM" = "none" ]; then
    _problems="🚨 KRINTEGRITY · движок аттестации не активен"
  fi

  _cf=""
  while IFS='|' read -r _id _name _type _features _scripts; do
    case "$_id" in ''|\#*) continue ;; esac
    [ "$_type" = "aggressive" ] || continue
    _conflict_detect "$_id" || continue
    _cf="${_cf}${_cf:+, }$_id"
  done < "$CONFIG_DIR/conflicts.txt"
  [ -n "$_cf" ] && _problems="${_problems}${_problems:+ · }🚨 Конфликт: $_cf"

  if [ -n "$_problems" ]; then
    _new_desc="$_problems"
  else
    _kb_json="$_desc_root/webroot/json/keybox_info.json"
    _kb_info=$(head -c 512 "$_kb_json" 2>/dev/null || echo "")
    _kb_src=$(echo "$_kb_info" | grep -o '"source": *"[^"]*"' | cut -d'"' -f4) || true
    _kb_ver=$(echo "$_kb_info" | grep -o '"text": *"[^"]*"' | cut -d'"' -f4) || true
    _kb_aosp=$(echo "$_kb_info" | grep -o '"aosp": *true') || true
    _kb_rev=$(echo "$_kb_info" | grep -o '"revoked": *true') || true
    _kb_soft=$(echo "$_kb_info" | grep -o '"softbanned": *true') || true
    _kb_exp=$(echo "$_kb_info" | grep -o '"expired": *true') || true
    # strong_ready sits near the end of the JSON (past the 512-byte head), so read
    # it from the whole file: it is the honest "DEVICE/STRONG achievable" verdict.
    _kb_strong=$(grep -o '"strong_ready"[[:space:]]*:[[:space:]]*true' "$_kb_json" 2>/dev/null) || true
    _kb_validity=unknown
    [ -f "$KSM_KEYBOX" ] && _kb_validity=$(keybox_cert_validity "$KSM_KEYBOX")

    [ -z "$_kb_src" ] && _kb_src=$(cfg_get 'keybox_provider' '')
    [ -z "$_kb_src" ] && [ "$(cfg_get 'keybox_private' 'false')" = "true" ] && _kb_src="Private"

    _apps=$(ksm_read_targets 2>/dev/null | sort -u | wc -l)
    _patch=$(ksm_get_security_patch 2>/dev/null) || _patch=""
    if [ "$KSM_FORMAT" = "json" ] && [ "${_apps:-0}" -eq 0 ]; then
      unset _problems _cf _new_desc _escaped _kb_info _kb_json _kb_src _kb_ver _kb_aosp _kb_rev _kb_soft _kb_exp _kb_strong _kb_validity _apps _patch _title _ksud _desc_root
      return 0
    fi
    [ -z "$_patch" ] && _patch="-"

    # Masonic, minimal, honest. The card is KRINTEGRITY's own (the attestation
    # lodge), so it speaks as KRINTEGRITY — a clear verdict on the keystore seal plus
    # the security patch, no engine jargon, no clutter, no second "lodge".
    _lodge="KRINTEGRITY"
    if [ -f "$KSM_KEYBOX" ]; then
      if [ -n "$_kb_rev" ]; then
        _new_desc="🔑 $_lodge · ❌ печать отозвана · 🛡️ $_patch"
      elif [ -n "$_kb_aosp" ]; then
        _new_desc="🔑 $_lodge · ❌ печать AOSP · 🛡️ $_patch"
      elif [ "$_kb_validity" = "not_yet_valid" ]; then
        _new_desc="🔑 $_lodge · ❌ печать ещё не действует · 🛡️ $_patch"
      elif [ -n "$_kb_exp" ] || [ "$_kb_validity" = "expired" ]; then
        _new_desc="🔑 $_lodge · ❌ печать истекла · 🛡️ $_patch"
      elif [ -n "$_kb_soft" ]; then
        _new_desc="🔑 $_lodge · ⚠️ печать под вопросом · 🛡️ $_patch"
      elif [ "$_kb_validity" != "valid" ]; then
        _new_desc="🔑 $_lodge · ⚠️ печать не распознана · 🛡️ $_patch"
      else
        # Honesty: strong_ready means the KEYBOX is STRONG-capable (hardware, valid,
        # not revoked/expired) — NOT that the device currently PASSES STRONG. The real
        # DEVICE/STRONG verdict depends on verified-boot / RootOfTrust and Google's live
        # check (use diagnostics/integrity_tuner.sh for the ground truth). So the card
        # says "STRONG-ready", never a bare "STRONG" that would contradict a BASIC-only
        # verdict in the PI checker.
        _new_desc="🔑 $_lodge · ✅ Печать Великого Архитектора верна${_kb_strong:+ · 🏅 STRONG-ready} · 🛡️ $_patch"
      fi
    else
      _new_desc="🔑 $_lodge · ❌ печать отсутствует — освяти устройство · 🛡️ $_patch"
    fi
    unset _lodge
  fi

  log_d "DESC" "New description: $_new_desc"
  cfg_set "override.description" "$_new_desc"

  _escaped=$(printf '%s\n' "$_new_desc" | sed 's|[#/&\]|\\&|g')
  sed -i "s#^description=.*#description=$_escaped#" "$_desc_root/module.prop" 2>/dev/null

  for _ksud in /data/adb/ksu/bin/ksud /data/adb/ap/bin/ksud; do
    [ -x "$_ksud" ] || continue
    "$_ksud" module config set override.description "$_new_desc" 2>/dev/null || true
  done

  unset _problems _cf _new_desc _escaped _kb_info _kb_json _kb_src _kb_ver _kb_aosp _kb_rev _kb_soft _kb_exp _kb_strong _kb_validity _apps _patch _title _ksud _desc_root
}
