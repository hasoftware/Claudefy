# shellcheck shell=bash
# Claudefy status line — rendering. Linux and macOS ship this file verbatim.
#
# statusline-command.sh fills the M_* model variables and sources this file;
# everything here only turns a model into lines:
#   render_classic   the 1.5.x powerline look, byte for byte
#   build_items      one item list shared by every other style; a style only
#                    decides how an item is drawn and which line it sits on
#
# Rules for this file: bash 3.2 (macOS) — no associative arrays, no namerefs,
# no ${var,,}; and no external commands or $(...) in the modern renderers,
# since every fork would be paid on every render. Functions hand results back
# in REPLY / W instead of printing them.

shopt -s extglob

CLAUDEFY_STYLES="classic quiet gauges editor capsules"

# --- glyphs the modern styles add -------------------------------------------
NF_CHECK=$'\xef\x80\x8c'    # U+F00C
NF_SPIN=$'\xef\x84\x90'     # U+F110
NF_CROSS=$'\xef\x80\x8d'    # U+F00D
NF_WARN=$'\xef\x81\xb1'     # U+F071
NF_DB=$'\xef\x87\x80'       # U+F1C0
NF_FIRE=$'\xef\x81\xad'     # U+F06D
NF_SNOW=$'\xef\x8b\x9c'     # U+F2DC
NF_TREE=$'\xef\x86\xbb'     # U+F1BB
NF_UPDATE=$'\xef\x81\xa2'   # U+F062
NF_SWAP=$'\xef\x83\xac'     # U+F0EC
NF_MONEY=$'\xef\x83\x96'    # U+F0D6
NF_ARROWL=$'\xee\x82\xb2'   # U+E0B2
NF_CAPL=$'\xee\x82\xb6'     # U+E0B6
NF_CAPR=$'\xee\x82\xb4'     # U+E0B4
G_BAR=$'\xe2\x94\x81'       # U+2501 ━
G_TICK=$'\xe2\x94\x83'      # U+2503 ┃
G_HALF=$'\xe2\x95\xb8'      # U+2578 ╸
G_ELL=$'\xe2\x80\xa6'       # U+2026 …
G_DOT=$'\xe2\x80\xa2'       # U+2022 •

# Item text carries inline marks so each style can colour it its own way:
#   \001 dim    \002 back to the value colour    \003 good (green)
MK_D=$'\001'; MK_V=$'\002'; MK_G=$'\003'

RST="${ESC}[0m"
# One Half Dark, precomputed — the truecolor styles are tuned to the default theme.
F_TEXT="${ESC}[38;2;220;223;228m";  F_DIM="${ESC}[38;2;127;132;142m"
F_FAINT="${ESC}[38;2;62;68;81m";    F_BG="${ESC}[38;2;40;44;52m"
F_GREEN="${ESC}[38;2;152;195;121m"; F_YELLOW="${ESC}[38;2;229;192;123m"
F_RED="${ESC}[38;2;224;108;117m";   F_BLUE="${ESC}[38;2;97;175;239m"
F_CYAN="${ESC}[38;2;86;182;194m";   F_PURPLE="${ESC}[38;2;198;120;221m"
F_GREY="${ESC}[38;2;92;99;112m";    F_BANDDIM="${ESC}[38;2;139;146;158m"
F_CAPSDIM="${ESC}[38;2;154;161;173m"
B_BAND="${ESC}[48;2;53;59;69m";     B_GREY="${ESC}[48;2;92;99;112m"
B_BLUE="${ESC}[48;2;97;175;239m";   B_YELLOW="${ESC}[48;2;229;192;123m"
B_RED="${ESC}[48;2;224;108;117m"

# ===========================================================================
# Classic
# ===========================================================================
add_l1() { L1_BG+=("$1"); L1_FG+=("$2"); L1_TEXT+=("$3"); }
add_l2() { L2_BG+=("$1"); L2_FG+=("$2"); L2_TEXT+=("$3"); }
add_l3() { L3_BG+=("$1"); L3_FG+=("$2"); L3_TEXT+=("$3"); }
add_l4() { L4_BG+=("$1"); L4_FG+=("$2"); L4_TEXT+=("$3"); }
add_sy() { SY_BG+=("$1"); SY_FG+=("$2"); SY_TEXT+=("$3"); }

render_line() {
  # $1/$2/$3 = NAMES of bg/fg/text arrays. No namerefs (local -n needs
  # bash 4.3+; macOS ships bash 3.2) — indirect access via eval instead.
  local n i bg fg text out="" prev=""
  eval "n=\${#${1}[@]}"
  [ "$n" -eq 0 ] && { echo ""; return; }
  for ((i=0; i<n; i++)); do
    eval "bg=\${${1}[i]}; fg=\${${2}[i]}; text=\${${3}[i]}"
    if [ -n "$prev" ]; then
      out+="${ESC}[38;5;${prev};48;5;${bg}m${NF_ARROW}"
    fi
    out+="${ESC}[48;5;${bg};38;5;${fg}m${text}"
    prev=$bg
  done
  out+="${ESC}[0m${ESC}[38;5;${prev}m${NF_ARROW}${ESC}[0m"
  printf '%s' "$out"
}

