#!/bin/bash
# Notification(idle_prompt): deja constancia de inactividad y recordatorio de checkpoint.
root="$(cd "$(dirname "$0")/../.." && pwd)"
state="$root/docs/agents/STATE.md"
[ -f "$state" ] || exit 0
echo "- $(date '+%Y-%m-%d %H:%M') sesion inactiva: si pasan >10 min, guardar pin de retome (seccion 'Prompt de retome')." >> "$state"
echo '{"systemMessage":"Sesion inactiva: recordatorio de checkpoint anotado en docs/agents/STATE.md"}'
