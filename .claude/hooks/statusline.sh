#!/bin/bash
# Status line: modelo, branch y % de contexto. Avisa al pasar el 40% (checkpoint).
input=$(cat)
model=$(echo "$input" | jq -r '.model.display_name // "?"')
pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty' | cut -d. -f1)
branch=$(git -C "$(echo "$input" | jq -r '.workspace.current_dir // "."')" branch --show-current 2>/dev/null)
if [ -z "$pct" ]; then
  ctx="ctx ?"
elif [ "$pct" -ge 40 ]; then
  ctx="ctx ${pct}% ⚠ CHECKPOINT: guardar pin de retome (/cerebro + STATE.md)"
else
  ctx="ctx ${pct}%"
fi
echo "${model} | ${branch:-sin-branch} | ${ctx}"