# -> OUT
render_classic() {
  L1_BG=(); L1_FG=(); L1_TEXT=(); L2_BG=(); L2_FG=(); L2_TEXT=()
  L3_BG=(); L3_FG=(); L3_TEXT=(); L4_BG=(); L4_FG=(); L4_TEXT=()
  SY_BG=(); SY_FG=(); SY_TEXT=()
  local gtxt gbg pi pb bb bg txt fh_int ep ct tt fb ub line1 line2 line3 line4

  add_l1 24 15 " $NF_FOLDER $M_dir "
  if [ -n "$M_branch" ]; then
    gtxt="$NF_GIT $M_branch"
    if [ "$M_dirty" -gt 0 ] 2>/dev/null; then gtxt+=" $DOT_FULL$M_dirty"; else gtxt+=" $DOT_OPEN"; fi
    [ "$M_ahead"  -gt 0 ] 2>/dev/null && gtxt+=" $ARROW_UP$M_ahead"
    [ "$M_behind" -gt 0 ] 2>/dev/null && gtxt+=" $ARROW_DN$M_behind"
    gbg=28
    [ "$M_dirty"  -gt 0 ] 2>/dev/null && gbg=130
    [ "$M_behind" -gt 0 ] 2>/dev/null && gbg=88
    # editing directly on main/master -> red alert
    case "$M_branch" in
      main|master) [ "$M_dirty" -gt 0 ] 2>/dev/null && gbg=88 ;;
    esac
    add_l1 "$gbg" 15 " $gtxt "
    [ "$M_stash" -gt 0 ] 2>/dev/null && add_l1 53 15 " $NF_STASH $M_stash "
    [ -n "$M_age" ] && add_l1 240 15 " $NF_HISTORY $M_age "
  fi
  [ -n "$M_rt_txt" ] && add_l1 24 15 "$M_rt_txt"
  if [ -n "$M_pr_num" ]; then
    pi=$'\xe2\x97\x8b'; pb=240                                  # ○
    case "$M_pr_status" in
      fail)    pi=$'\xe2\x9c\x97'; pb=88  ;;                    # ✗
      pending) pi=$'\xe2\x8c\x9b'; pb=130 ;;                    # ⌛
      pass)    pi=$'\xe2\x9c\x93'; pb=22  ;;                    # ✓
    esac
    add_l1 "$pb" 15 " $NF_PR #$M_pr_num $pi "
  fi
  if [ -n "$M_batt" ]; then
    bb=240
    [ "$M_batt" -le 50 ] 2>/dev/null && bb=130
    [ "$M_batt" -le 20 ] 2>/dev/null && bb=88
    add_l1 "$bb" 15 " $NF_BATT $M_batt% "
  fi
  [ "$M_docker" -gt 0 ] 2>/dev/null && add_l1 25 15 " $NF_DOCKER $M_docker "
  [ -n "$M_server" ] && add_l1 29 15 " $NF_GLOBE :$M_server "
  case "$M_perm" in
    bypassPermissions) add_l1 88 15 " $ICON_WARN YOLO " ;;
    plan)              add_l1 61 15 " $NF_PEN Plan " ;;
    acceptEdits)       add_l1 130 0  " $NF_PEN AutoEdit " ;;
  esac
  add_l1 208 0 " $NF_CHIP $M_model "
  ct="$M_clock ICT"
  [ -n "$M_dur" ] && ct="$ct ($M_dur)"
  add_l1 236 15 " $NF_CLOCK $ct "
  [ -n "$M_update" ] && add_l1 166 15 " $ICON_UP v$M_update "
  [ "$M_env" = 1 ] && add_l1 88 15 " $ICON_WARN .env "

  if [ -n "$M_ctx_left" ]; then
    add_l2 "$(bg_remain "$M_ctx_left" 29)" 15 " $NF_BRAIN Context: $(pct_fmt "$M_ctx_left")% "
  fi
  if [ -n "$M_fh" ]; then
    bg=$(bg_used "$M_fh" 22)
    fh_int=${M_fh%.*}
    txt=" $NF_TIMER 5h: $(pct_fmt "$M_fh")%"
    if [ -n "$M_fh_rem" ] && [ "$M_fh_rem" -gt 0 ] 2>/dev/null && [ "$M_fh_rem" -le 18000 ] 2>/dev/null; then
      # quota pace: burning faster than the 5h window elapses
      ep=$(( (18000 - M_fh_rem) * 100 / 18000 ))
      if [ "$fh_int" -gt $((ep + 15)) ] 2>/dev/null; then
        [ "$bg" = "22" ] && bg=130
        txt+="$ARROW_UP"
      fi
      # countdown to reset once quota is high
      [ "$fh_int" -ge 70 ] 2>/dev/null && txt+=" (-$((M_fh_rem / 60))m)"
    fi
    [ -n "$M_fh_reset" ] && txt+=" $ARROW_RT$M_fh_reset"
    txt+=" "
    add_l2 "$bg" 15 "$txt"
  fi
  [ -n "$M_sd" ] && add_l2 "$(bg_used "$M_sd" 28)" 15 " $NF_CAL $M_sd_label: $(pct_fmt "$M_sd")% "
  case "$M_sonnet" in
    2) add_l2 88 15 " ${ARROW_RT}Sonnet! " ;;
    1) add_l2 58 15 " ${ARROW_RT}Sonnet? " ;;
  esac
  if [ -n "$M_cost" ]; then
    ct=" $NF_USD \$$(printf '%.2f' "$M_cost")"
    [ -n "$M_rate1" ] && ct+=" (\$$M_rate1/h)"
    add_l2 94 15 "$ct "
  fi
  [ "$M_lines" = 1 ] && add_l2 22 15 " $NF_PEN +$M_add -$M_rem "
  [ "$M_tok" -gt 0 ] 2>/dev/null && add_l2 24 15 " $NF_HASH $(human_tokens "$M_tok") "
  if [ "$M_turns" -gt 0 ] 2>/dev/null; then
    tt=" $ICON_TURNS $M_turns turns"
    [ -n "$M_turns_h" ] && tt+=" ($M_turns_h/h)"
    add_l2 24 15 "$tt "
    if [ -n "$M_compact_in" ]; then
      fb=130; [ "$M_compact_in" -le 5 ] && fb=88
      add_l2 "$fb" 15 " $ICON_HOURGLASS ~${M_compact_in} turns${ARROW_RT}compact "
    fi
  fi
  case "$M_phase" in
    build)   add_l2 22 15 " $NF_PEN build " ;;
    explore) add_l2 24 15 " $NF_SEARCH explore " ;;
  esac
  [ "$M_compacts" -gt 0 ] 2>/dev/null && add_l2 58 15 " $ICON_RECYCLE ${M_compacts}x "
  [ -n "$M_idle" ] && add_l2 240 15 " $NF_MOON idle ${M_idle}m "

  if [ -n "$M_pile" ]; then
    ub=130; [ "$M_pile" -ge 800 ] 2>/dev/null && ub=88
    add_l3 "$ub" 15 " $ICON_WARN $M_pile uncommitted "
  fi
  [ -n "$M_bage_days" ] && add_l3 64 15 " $NF_GIT ${M_bage_days}d $ARROW_DN$M_bage_behind "
  [ "$M_conflict" = 1 ] && add_l3 88 15 " $NF_BOMB merge conflicts "
  [ -n "$M_fw" ] && add_l3 60 15 " $NF_CUBE $M_fw "
  [ -n "$M_loc" ] && add_l3 23 15 " $NF_CODE $(human_tokens "$M_loc") Lines "
  [ -n "$M_code_pct" ] && add_l3 25 15 " $NF_PIE $M_code_pct% code "

  [ "$M_today" -gt 0 ] 2>/dev/null && add_l4 94 15 " $ICON_SIGMA $(human_tokens "$M_today") out today "
  [ "$M_streak" -ge 2 ] 2>/dev/null && add_l4 58 15 " $NF_TROPHY ${M_streak}d streak "
  if [ -n "$M_cpu" ]; then
    add_sy "$(bg_used "$M_cpu" 22)" 15 " $NF_CPU CPU:${M_cpu}% "
    add_l4 "$(bg_used "$M_cpu" 22)" 15 " $NF_CPU CPU:${M_cpu}% "
  fi
  if [ -n "$M_ram" ]; then
    add_sy "$(bg_used "$M_ram" 24)" 15 " $NF_RAM RAM:${M_ram}% "
    add_l4 "$(bg_used "$M_ram" 24)" 15 " $NF_RAM RAM:${M_ram}% "
  fi
  add_l4 237 75 " Claudefy v$M_ver "
  add_l4 237 208 " Author: HoangAnhDev "

  line1=$(render_line L1_BG L1_FG L1_TEXT)
  line2=$(render_line L2_BG L2_FG L2_TEXT)
  line4=$(render_line L4_BG L4_FG L4_TEXT)
  if [ "$M_compact" = "1" ]; then
    if [ "${#SY_BG[@]}" -gt 0 ]; then
      OUT=$(printf '%s\n%s\n%s' "$line1" "$line2" "$(render_line SY_BG SY_FG SY_TEXT)")
    else
      OUT=$(printf '%s\n%s' "$line1" "$line2")
    fi
  elif [ "${#L3_BG[@]}" -gt 0 ]; then
    line3=$(render_line L3_BG L3_FG L3_TEXT)
    OUT=$(printf '%s\n%s\n%s\n%s' "$line1" "$line2" "$line3" "$line4")
  else
    OUT=$(printf '%s\n%s\n%s' "$line1" "$line2" "$line4")
  fi
}

