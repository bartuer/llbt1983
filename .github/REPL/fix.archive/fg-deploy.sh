#!/bin/bash
# on a cj box: copy guidance + patch the compiled xlsx_js in officeagent-dev
D=/app/api/node_modules/@officeagent-plugins/xlsx_js/dist/src
docker cp /tmp/_failure-guidance.liquid officeagent-dev:$D/prompts/excel-interact-document/_failure-guidance.liquid &&
docker cp /tmp/fg-patch.js officeagent-dev:/tmp/fg-patch.js &&
docker exec officeagent-dev sh -c "node /tmp/fg-patch.js $D && node --check $D/plugin.js && node --check $D/tools/excel-interact-document.js && grep -c officeJsFailureGuidance $D/plugin.js"
