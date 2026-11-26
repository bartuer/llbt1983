#!/bin/bash
# 169 D subset judge: judge.sub.sh ARM [BASE=D12 (subset run of D12 on cj03)]  -> pass per rep + ojs/case (this box's traces); KEEP? = pass sum up, ojs/case not up >0.1
A=$1; B=${2:-D12}; H=$(cd "$(dirname "$0")" && pwd); : "${OJS_BOXES:?set OJS_BOXES=<this box ssh alias, e.g. cj04>}"; export OJS_BOXES
cli eval --ls 2>/dev/null | grep -E "dshc192\.sub\.($A|$B)\.off\.r[12] " | awk '{print $2, $(NF-12), $(NF-11)}'
for t in $A $B; do python3 $H/../166.legs/ojs_calls.py dshc192.sub.$t | tail -1 | sed "s/^/$t /"; done