# ===========================================================================
# Shared by the modern styles
# ===========================================================================
# Visible width: drop SGR escapes and marks, then count characters as the
# bytes that don't continue a UTF-8 sequence — correct whatever the locale.
vis_w() {
  local s=$1 LC_ALL=C lo=$'\x80' hi=$'\xbf'
  s=${s//${ESC}\[*([0-9;])m/}
  s=${s//[$MK_D$MK_V$MK_G]/}
  s=${s//[$lo-$hi]/}
  W=${#s}
}
lv_used() {
  local p=${1%.*}
  LV=0
  [ -z "$p" ] && return
  if [ "$p" -ge 80 ] 2>/dev/null; then LV=2; elif [ "$p" -ge 50 ] 2>/dev/null; then LV=1; fi
}
short_name() { # string max -> REPLY
  if [ "${#1}" -le "$2" ]; then REPLY=$1; else REPLY="${1:0:$(( $2 - 1 ))}$G_ELL"; fi
}
human() { # 52400 -> 52.4k, 880000 -> 880k
  local n=${1%.*} t
  [ -z "$n" ] && n=0
  if [ "$n" -ge 1000000 ] 2>/dev/null; then t=$(( (n + 50000) / 100000 )); REPLY="$((t / 10)).$((t % 10))M"
  elif [ "$n" -ge 1000 ] 2>/dev/null; then t=$(( (n + 50) / 100 )); REPLY="$((t / 10)).$((t % 10))k"
  else REPLY=$n; fi
  REPLY=${REPLY/.0k/k}; REPLY=${REPLY/.0M/M}
}
money() { printf -v REPLY '$%.2f' "$1"; }
round() { printf -v REPLY '%.0f' "$1"; }

items_reset() {
  IT_K=(); IT_G=(); IT_P=(); IT_L=(); IT_I=(); IT_LAB=(); IT_T=(); IT_S=()
  IT_MP=(); IT_MT=(); IT_MK=(); IT_F=(); IT_FS=(); IT_W=(); IT_WS=(); IT_CF=(); IT_CW=()
  B_L1=""; B_R1=""; B_L2=""; B_R2=""; B_L3=""; B_R3=""
}
# item SIDE KEY GROUP PRIO LEVEL ICON LABEL TEXT [SHORT] [METER% METER_TICK METER_KIND]
# l = 0 fine / 1 look at it / 2 act now. Anything in a warning state is promoted
# so it is the last thing dropped when the line runs out of room. Item ids run
# in display order, which is what dropped items are put back in.
item() {
  local id=${#IT_K[@]} lv=${5:-0}
  IT_K[id]=$2; IT_G[id]=$3; IT_P[id]=$(( $4 + 40 * lv )); IT_L[id]=$lv
  IT_I[id]=$6; IT_LAB[id]=$7; IT_T[id]=$8; IT_S[id]=${9:-$8}
  IT_MP[id]=${10}; IT_MT[id]=${11}; IT_MK[id]=${12}
  eval "B_$1=\"\${B_$1} $id\""
}

# Every widget, as one list: 1 where you are, 2 runway left, 3 everything else.
build_items() {
  items_reset
  local D=$MK_D V=$MK_V G=$MK_G t s full lv when tick pct

  short_name "$M_dir" 16
  item L1 dir where 100 0 "$NF_FOLDER" "" "$M_dir" "$REPLY"
  if [ -n "$M_worktree" ]; then short_name "$M_worktree" 10; item L1 worktree git 45 0 "$NF_TREE" "" "$M_worktree" "$REPLY"; fi
  if [ -n "$M_branch" ]; then
    lv=0
    if [ "$M_dirty" -gt 0 ] 2>/dev/null; then
      case "$M_branch" in main|master) lv=2 ;; *) lv=1 ;; esac
      s=" ~$M_dirty"
    else
      s=" $G$NF_CHECK$V"
    fi
    [ "$M_behind" -gt 0 ] 2>/dev/null && [ "$lv" -lt 1 ] && lv=1
    t="$M_branch$s"
    [ "$M_ahead"  -gt 0 ] 2>/dev/null && t+=" $D$ARROW_UP$M_ahead$V"
    [ "$M_behind" -gt 0 ] 2>/dev/null && t+=" $ARROW_DN$M_behind"
    short_name "$M_branch" 12
    item L1 git git 99 "$lv" "$NF_GIT" "" "$t" "$REPLY$s"
    [ "$M_stash" -gt 0 ] 2>/dev/null && item L1 stash git 22 0 "$NF_STASH" "" "$M_stash"
    [ -n "$M_age" ] && item L1 age git 15 0 "$NF_HISTORY" "" "$M_age"
  fi
  if [ -n "$M_pr_num" ]; then
    case "$M_pr_status" in
      fail)    item L1 pr git 60 2 "$NF_PR" "" "#$M_pr_num $NF_CROSS" ;;
      pending) item L1 pr git 60 1 "$NF_PR" "" "#$M_pr_num $NF_SPIN" ;;
      pass)    item L1 pr git 60 0 "$NF_PR" "" "#$M_pr_num $G$NF_CHECK" ;;
      *)       item L1 pr git 60 0 "$NF_PR" "" "#$M_pr_num" ;;
    esac
  fi
  [ -n "$M_rt_name" ] && item L1 runtime where 30 0 "$M_rt_icon" "" "$M_rt_name"
  [ -n "$M_server" ] && item L1 server where 35 0 "$NF_GLOBE" "" ":$M_server"
  [ "$M_docker" -gt 0 ] 2>/dev/null && item L1 docker where 25 0 "$NF_DOCKER" "" "$M_docker"
  if [ -n "$M_batt" ]; then
    lv=0; [ "$M_batt" -le 50 ] 2>/dev/null && lv=1; [ "$M_batt" -le 20 ] 2>/dev/null && lv=2
    item L1 battery where 20 "$lv" "$NF_BATT" "" "$M_batt%"
  fi
  # Claude Code's own footer already shows the permission mode, so this stays
  # quiet: bypass is yellow rather than a permanent red that trains you to
  # ignore red.
  case "$M_perm" in
    bypassPermissions) item L1 perm alert 40 1 "$NF_WARN" "" "yolo" ;;
    acceptEdits)       item L1 perm session 40 0 "$NF_PEN" "" "auto-edit" ;;
    plan)              item L1 perm session 40 0 "$NF_PEN" "" "plan" ;;
  esac
  [ "$M_env" = 1 ] && item L1 env alert 70 2 "$NF_WARN" "" ".env"
  [ -n "$M_update" ] && item L1 update alert 45 1 "$NF_UPDATE" "" "v$M_update"
  t=$M_model; [ -n "$M_effort" ] && t+=" $D$M_effort"
  item R1 model session 90 0 "$NF_CHIP" "" "$t" "$M_model"
  t=$M_clock; [ -n "$M_dur" ] && t+=" $D$M_dur"
  item R1 clock session 40 0 "$NF_CLOCK" "" "$t" "$M_clock"

  if [ -n "$M_ctx" ]; then
    lv_used "$M_ctx"; round "$M_ctx"; t="$REPLY%"; full=$t
    [ "$LV" -ge 1 ] && [ -n "$M_compact_in" ] && full+=" ~$M_compact_in turns"
    item L2 ctx runway 100 "$LV" "$NF_DB" ctx "$full" "$t" "$M_ctx" "" used
  fi
  if [ -n "$M_fh" ]; then
    tick=""; lv_used "$M_fh"; lv=$LV
    round "$M_fh"; t="$REPLY%"
    if [ -n "$M_fh_rem" ] && [ "$M_fh_rem" -gt 0 ] 2>/dev/null && [ "$M_fh_rem" -le 18000 ] 2>/dev/null; then
      tick=$(( (18000 - M_fh_rem) * 100 / 18000 ))
      if [ "${M_fh%.*}" -gt $((tick + 15)) ] 2>/dev/null; then t+="$ARROW_UP"; [ "$lv" -lt 1 ] && lv=1; fi
    fi
    when=$M_fh_reset
    [ "${M_fh%.*}" -ge 70 ] 2>/dev/null && [ -n "$tick" ] && when="$((M_fh_rem / 60))m"
    full=$t; [ -n "$when" ] && full+=" $D$when"
    item L2 5h runway 85 "$lv" "$NF_TIMER" 5h "$full" "$t" "$M_fh" "$tick" used
  fi
  if [ -n "$M_sd" ]; then
    lv_used "$M_sd"; round "$M_sd"
    item L2 7d runway 50 "$LV" "$NF_CAL" "$M_sd_label" "$REPLY%" "" "$M_sd" "" used
  fi
  case "$M_sonnet" in
    2) item L2 sonnet runway 45 2 "$NF_SWAP" "" "sonnet!" ;;
    1) item L2 sonnet runway 45 1 "$NF_SWAP" "" "sonnet?" ;;
  esac
  if [ -n "$M_spend_pct" ]; then
    lv_used "$M_spend_pct"; round "$M_spend_pct"; t="$REPLY%"; full=$t
    if [ -n "$M_spend_usd" ] && [ -n "$M_spend_limit" ]; then
      money "$M_spend_usd"; s=$REPLY; money "$M_spend_limit"; full+=" $D$s/$REPLY"
    fi
    item L2 spend runway 80 "$LV" "$NF_MONEY" spend "$full" "$t" "$M_spend_pct" "" used
  fi
  if [ -n "$M_cache_ttl" ]; then
    lv=0; pct=0
    if [ "$M_cache_warm" != 1 ]; then
      lv=1; t="cold"; full=$t
      if [ -n "$M_cache_recache" ]; then human "$M_cache_recache"; full+=" $D$REPLY"; fi
      item L2 cache runway 80 "$lv" "$NF_SNOW" cache "$full" "$t" 0 "" remain
    else
      if [ "$M_cache_left" -lt 60 ] 2>/dev/null; then lv=1; t="${M_cache_left}s"; else t="$((M_cache_left / 60))m"; fi
      [ "$M_cache_ttl" -gt 0 ] 2>/dev/null && pct=$(( M_cache_left * 1000 / M_cache_ttl ))
      item L2 cache runway 80 "$lv" "$NF_FIRE" cache "$t" "$t" "$((pct / 10)).$((pct % 10))" "" remain
    fi
  fi
  if [ -n "$M_cost" ]; then
    money "$M_cost"; t=$REPLY; full=$t
    if [ -n "$M_rate2" ]; then money "$M_rate2"; full+=" $D$REPLY/h"; fi
    item R2 cost cost 70 0 "$NF_MONEY" "" "$full" "$t"
  fi
  [ "$M_lines" = 1 ] && item R2 lines cost 30 0 "$NF_PEN" "" "+$M_add -$M_rem"
  if [ "$M_tok" -gt 0 ] 2>/dev/null; then human "$M_tok"; item R2 tok cost 28 0 "$NF_HASH" "" "$REPLY"; fi

  if [ "$M_turns" -gt 0 ] 2>/dev/null; then
    t="$M_turns turns"; full=$t; [ -n "$M_turns_h" ] && full+=" $D$M_turns_h/h"
    item L3 turns session 40 0 "$ICON_TURNS" "" "$full" "$t"
  fi
  case "$M_phase" in
    build)   item L3 phase session 25 0 "$NF_PEN" "" build ;;
    explore) item L3 phase session 25 0 "$NF_SEARCH" "" explore ;;
  esac
  [ "$M_compacts" -gt 0 ] 2>/dev/null && item L3 compacts session 30 0 "$ICON_RECYCLE" "" "${M_compacts}x compacted" "${M_compacts}x"
  [ -n "$M_idle" ] && item L3 idle session 35 0 "$NF_MOON" "" "idle ${M_idle}m"
  if [ -n "$M_pile" ]; then
    lv=1; [ "$M_pile" -ge 800 ] 2>/dev/null && lv=2
    item L3 pile git 50 "$lv" "$NF_WARN" "" "$M_pile uncommitted" "$M_pile"
  fi
  [ -n "$M_bage_days" ] && item L3 branchAge git 30 0 "$NF_GIT" "" "${M_bage_days}d old $D$ARROW_DN$M_bage_behind" "${M_bage_days}d"
  [ "$M_conflict" = 1 ] && item L3 conflict git 60 2 "$NF_BOMB" "" "merge conflicts" "conflicts"
  if [ -n "$M_fw" ]; then short_name "$M_fw" 12; item L3 fw project 35 0 "$NF_CUBE" "" "$M_fw" "$REPLY"; fi
  if [ -n "$M_loc" ]; then human "$M_loc"; item L3 loc project 30 0 "$NF_CODE" "" "$REPLY lines"; fi
  [ -n "$M_code_pct" ] && item L3 codePct project 15 0 "$NF_PIE" "" "$M_code_pct% code"
  if [ "$M_today" -gt 0 ] 2>/dev/null; then human "$M_today"; item R3 today daily 25 0 "$ICON_SIGMA" "" "$REPLY today"; fi
  [ "$M_streak" -ge 2 ] 2>/dev/null && item R3 streak daily 20 0 "$NF_TROPHY" "" "${M_streak}d streak" "${M_streak}d"
  if [ -n "$M_cpu" ]; then lv_used "$M_cpu"; item R3 cpu system 30 "$LV" "$NF_CPU" cpu "$M_cpu%" "" "$M_cpu" "" used; fi
  if [ -n "$M_ram" ]; then lv_used "$M_ram"; item R3 ram system 30 "$LV" "$NF_RAM" ram "$M_ram%" "" "$M_ram" "" used; fi
  item R3 brand brand 5 0 "" "" "Claudefy v$M_ver ${D}by HoangAnhDev" "v$M_ver"
}

