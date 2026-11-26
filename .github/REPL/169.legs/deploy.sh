#!/bin/bash
# 169 D: put one _deliverable.liquid into officeagent-dev on THIS box.  usage: deploy.sh FILE.liquid  (stock = 712151cf, kept as .orig)
P=/app/api/node_modules/@officeagent-agent/office-agent/dist/src/apps/excel/prompts/partials/_deliverable.liquid
docker exec officeagent-dev sh -c "test -f $P.orig || cp $P $P.orig" && docker cp "$1" officeagent-dev:$P && docker exec officeagent-dev md5sum $P