# --- fitting -----------------------------------------------------------------
# Claude Code cuts a line off with "…" past COLUMNS - 4, so every line is
# fitted to that: drop the least important items first (p >= floor never goes),
# then switch what is left to short forms. Lists are strings of item ids.
set_fmt() { # id formatter [option]
  local id=$1
  "$2" "$id" "${IT_T[id]}" "$3"; IT_F[id]=$REPLY; vis_w "$REPLY"; IT_W[id]=$W
  if [ "${IT_S[id]}" = "${IT_T[id]}" ]; then
    IT_FS[id]=${IT_F[id]}; IT_WS[id]=${IT_W[id]}
  else
    "$2" "$id" "${IT_S[id]}" "$3"; IT_FS[id]=$REPLY; vis_w "$REPLY"; IT_WS[id]=$W
  fi
  IT_CF[id]=${IT_F[id]}; IT_CW[id]=${IT_W[id]}
}
fits() { # L R avail seplen fixed
  local id sum=0 nl=0 nr=0
  for id in $1; do sum=$((sum + IT_CW[id])); nl=$((nl + 1)); done
  for id in $2; do sum=$((sum + IT_CW[id])); nr=$((nr + 1)); done
  [ "$nl" -gt 1 ] && sum=$((sum + $4 * (nl - 1)))
  [ "$nr" -gt 1 ] && sum=$((sum + $4 * (nr - 1)))
  [ "$nl" -gt 0 ] && [ "$nr" -gt 0 ] && sum=$((sum + 2))
  [ $((sum + $5)) -le "$3" ]
}
list_without() { # list id -> REPLY
  local x out=""
  for x in $1; do [ "$x" = "$2" ] || out+=" $x"; done
  REPLY=$out
}
# fit_items LVAR RVAR avail seplen fixed floor -> rewrites both lists, DROPPED
fit_items() {
  local avail=$3 sl=$4 fx=$5 floor=$6 L R id min
  eval "L=\$$1; R=\$$2"
  DROPPED=""
  while ! fits "$L" "$R" "$avail" "$sl" "$fx"; do
    # least important first; on a tie, the one further along the line
    min=""
    for id in $L $R; do
      [ "${IT_P[id]}" -ge "$floor" ] && continue
      [ "${IT_K[id]}" = dir ] && continue
      if [ -z "$min" ] || [ "${IT_P[id]}" -lt "${IT_P[min]}" ] || { [ "${IT_P[id]}" -eq "${IT_P[min]}" ] && [ "$id" -gt "$min" ]; }; then min=$id; fi
    done
    [ -z "$min" ] && break
    list_without "$L" "$min"; L=$REPLY
    list_without "$R" "$min"; R=$REPLY
    DROPPED+=" $min"
  done
  while ! fits "$L" "$R" "$avail" "$sl" "$fx"; do
    min=""
    for id in $L $R; do
      [ "${IT_CF[id]}" = "${IT_FS[id]}" ] && continue
      if [ -z "$min" ] || [ "${IT_P[id]}" -lt "${IT_P[min]}" ]; then min=$id; fi
    done
    [ -z "$min" ] && break
    IT_CF[min]=${IT_FS[min]}; IT_CW[min]=${IT_WS[min]}
  done
  eval "$1=\$L; $2=\$R"
}
join_list() { # list sep -> REPLY (and W = its width)
  local id out="" first=1 w=0 n=0
  for id in $1; do
    if [ $first = 1 ]; then out=${IT_CF[id]}; first=0; else out+="$2${IT_CF[id]}"; fi
    w=$((w + IT_CW[id])); n=$((n + 1))
  done
  [ "$n" -gt 1 ] && w=$((w + ${#2} * (n - 1)))
  REPLY=$out; W=$w
}
# compose_lr LVAR RVAR avail sep -> REPLY: left items, padding, right items
compose_lr() {
  local avail=$3 sep=$4 lt lw rt rw pad
  fit_items "$1" "$2" "$avail" "${#sep}" 0 100
  eval "join_list \"\$$1\" \"\$sep\""; lt=$REPLY; lw=$W
  eval "join_list \"\$$2\" \"\$sep\""; rt=$REPLY; rw=$W
  if [ -z "$rt" ]; then REPLY=$lt; return; fi
  pad=$(( avail - lw - rw )); [ "$pad" -lt 2 ] && pad=2
  printf -v pad '%*s' "$pad" ''
  REPLY="$lt$pad$rt"
}
has_extras() { local id; for id in $B_L3 $B_R3; do [ "${IT_G[id]}" != brand ] && return 0; done; return 1; }
pick_id() { local id; REPLY=""; for id in $1; do [ "${IT_K[id]}" = "$2" ] && { REPLY=$id; return 0; }; done; return 1; }
without_keys() { # list key... -> REPLY
  local list=$1 id k out="" skip; shift
  for id in $list; do
    skip=0; for k in "$@"; do [ "${IT_K[id]}" = "$k" ] && skip=1; done
    [ $skip = 0 ] && out+=" $id"
  done
  REPLY=$out
}
marks() { # text dim value good -> REPLY
  local t=$1
  t=${t//$MK_D/$2}; t=${t//$MK_V/$3}; t=${t//$MK_G/$4}
  REPLY=$t
}

# --- A. Quiet: no backgrounds, colour only when something is off -------------
# Uses the 16 ANSI theme colours, so it follows whichever terminal theme is on.
Q_DIM="${ESC}[90m"
fmt_quiet() {
  local id=$1 lc head=""
  case "${IT_L[id]}" in 1) lc="${ESC}[33m" ;; 2) lc="${ESC}[31m" ;; *) lc="${ESC}[39m" ;; esac
  [ "${IT_G[id]}" = brand ] && lc=$Q_DIM
  if [ -n "${IT_LAB[id]}" ]; then head="$Q_DIM${IT_LAB[id]}$RST "
  elif [ -n "${IT_I[id]}" ]; then head="$Q_DIM${IT_I[id]}$RST "; fi
  marks "$2" "$Q_DIM" "$lc" "${ESC}[32m"
  REPLY="$head$lc$REPLY$RST"
}
render_quiet() {
  local avail=$((COLS - 4)) id l1="" l2="" real=0 sorted x placed
  # Line 1 is everything you check at a glance; whatever doesn't fit moves down
  # to line 2 ahead of the extras rather than disappearing.
  l1=$B_L1
  pick_id "$B_R1" model && l1+=" $REPLY"
  l1+=" $B_L2 $B_R2"
  pick_id "$B_R1" clock && l1+=" $REPLY"
  for id in $l1; do set_fmt "$id" fmt_quiet; done
  QL=$l1; QR=""
  fit_items QL QR "$avail" 2 0 999999
  join_list "$QL" "  "; OUT_LINES+=("$REPLY")
  # spilled items go first on line 2, back in display order (ids are that order)
  sorted=""
  for id in $DROPPED; do
    placed=0; x=""
    for y in $sorted; do
      if [ $placed = 0 ] && [ "$id" -lt "$y" ]; then x+=" $id"; placed=1; fi
      x+=" $y"
    done
    [ $placed = 0 ] && x+=" $id"
    sorted=$x
  done
  l2="$sorted $B_L3 $B_R3"
  for id in $l2; do [ "${IT_G[id]}" != brand ] && { real=1; break; }; done
  if [ $real = 1 ]; then
    for id in $l2; do set_fmt "$id" fmt_quiet; done
    QL=$l2; QR=""
    fit_items QL QR "$avail" 2 0 100
    join_list "$QL" "  "; OUT_LINES+=("$REPLY")
  fi
}

# --- B. Gauges: the runway is drawn as thin meters ---------------------------
# The 5h meter carries a tick at how much of the window has elapsed; a fill
# past the tick means quota is going faster than time.
meter() { # pct (may carry one decimal) cells fill-escape [tick] -> REPLY
  local raw=${1:-0} cells=$2 fill=$3 tick=${4%.*} ip fp=0 p10 x10 full half=0 tk=-1 i out=""
  # tenths of a percent, so a half cell lands where it does on Windows
  ip=${raw%%.*}; [ -z "$ip" ] && ip=0
  case "$raw" in *.*) fp=${raw#*.}; fp=${fp:0:1} ;; esac
  case "$fp" in [0-9]) ;; *) fp=0 ;; esac
  p10=$(( ip * 10 + fp ))
  [ "$p10" -lt 0 ] && p10=0
  [ "$p10" -gt 1000 ] && p10=1000
  x10=$(( p10 * cells / 100 ))   # tenths of a cell
  full=$(( x10 / 10 )); [ $(( x10 % 10 )) -ge 5 ] && half=1
  if [ -n "$tick" ]; then tk=$(( tick * cells / 100 )); [ "$tk" -gt $((cells - 1)) ] && tk=$((cells - 1)); fi
  for ((i=0; i<cells; i++)); do
    if [ "$i" -eq "$tk" ]; then out+="$F_TEXT$G_TICK"
    elif [ "$i" -lt "$full" ]; then out+="$fill$G_BAR"
    elif [ "$i" -eq "$full" ] && [ $half = 1 ]; then out+="$fill$G_HALF"
    else out+="$F_FAINT$G_BAR"; fi
  done
  REPLY=$out
}
fmt_gauges() { # id text cells
  local id=$1 cells=${3:-0} lc head="" fill
  case "${IT_L[id]}" in 1) lc=$F_YELLOW ;; 2) lc=$F_RED ;; *) lc=$F_TEXT ;; esac
  [ "${IT_G[id]}" = brand ] && lc=$F_DIM
  if [ -n "${IT_MK[id]}" ] && [ "$cells" -gt 0 ]; then
    if [ "${IT_MK[id]}" = remain ]; then
      if [ "${IT_L[id]}" -gt 0 ]; then fill=$F_YELLOW; else fill=$F_BLUE; fi
    else
      case "${IT_L[id]}" in 1) fill=$F_YELLOW ;; 2) fill=$F_RED ;; *) fill=$F_GREEN ;; esac
    fi
    meter "${IT_MP[id]}" "$cells" "$fill" "${IT_MT[id]}"
    head="$F_DIM${IT_LAB[id]} $REPLY "
  elif [ -n "${IT_LAB[id]}" ]; then head="$F_DIM${IT_LAB[id]} "
  elif [ -n "${IT_I[id]}" ]; then head="$F_DIM${IT_I[id]} "; fi
  marks "$2" "$F_DIM" "$lc" "$F_GREEN"
  REPLY="$head$lc$REPLY$RST"
}
render_gauges() {
  local avail=$((COLS - 4)) cells=0 c3 id
  if [ "$COLS" -ge 110 ]; then cells=8; elif [ "$COLS" -ge 90 ]; then cells=6; elif [ "$COLS" -ge 70 ]; then cells=4; fi
  c3=$cells; [ "$c3" -gt 5 ] && c3=5
  for id in $B_L1 $B_R1; do set_fmt "$id" fmt_gauges 0; done
  for id in $B_L2 $B_R2; do set_fmt "$id" fmt_gauges "$cells"; done
  for id in $B_L3 $B_R3; do set_fmt "$id" fmt_gauges "$c3"; done
  compose_lr B_L1 B_R1 "$avail" "   "; OUT_LINES+=("$REPLY")
  compose_lr B_L2 B_R2 "$avail" "   "; OUT_LINES+=("$REPLY")
  if has_extras; then
    without_keys "$B_R3" brand; B_R3=$REPLY
    compose_lr B_L3 B_R3 "$avail" "   "; OUT_LINES+=("$REPLY")
  fi
}

# --- C. Editor bar: a vim/lualine status bar ---------------------------------
# One coloured block per line sums up its health; the rest sits on one band.
fmt_editor() {
  local id=$1 lc head=""
  case "${IT_L[id]}" in 1) lc=$F_YELLOW ;; 2) lc=$F_RED ;; *) lc=$F_TEXT ;; esac
  [ "${IT_G[id]}" = brand ] && lc=$F_BANDDIM
  if [ -n "${IT_LAB[id]}" ]; then head="$F_BANDDIM${IT_LAB[id]} "
  elif [ -n "${IT_I[id]}" ]; then head="$F_BANDDIM${IT_I[id]} "; fi
  # no reset inside the band — a reset would punch a hole in the background
  marks "$2" "$F_BANDDIM" "$lc" "$F_GREEN"
  REPLY="$head$lc$REPLY"
}
# editor_bar level block-text LVAR RVAR right-text avail -> REPLY
editor_bar() {
  local lvl=$1 avail=$6 bb bf left right lw rw fixed lt ltw rt rtw pad sep="   "
  case "$lvl" in 1) bb=$B_YELLOW; bf=$F_YELLOW ;; 2) bb=$B_RED; bf=$F_RED ;; *) bb=$B_BLUE; bf=$F_BLUE ;; esac
  left="$bb$F_BG $2 $RST$bf$B_BAND$NF_ARROW"
  right="$B_BAND$F_GREY$NF_ARROWL$B_GREY$F_TEXT $5 $RST"
  vis_w "$left"; lw=$W; vis_w "$right"; rw=$W
  # +2 for the space either side of the band, +1 for the least padding inside it
  fixed=$((lw + rw + 3))
  fit_items "$3" "$4" "$avail" 3 "$fixed" 100
  eval "join_list \"\$$3\" \"\$sep\""; lt=$REPLY; ltw=$W
  eval "join_list \"\$$4\" \"\$sep\""; rt=$REPLY; rtw=$W
  pad=$(( avail - (fixed - 1) - ltw - rtw )); [ "$pad" -lt 1 ] && pad=1
  printf -v pad '%*s' "$pad" ''
  REPLY="$left$B_BAND $lt$B_BAND$pad$rt$B_BAND $right"
}
render_editor() {
  local avail=$((COLS - 4)) id lv blk cost ctxid
  for id in $B_L1 $B_R1 $B_L2 $B_R2 $B_L3 $B_R3; do set_fmt "$id" fmt_editor; done

  without_keys "$B_L1" dir; EL=$REPLY
  without_keys "$B_R1" clock; ER=$REPLY
  lv=0
  for id in $EL; do
    if [ "${IT_K[id]}" = git ] || [ "${IT_G[id]}" = alert ]; then [ "${IT_L[id]}" -gt "$lv" ] && lv=${IT_L[id]}; fi
  done
  short_name "$M_dir" 18
  editor_bar "$lv" "$NF_FOLDER $REPLY" EL ER "$NF_CLOCK $M_clock" "$avail"; OUT_LINES+=("$REPLY")

  ctxid=""; pick_id "$B_L2" ctx && ctxid=$REPLY
  without_keys "$B_L2" ctx; EL=$REPLY
  if [ -n "$ctxid" ] && [ "${IT_L[ctxid]}" -ge 1 ] && [ -n "$M_compact_in" ]; then
    item X compact runway 75 "${IT_L[ctxid]}" "" "" "~$M_compact_in turns to compact" "~$M_compact_in turns"
    id=$((${#IT_K[@]} - 1)); set_fmt "$id" fmt_editor; EL="$id $EL"
  fi
  without_keys "$B_R2" cost; ER=$REPLY
  if [ -n "$M_rate2" ]; then
    money "$M_rate2"; item X rate cost 45 0 "" "" "$REPLY/h"
    id=$((${#IT_K[@]} - 1)); set_fmt "$id" fmt_editor; ER="$id $ER"
  fi
  if [ -n "$ctxid" ]; then round "$M_ctx"; blk="ctx $REPLY%"; lv=${IT_L[ctxid]}; else blk="ctx"; lv=0; fi
  money "${M_cost:-0}"; cost=$REPLY
  editor_bar "$lv" "$blk" EL ER "$cost" "$avail"; OUT_LINES+=("$REPLY")

  if has_extras; then
    without_keys "$B_L3" fw; EL=$REPLY
    without_keys "$B_R3" brand; ER=$REPLY
    lv=0; for id in $EL $ER; do [ "${IT_L[id]}" -gt "$lv" ] && lv=${IT_L[id]}; done
    if [ -n "$M_fw" ]; then short_name "$M_fw" 14; blk="$NF_CUBE $REPLY"; else blk="$NF_CUBE project"; fi
    editor_bar "$lv" "$blk" EL ER "v$M_ver" "$avail"; OUT_LINES+=("$REPLY")
  fi
}

# --- D. Capsules: rounded two-tone badges ------------------------------------
# The cap carries the hue of its group; the body stays neutral. A warning turns
# the whole capsule yellow or red, so those colours only ever mean "look here".
fmt_caps() {
  local id=$1 capf capb bodyb capfg=$F_BG txt icon
  case "${IT_G[id]}" in
    where|project) capf=$F_BLUE;   capb=$B_BLUE ;;
    git)           capf=$F_GREEN;  capb="${ESC}[48;2;152;195;121m" ;;
    session|cost)  capf=$F_PURPLE; capb="${ESC}[48;2;198;120;221m" ;;
    runway|system) capf=$F_CYAN;   capb="${ESC}[48;2;86;182;194m" ;;
    alert)         capf=$F_RED;    capb=$B_RED ;;
    *)             capf=$F_GREY;   capb=$B_GREY; capfg=$F_TEXT ;;
  esac
  bodyb="${ESC}[48;2;58;63;75m"
  case "${IT_L[id]}" in
    1) capf=$F_YELLOW; capb=$B_YELLOW; capfg=$F_BG; bodyb="${ESC}[48;2;74;68;52m" ;;
    2) capf=$F_RED;    capb=$B_RED;    capfg=$F_BG; bodyb="${ESC}[48;2;79;50;55m" ;;
  esac
  icon=${IT_I[id]:-$G_DOT}
  if [ -n "${IT_LAB[id]}" ]; then txt="${IT_LAB[id]} $2"; else txt=$2; fi
  marks "$txt" "$F_CAPSDIM" "$F_TEXT" "$F_GREEN"
  # the closing cap is drawn in the body colour, as a foreground
  REPLY="$capf$NF_CAPL$capb$capfg$icon $bodyb$F_TEXT $REPLY $RST${bodyb/48;2/38;2}$NF_CAPR$RST"
}
render_capsules() {
  local avail=$((COLS - 4)) id
  for id in $B_L1 $B_R1 $B_L2 $B_R2 $B_L3 $B_R3; do set_fmt "$id" fmt_caps; done
  compose_lr B_L1 B_R1 "$avail" " "; OUT_LINES+=("$REPLY")
  compose_lr B_L2 B_R2 "$avail" " "; OUT_LINES+=("$REPLY")
  if has_extras; then compose_lr B_L3 B_R3 "$avail" " "; OUT_LINES+=("$REPLY"); fi
}

# --- dispatch ------------------------------------------------------------------
# render_style STYLE -> OUT (lines joined by \n, no trailing newline)
render_style() {
  OUT_LINES=()
  case "$1" in
    quiet)    build_items; render_quiet ;;
    gauges)   build_items; render_gauges ;;
    editor)   build_items; render_editor ;;
    capsules) build_items; render_capsules ;;
    *)        render_classic; return ;;
  esac
  local i
  OUT=""
  for ((i=0; i<${#OUT_LINES[@]}; i++)); do
    if [ "$i" -eq 0 ]; then OUT=${OUT_LINES[i]}; else OUT+=$'\n'"${OUT_LINES[i]}"; fi
  done
}

# Sample sessions for --preview / --pick: the same three moments the design
# mockups use. Needs NOW_HM (HH:MM in ICT) from the caller.
sample_model() {
  M_ver=$CLAUDEFY_VER; M_dir=my-app; M_model="Opus 5.5"; M_effort=xhigh; M_clock=$NOW_HM
  M_rt_icon=$NF_NODE; M_rt_name="Node 22.11.0"; M_rt_txt=" $NF_NODE Node 22.11.0 "; M_age=25m; M_sd_label=7d
  M_today=21900000; M_streak=8; M_fw=React; M_loc=5300; M_code_pct=76
  M_worktree=""; M_stash=0; M_pr_num=""; M_pr_status=""; M_batt=""; M_docker=0; M_server=""; M_perm=""
  M_update=""; M_env=0; M_compact_in=""; M_rate1=""; M_rate2=""; M_compacts=0; M_idle=""; M_pile=""
  M_bage_days=""; M_bage_behind=""; M_conflict=0; M_spend_pct=""; M_cache_recache=""; M_compact=0; M_lines=1
  case "$1" in
    calm)
      M_branch=main; M_dirty=0; M_ahead=0; M_behind=0; M_dur=4m
      M_ctx_left=82; M_ctx=18; M_fh=22; M_fh_rem=9360; M_fh_reset=16:40; M_sd=41; M_sonnet=0
      M_cache_warm=1; M_cache_left=245; M_cache_ttl=300
      M_cost=0.52; M_add=3; M_rem=1; M_tok=52400; M_turns=6; M_turns_h=""; M_phase=explore; M_cpu=8; M_ram=31 ;;
    critical)
      M_branch=main; M_dirty=14; M_ahead=0; M_behind=0; M_dur=1h16m; M_effort=max
      M_perm=bypassPermissions; M_env=1; M_server=5173
      M_ctx_left=12; M_ctx=88; M_compact_in=2; M_fh=91; M_fh_rem=1380; M_fh_reset=14:28; M_sd=77; M_sd_label=2d; M_sonnet=1
      M_cache_warm=0; M_cache_left=0; M_cache_ttl=300; M_cache_recache=880000
      M_cost=12.40; M_rate1=9.8; M_rate2=9.80; M_add=1204; M_rem=310; M_tok=883100
      M_turns=112; M_turns_h=88; M_phase=build; M_compacts=2; M_pile=1514; M_cpu=86; M_ram=71 ;;
    *)
      M_branch=feat/checkout; M_dirty=3; M_ahead=2; M_behind=0; M_stash=1; M_dur=47m
      M_pr_num=42; M_pr_status=pending; M_server=5173; M_docker=2; M_perm=acceptEdits
      M_ctx_left=36; M_ctx=64; M_compact_in=9; M_fh=58; M_fh_rem=11700; M_fh_reset=17:20; M_sd=63; M_sd_label=3d; M_sonnet=1
      M_cache_warm=1; M_cache_left=52; M_cache_ttl=300
      M_cost=4.87; M_rate1=6.2; M_rate2=6.20; M_add=412; M_rem=87; M_tok=642400
      M_turns=48; M_turns_h=61; M_phase=build; M_compacts=1; M_bage_days=4; M_bage_behind=12; M_cpu=23; M_ram=48 ;;
  esac
}

# The style picker. The installers and the Claudefy menu both call this, so the
# previews are always drawn by the very code that will render the real thing.
# Writes ~/.claude/claudefy.json (needs jq to keep any other keys; without it
# the file is simply rewritten).
pick_style() {
  local cfg="$HOME/.claude/claudefy.json" current=classic n=0 st def=1 ans chosen name desc width
  [ -f "$cfg" ] && { claudefy_config_style "$cfg"; case " $CLAUDEFY_STYLES " in *" $REPLY "*) [ -n "$REPLY" ] && current=$REPLY ;; esac; }
  width=$((COLS - 6)); [ "$width" -gt 140 ] && width=140; [ "$width" -lt 60 ] && width=60
  printf '\n  %sEach style below shows the same sample session.%s\n' "$Q_DIM" "$RST"
  for st in $CLAUDEFY_STYLES; do
    n=$((n + 1))
    case "$st" in
      classic)  name="Classic";    desc="the 1.5 powerline look, every widget on 3-4 lines" ;;
      quiet)    name="Quiet";      desc="no backgrounds; colour only when something needs you" ;;
      gauges)   name="Gauges";     desc="context, quota and cache drawn as thin meters" ;;
      editor)   name="Editor bar"; desc="a vim/lualine bar with a health block per line" ;;
      capsules) name="Capsules";   desc="rounded two-tone badges, grouped by colour" ;;
    esac
    [ "$st" = "$current" ] && { def=$n; name="$name  ${ESC}[32m(current)$RST"; }
    printf '\n  %s[%d]%s %s  %s%s%s\n' "${ESC}[36m" "$n" "$RST" "$name" "$Q_DIM" "$desc" "$RST"
    sample_model busy
    COLS=$width render_style "$st"
    printf '%s\n' "$OUT" | while IFS= read -r line; do printf '      %s\n' "$line"; done
  done
  printf '\n  Style [1-%d, Enter keeps %d]: ' "$n" "$def"
  read -r ans
  chosen=$current; n=0
  for st in $CLAUDEFY_STYLES; do n=$((n + 1)); [ "$ans" = "$n" ] && chosen=$st; done
  mkdir -p "$HOME/.claude"
  if [ -f "$cfg" ] && command -v jq >/dev/null 2>&1 && jq -e . "$cfg" >/dev/null 2>&1; then
    jq --arg s "$chosen" '.style = $s' "$cfg" > "$cfg.tmp" && mv "$cfg.tmp" "$cfg"
  else
    printf '{\n  "style": "%s"\n}\n' "$chosen" > "$cfg"
  fi
  printf '  %s\xe2\x9c\x93%s Status line style: %s. Claude Code shows it on its next refresh.\n' "${ESC}[32m" "$RST" "$chosen"
}

# "style" from claudefy.json without spawning jq: one key, one string value.
claudefy_config_style() { # file -> REPLY
  local l
  REPLY=""
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in
      *'"style"'*)
        l=${l#*\"style\"}; l=${l#*:}; l=${l#*\"}; REPLY=${l%%\"*}
        return ;;
    esac
  done < "$1"
}
